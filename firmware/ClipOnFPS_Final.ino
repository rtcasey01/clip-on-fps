
/*
 * Clip-On FPS: box firmware
 *
 * Board: Adafruit Feather ESP32-S2
 *
 * Hardware:
 *   BNO055  - Orientation sensor (I2C 0x28)
 *   LIS3DH  - Trigger sensor     (I2C 0x18)
 *   GPIO 5  - Recenter toggle switch (active LOW)
 *   GPIO 12 - Power indicator LED (active HIGH)
 *
 * UDP protocol:
 *   {"p":1,"q":[w,x,y,z],"shots":N,"rc":N}
 */

#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BNO055.h>
#include <Adafruit_LIS3DH.h>
#include <utility/imumaths.h>
#include <WiFi.h>
#include <WiFiUdp.h>
#include <math.h>

// ========================================================
// SETTINGS
// ========================================================

constexpr uint32_t RECENTER_LOCKOUT_MS = 1000;

// Wi-Fi
const char* WIFI_SSID = "CLIPONFPS";
const char* WIFI_PASS = "CLIPONFPS";
constexpr uint16_t PORT = 4210;

// Hardware pins
constexpr uint8_t POWER_LED_PIN = 12;
constexpr uint8_t RECENTER_PIN = 5;

// I2C addresses
constexpr uint8_t BNO055_ADDRESS = 0x28;
constexpr uint8_t LIS3DH_ADDRESS = 0x18;

// Orientation transmission
constexpr uint32_t sampleInterval = 10; // ms (100 Hz)

// Trigger detection (tested software vibration classifier)
constexpr uint32_t SAMPLE_INTERVAL_US = 744;
constexpr float START_THRESHOLD = 1.5f;
constexpr float END_THRESHOLD = 0.5f;
constexpr uint32_t MAX_EVENT_US = 195000; // 195 ms
constexpr uint32_t QUIET_PERIOD_US = 75000; // 75 ms
constexpr float BASELINE_ALPHA = 0.02f;
constexpr bool PLOTTER_MODE = false;
constexpr uint32_t PLOT_INTERVAL_US = 5000;
constexpr uint32_t MARKER_HOLD_MS = 50;

// Recenter switch
constexpr uint32_t debounceInterval = 30; // ms

// ========================================================
// OBJECTS
// ========================================================

Adafruit_BNO055 bno(55, BNO055_ADDRESS, &Wire);
Adafruit_LIS3DH lis(&Wire);

WiFiUDP udp;
IPAddress laptopIP(192, 168, 137, 1);

// ========================================================
// VARIABLES
// ========================================================

bool recenterLockoutActive = false;
uint32_t lastRecenterAt = 0;

// Transmission
uint32_t lastSampleAt = 0;

// Cumulative event counters
uint32_t shots = 0;
uint32_t rc = 0;

// Trigger detection
uint32_t lastSampleUs = 0;
uint32_t lastPlotUs = 0;
float baselineX = 0, baselineY = 0, baselineZ = 0;
bool baselineInitialized = false;
float x = 0, y = 0, z = 0;
float magnitude = 0;
bool eventActive = false;
uint32_t eventStartUs = 0, lastMotionUs = 0;
float peakX = 0, peakY = 0, peakZ = 0, peakMagnitude = 0;
bool markerActive = false, acceptedEvent = false;
uint32_t markerStartMs = 0;
float lastEventDurationMs = 0;

// Recenter switch
bool lastRawButtonState = HIGH;
bool stableButtonState = HIGH;
uint32_t lastButtonChangeAt = 0;

// Software yaw reference (radians)
float yawZero = 0.0f;

// Debug counters
uint32_t sentCount = 0;
uint32_t failCount = 0;
uint32_t lastReport = 0;

// ========================================================
// WI-FI HELPERS
// ========================================================

bool wifiUp() {

    return WiFi.status() == WL_CONNECTED ||
           WiFi.localIP() != IPAddress(0, 0, 0, 0);
}


void connectWiFi() {

    WiFi.persistent(false);
    WiFi.mode(WIFI_STA);
    WiFi.disconnect();

    delay(200);

    // Scan for available networks
    Serial.println("Scanning for networks...");

    int n = WiFi.scanNetworks();

    for (int i = 0; i < n; i++) {

        Serial.printf(
            "  %s  ch%d  auth=%d  signal=%d\n",
            WiFi.SSID(i).c_str(),
            WiFi.channel(i),
            WiFi.encryptionType(i),
            WiFi.RSSI(i)
        );
    }

    WiFi.begin(WIFI_SSID, WIFI_PASS);

    Serial.print("Connecting to WiFi");

    uint32_t start = millis();

    while (!wifiUp()) {

        delay(250);

        Serial.printf(" status=%d", WiFi.status());

        // Retry connection every 10 seconds
        if (millis() - start > 10000) {

            Serial.println("\nRetrying...");

            WiFi.disconnect();
            delay(200);

            WiFi.begin(WIFI_SSID, WIFI_PASS);

            start = millis();
        }
    }

    // Disable power saving to reduce latency
    WiFi.setSleep(false);

    // Both source and destination use port 4210
    udp.stop();
    udp.begin(PORT);

    Serial.print("\nWiFi connected, IP: ");
    Serial.println(WiFi.localIP());
}

// ========================================================
// TRIGGER INITIALIZATION
// ========================================================

bool setupTrigger() {
    if (!lis.begin(LIS3DH_ADDRESS)) {
        Serial.println("LIS3DH not found!");
        return false;
    }
    lis.setRange(LIS3DH_RANGE_8_G);
    lis.setPerformanceMode(LIS3DH_MODE_NORMAL);
    lis.setDataRate(LIS3DH_DATARATE_LOWPOWER_5KHZ);
    lis.setClick(0, 0);
    Serial.println("LIS3DH software trigger initialized.");
    return true;
}

// ========================================================
// EVENT CLASSIFICATION
// ========================================================

void finishEvent() {
    uint32_t durationUs = lastMotionUs - eventStartUs + SAMPLE_INTERVAL_US;
    lastEventDurationMs = durationUs / 1000.0f;
    bool triggerDetected = durationUs <= MAX_EVENT_US;
    if (triggerDetected) {
        shots++; // Existing cumulative UDP counter
    }
    markerActive = true;
    acceptedEvent = triggerDetected;
    markerStartMs = millis();
    if (!PLOTTER_MODE) {
        Serial.printf(
            "%s | Duration: %.2f ms | Peak X: %.2f g | Peak Y: %.2f g | "
            "Peak Z: %.2f g | Magnitude: %.2f g | Shots: %lu\n",
            triggerDetected ? "TRIGGER" : "REJECTED",
            lastEventDurationMs, peakX, peakY, peakZ, peakMagnitude,
            (unsigned long)shots);
    }
    eventActive = false;
}

// ========================================================
// VIBRATION DETECTION
// ========================================================

void serviceDetection(uint32_t now) {

    if (recenterLockoutActive) {

    eventActive = false;

    if (millis() - lastRecenterAt < RECENTER_LOCKOUT_MS) {
        return;
    }

    recenterLockoutActive = false;
    }

    if (!eventActive) {
        if (magnitude >= START_THRESHOLD) {
            eventActive = true;
            eventStartUs = now;
            lastMotionUs = now;
            peakX = fabsf(x);
            peakY = fabsf(y);
            peakZ = fabsf(z);
            peakMagnitude = magnitude;
        }
        return;
    }
    peakX = fmaxf(peakX, fabsf(x));
    peakY = fmaxf(peakY, fabsf(y));
    peakZ = fmaxf(peakZ, fabsf(z));
    peakMagnitude = fmaxf(peakMagnitude, magnitude);
    if (magnitude >= END_THRESHOLD) {
        lastMotionUs = now;
    }
    if (now - lastMotionUs >= QUIET_PERIOD_US) {
        finishEvent();
    }
}

// ========================================================
// ACCELEROMETER SAMPLING
// ========================================================

void serviceTrigger() {
    uint32_t now = micros();
    if (now - lastSampleUs < SAMPLE_INTERVAL_US) {
        return;
    }
    lastSampleUs = now;
    sensors_event_t event;
    lis.getEvent(&event);
    float rawX = event.acceleration.x / 9.80665f;
    float rawY = event.acceleration.y / 9.80665f;
    float rawZ = event.acceleration.z / 9.80665f;
    if (!baselineInitialized) {
        baselineX = rawX;
        baselineY = rawY;
        baselineZ = rawZ;
        baselineInitialized = true;
        return;
    }
    x = rawX - baselineX;
    y = rawY - baselineY;
    z = rawZ - baselineZ;
    baselineX += BASELINE_ALPHA * (rawX - baselineX);
    baselineY += BASELINE_ALPHA * (rawY - baselineY);
    baselineZ += BASELINE_ALPHA * (rawZ - baselineZ);
    magnitude = sqrtf(x*x + y*y + z*z);
    serviceDetection(now);
}

// ========================================================
// SERIAL PLOTTER
// ========================================================

void servicePlotter() {
    if (!PLOTTER_MODE) return;
    uint32_t now = micros();
    if (now - lastPlotUs < PLOT_INTERVAL_US) return;
    lastPlotUs = now;
    if (markerActive && millis() - markerStartMs >= MARKER_HOLD_MS) {
        markerActive = false;
    }
    bool triggerMarker = markerActive && acceptedEvent;
    bool rejectedMarker = markerActive && !acceptedEvent;
    Serial.printf(
        "X:%.3f\tY:%.3f\tZ:%.3f\tMagnitude:%.3f\t"
        "StartThreshold:%.2f\tEndThreshold:%.2f\tActive:%d\t"
        "Trigger:%d\tRejected:%d\n",
        x, y, z, magnitude, START_THRESHOLD, END_THRESHOLD,
        eventActive ? 2 : 0, triggerMarker ? 4 : 0, rejectedMarker ? -4 : 0);
}

// ========================================================
// ORIENTATION / QUATERNION HELPERS
// ========================================================

// Extract yaw from quaternion in radians.
// Assumes world Z-axis is the vertical axis.

float getYaw(const imu::Quaternion& q) {

    return atan2f(
        2.0f * (q.w() * q.z() + q.x() * q.y()),
        1.0f - 2.0f * (q.y() * q.y() + q.z() * q.z())
    );
}


// Apply software yaw correction while preserving
// the remaining orientation information.

imu::Quaternion getCorrectedOrientation() {

    imu::Quaternion raw = bno.getQuat();

    float halfAngle = -yawZero * 0.5f;

    // Quaternion representing a rotation about
    // the world Z-axis.

    imu::Quaternion correction(
        cosf(halfAngle),
        0.0f,
        0.0f,
        sinf(halfAngle)
    );

    return correction * raw;
}

// ========================================================
// RECENTER SWITCH SERVICE
// ========================================================

void serviceRecenter() {

    uint32_t now = millis();

    bool rawState = digitalRead(RECENTER_PIN);

    // Restart debounce timer whenever the raw
    // switch state changes.

    if (rawState != lastRawButtonState) {

        lastRawButtonState = rawState;
        lastButtonChangeAt = now;
    }

    // Wait until the switch state has stabilized
    if (now - lastButtonChangeAt < debounceInterval) {
        return;
    }

    // No new edge detected
    if (rawState == stableButtonState) {
        return;
    }

    stableButtonState = rawState;

    // Both rising and falling edges count as
    // independent recenter events.

    imu::Quaternion currentOrientation = bno.getQuat();

    // Store the current yaw as the new zero reference
    yawZero = getYaw(currentOrientation);

    // Notify Godot of a recenter event
    rc++;

    lastRecenterAt = millis();
    recenterLockoutActive = true;

    // Discard any ongoing vibration event
    eventActive = false;

    Serial.printf(
        "RECENTER: %lu | Edge: %s | Yaw zero: %.2f deg\n",
        (unsigned long)rc,
        stableButtonState ? "RISING" : "FALLING",
        yawZero * 180.0f / PI
    );
}

// ========================================================
// ORIENTATION TRANSMISSION
// ========================================================

void serviceTransmission() {

    uint32_t now = millis();

    if (now - lastSampleAt < sampleInterval) {
        return;
    }

    lastSampleAt = now;

    // Get orientation with software yaw correction
    imu::Quaternion q = getCorrectedOrientation();

    // Preserve the exact format expected by Godot:
    //
    // p     = Player number
    // q     = Quaternion (W, X, Y, Z)
    // shots = Cumulative trigger count
    // rc    = Cumulative recenter count

    char msg[128];

    snprintf(
        msg,
        sizeof(msg),
        "{\"p\":1,\"q\":[%.4f,%.4f,%.4f,%.4f],"
        "\"shots\":%lu,\"rc\":%lu}",
        q.w(),
        q.x(),
        q.y(),
        q.z(),
        (unsigned long)shots,
        (unsigned long)rc
    );

    // Transmit UDP packet to game laptop
    udp.beginPacket(laptopIP, PORT);

    udp.write(
        (const uint8_t*)msg,
        strlen(msg)
    );

    if (udp.endPacket()) {
        sentCount++;
    } else {
        failCount++;
    }

    // Print diagnostic information once per second
    if (!PLOTTER_MODE && now - lastReport >= 1000) {

        lastReport = now;

        Serial.printf(
            "IP %s  sent %lu  failed %lu  signal %d\n",
            WiFi.localIP().toString().c_str(),
            (unsigned long)sentCount,
            (unsigned long)failCount,
            WiFi.RSSI()
        );

        Serial.println(msg);
    }
}

// ========================================================
// SETUP
// ========================================================

void setup() {

    // ----------------------------------------------------
    // Power indicator LED
    // ----------------------------------------------------

    pinMode(POWER_LED_PIN, OUTPUT);
    digitalWrite(POWER_LED_PIN, HIGH);

    // ----------------------------------------------------
    // Recenter toggle switch
    // ----------------------------------------------------

    pinMode(RECENTER_PIN, INPUT_PULLUP);

    // Record initial switch position so startup
    // does not generate a false recenter event.

    lastRawButtonState = digitalRead(RECENTER_PIN);
    stableButtonState = lastRawButtonState;
    lastButtonChangeAt = millis();

    // ----------------------------------------------------
    // Serial
    // ----------------------------------------------------

    Serial.begin(921600);

    while (!Serial && millis() < 3000) {
        delay(10);
    }

    Serial.println("\nClip-On FPS starting...");

    // ----------------------------------------------------
    // I2C power
    // ----------------------------------------------------

    #ifdef PIN_I2C_POWER

        pinMode(PIN_I2C_POWER, OUTPUT);
        digitalWrite(PIN_I2C_POWER, HIGH);

    #endif

    delay(100);

    // ----------------------------------------------------
    // Shared I2C bus
    // ----------------------------------------------------

    Wire.begin();
    Wire.setClock(400000);

    // ----------------------------------------------------
    // BNO055 orientation sensor
    // ----------------------------------------------------

    if (!bno.begin(OPERATION_MODE_NDOF)) {

        Serial.println("BNO055 not found!");

        while (true) {
            delay(100);
        }
    }

    bno.setExtCrystalUse(true);

    Serial.println("BNO055 initialized.");

    // ----------------------------------------------------
    // LIS3DH trigger sensor
    // ----------------------------------------------------

    if (!setupTrigger()) {

        Serial.println("Trigger initialization failed!");

        while (true) {
            delay(100);
        }
    }

    // ----------------------------------------------------
    // Wi-Fi event diagnostics
    // ----------------------------------------------------

    WiFi.onEvent([](
        WiFiEvent_t event,
        WiFiEventInfo_t info
    ) {

        if (event == ARDUINO_EVENT_WIFI_STA_DISCONNECTED) {

            Serial.printf(
                "\nDisconnected, reason=%d\n",
                info.wifi_sta_disconnected.reason
            );
        }

        if (event == ARDUINO_EVENT_WIFI_STA_GOT_IP) {

            Serial.println("\nGot IP!");
        }
    });

    // ----------------------------------------------------
    // Connect to laptop
    // ----------------------------------------------------

    connectWiFi();

    // Establish a fresh baseline on the first sample after startup.
    baselineInitialized = false;
    eventActive = false;

    Serial.println("Clip-On FPS ready.");
}

// ========================================================
// MAIN LOOP
// ========================================================

void loop() {

    // Reconnect if hotspot connection is lost
    if (!wifiUp()) {
        connectWiFi();
        baselineInitialized = false;
        eventActive = false;
    }

    // Discard incoming firewall-opening packets
    while (udp.parsePacket() > 0) {
        udp.flush();
    }

    // Service hardware
    serviceTrigger();
    serviceRecenter();

    // Transmit orientation and cumulative event counters
    serviceTransmission();
    servicePlotter();

    // Do not impose a 1 ms delay on the 744 us trigger polling interval.
    yield();
}
