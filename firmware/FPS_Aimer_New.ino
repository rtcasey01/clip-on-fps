/*
 * Clip-On FPS: box firmware
 * Board:   Adafruit Feather ESP32-S2
 * Sensor:  BNO055 9-DOF orientation sensor (I2C address 0x28, via STEMMA QT)
 *
 * WHAT THIS DOES
 *   Reads the box's aim from the BNO055 and sends it to the game laptop over
 *   Wi-Fi about 100 times a second, as one small JSON message per UDP packet:
 *
 *       {"p":1,"q":[w,x,y,z],"shots":N,"rc":N}
 *
 *   p      player number (1 for now; 2 if a second box is ever built)
 *   q      aim as a quaternion, ORDER IS w, x, y, z (w first). The game expects this order.
 *   shots  running total of trigger pulls since power-on. Only ever counts UP.
 *   rc     running total of recenter-button changes since power-on. Only ever counts UP.
 *
 *   The game (Godot, scripts/box.gd) fires once each time `shots` goes up and
 *   recenters each time `rc` changes. Sending running totals (not "a shot
 *   happened" events) means a dropped Wi-Fi packet can't lose a shot.
 *
 * NETWORK SETUP
 *   - The laptop runs a Windows Mobile Hotspot (2.4 GHz; the ESP32-S2 can't see 5 GHz).
 *   - On its own hotspot, the laptop is always 192.168.137.1, so we send straight there.
 *   - The box's own IP changes between connections (e.g. .75, .177). That's fine:
 *     the game learns it from incoming messages.
 *   - The game sends small "hi" packets to the box. Windows Firewall on the laptop
 *     drops incoming UDP unless the laptop "spoke first", so those hellos are what
 *     let our data through. We read and throw them away below (nothing to do with them).
 *   - Both sides use port 4210. Don't change it on one side only.
 *
 * RULES: DON'T BREAK THESE (the game depends on them exactly)
 *   1. Field names stay p, q, shots, rc. Renaming one silently breaks the game.
 *   2. q stays in w, x, y, z order (w first).
 *   3. Send a quaternion (bno.getQuat()), not Euler angles. Euler angles jump at
 *      360->0 and glitch when pointing straight up or down.
 *   4. shots and rc only ever count UP. Never reset them while running; never send true/false.
 *   5. Port 4210 on both sides. If you change it, change PORT in the game's box.gd too.
 *   6. Keep udp.begin(PORT) after connecting: the box must send FROM port 4210 so the
 *      laptop's firewall lets the data in.
 *   7. Keep WiFi.setSleep(false) after connecting, or aiming gets laggy.
 *
 * HARDWARE / LIBRARIES
 *   Board setting: Tools -> Board -> Adafruit Feather ESP32-S2
 *   Libraries: Adafruit BNO055, Adafruit Unified Sensor (+ Adafruit LIS3DH for the trigger)
 *   BNO055 at I2C 0x28, LIS3DH at I2C 0x18 (both on the STEMMA QT port)
 *
 * STILL TO ADD
 *   - Trigger: LIS3DH click sensor, which increments `shots` (see "ADD TRIGGER HERE").
 *   - Recenter button: latching switch, which increments `rc` on every change
 *     (see "ADD RECENTER BUTTON HERE").
 *
 * TESTING
 *   1. Laptop hotspot on (2.4 GHz). 2. Upload, open Serial Monitor at 115200, press RESET.
 *   3. Expect "WiFi connected, IP: 192.168.137.x", then once a second:
 *        IP 192.168.137.177  sent 1200  failed 0  signal -60   (+ the latest message)
 *   4. F5 in Godot: the debug readout should show ~100 msgs/sec.
 *
 * TROUBLESHOOTING
 *   "BNO055 not found!"           check wiring; try LOW instead of HIGH on PIN_I2C_POWER
 *   CLIPONFPS not in scan list    hotspot off or set to 5 GHz (must be 2.4 GHz)
 *   reason=201                    network not found
 *   reason=202 or 15              wrong password, or hotspot uses WPA3 (set it to WPA2)
 *   sent rising, game shows 0     laptop firewall: game's "hi" hello must be in box.gd,
 *                                 and udp.begin(PORT) must be here
 *   failed rising                 not really connected; check the IP line
 *   aim laggy                     WiFi.setSleep(false) missing or called before connecting
 *   aim drifts                    calibrate: wave the box in a figure-8, then hold still
 */

#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BNO055.h>
#include <utility/imumaths.h>
#include <WiFi.h>
#include <WiFiUdp.h>

// ======================= SETTINGS =======================
const char* WIFI_SSID = "CLIPONFPS";   // laptop hotspot name (must be 2.4 GHz)
const char* WIFI_PASS = "CLIPONFPS";   // laptop hotspot password
const int   PORT      = 4210;          // UDP port: MUST match PORT in the game's box.gd
// ========================================================

Adafruit_BNO055 bno(55, 0x28, &Wire);     // orientation sensor
WiFiUDP udp;
IPAddress laptopIP(192, 168, 137, 1);     // laptop's address on its own Windows hotspot

constexpr uint32_t sampleInterval = 10;   // ms between messages: 10 ms = 100 per second
uint32_t lastSampleAt = 0;

int shots = 0;   // trigger pull counter   (stays 0 until the trigger is added)
int rc    = 0;   // recenter change counter (stays 0 until the button is added)

// Debug counters for the once-a-second report in Serial Monitor
uint32_t sentCount  = 0;
uint32_t failCount  = 0;
uint32_t lastReport = 0;

// ------------------------------------------------------------------
// Wi-Fi helpers
// ------------------------------------------------------------------

// On this board, WiFi.status() sometimes reports 0 (idle) even while connected,
// so we also treat "we have an IP address" as connected.
bool wifiUp() {
    return WiFi.status() == WL_CONNECTED || WiFi.localIP() != IPAddress(0, 0, 0, 0);
}

// Joins the laptop hotspot. Blocks until connected, retrying every 10 seconds.
void connectWiFi() {
    WiFi.persistent(false);   // don't reuse Wi-Fi settings saved by older uploads
    WiFi.mode(WIFI_STA);
    WiFi.disconnect();        // clear any half-open connection
    delay(200);

    // Diagnostic: list visible networks. CLIPONFPS should appear here.
    // Safe to delete once Wi-Fi is reliable.
    Serial.println("Scanning for networks...");
    int n = WiFi.scanNetworks();
    for (int i = 0; i < n; i++) {
        Serial.printf("  %s  ch%d  auth=%d  signal=%d\n",
                      WiFi.SSID(i).c_str(), WiFi.channel(i),
                      WiFi.encryptionType(i), WiFi.RSSI(i));
    }

    WiFi.begin(WIFI_SSID, WIFI_PASS);
    Serial.print("Connecting to WiFi");
    unsigned long start = millis();
    while (!wifiUp()) {
        delay(250);
        Serial.printf(" status=%d", WiFi.status());
        if (millis() - start > 10000) {   // stuck for 10 s? start over
            Serial.println("\nRetrying...");
            WiFi.disconnect();
            delay(200);
            WiFi.begin(WIFI_SSID, WIFI_PASS);
            start = millis();
        }
    }

    WiFi.setSleep(false);     // Wi-Fi power saving adds lag to aiming; must be set AFTER connecting
    udp.begin(PORT);          // send FROM port 4210 too, so the laptop's firewall matches replies
    Serial.print("\nWiFi connected, IP: ");
    Serial.println(WiFi.localIP());
}

// ------------------------------------------------------------------
// Setup: runs once at power-on
// ------------------------------------------------------------------
void setup() {
    Serial.begin(115200);
    while (!Serial && millis() < 3000) {   // wait up to 3 s for Serial Monitor (doesn't block on battery)
        delay(10);
    }

    // The Feather ESP32-S2 powers its STEMMA QT / I2C port from a pin.
    // If the sensor isn't found, try LOW instead of HIGH (depends on board revision).
    #ifdef PIN_I2C_POWER
        pinMode(PIN_I2C_POWER, OUTPUT);
        digitalWrite(PIN_I2C_POWER, HIGH);
    #endif
    delay(100);

    Wire.begin();
    Wire.setClock(100000);   // 100 kHz I2C: the BNO055 is happiest at standard speed

    // NDOF = full sensor fusion (gyro + accelerometer + magnetometer), which gives absolute orientation
    if (!bno.begin(OPERATION_MODE_NDOF)) {
        Serial.println("BNO055 not found!");
        while (true) {
            delay(100);
        }
    }
    bno.setExtCrystalUse(true);
    Serial.println("BNO055 initialized.");

    // ======== ADD TRIGGER HERE (setup) ========
    // Start the LIS3DH click sensor here, e.g.:
    //   lis.begin(0x18); lis.setRange(LIS3DH_RANGE_8_G); lis.setClick(1, CLICK_THRESHOLD);

    // ======== ADD RECENTER BUTTON HERE (setup) ========
    // e.g. pinMode(RECENTER_PIN, INPUT_PULLUP);

    // Diagnostic: print WHY Wi-Fi disconnects (reason codes: 201 = network not found,
    // 202 / 15 = wrong password or security mismatch). Safe to delete later.
    WiFi.onEvent([](WiFiEvent_t event, WiFiEventInfo_t info) {
        if (event == ARDUINO_EVENT_WIFI_STA_DISCONNECTED)
            Serial.printf("\nDisconnected, reason=%d\n", info.wifi_sta_disconnected.reason);
        if (event == ARDUINO_EVENT_WIFI_STA_GOT_IP)
            Serial.println("\nGot IP!");
    });

    connectWiFi();
}

// ------------------------------------------------------------------
// Loop: runs forever
// ------------------------------------------------------------------
void loop() {
    // Reconnect if the hotspot dropped
    if (!wifiUp()) {
        connectWiFi();
    }

    // Read and discard the game's "hi" packets (they only exist to open the laptop's firewall)
    while (udp.parsePacket() > 0) {
        udp.flush();
    }

    // ======== ADD TRIGGER HERE (loop) ========
    // When the click sensor detects a trigger pull:  shots++;
    // (Ignore clicks within ~120 ms of the last shot, and while the box is swinging fast.)

    // ======== ADD RECENTER BUTTON HERE (loop) ========
    // The button latches (stays in or out), so count EVERY change as one press:
    //   if (digitalRead(RECENTER_PIN) != lastBtn) { rc++; lastBtn = ...; }  (+ ~30 ms debounce)

    uint32_t now = millis();
    if (now - lastSampleAt >= sampleInterval) {
        lastSampleAt = now;

        // Aim as a quaternion (w, x, y, z): the format the game expects.
        // Don't switch to Euler angles: they jump at 360->0 and glitch pointing straight up or down.
        imu::Quaternion q = bno.getQuat();

        // Build the message. DO NOT rename the fields or reorder q: the game parses this exact shape.
        char msg[128];
        snprintf(msg, sizeof(msg),
                 "{\"p\":1,\"q\":[%.4f,%.4f,%.4f,%.4f],\"shots\":%d,\"rc\":%d}",
                 q.w(), q.x(), q.y(), q.z(), shots, rc);

        // Send it to the laptop
        udp.beginPacket(laptopIP, PORT);
        udp.write((const uint8_t*)msg, strlen(msg));
        if (udp.endPacket()) sentCount++; else failCount++;

        // Once a second, print a status line + the latest message to Serial Monitor (115200 baud)
        if (now - lastReport >= 1000) {
            lastReport = now;
            Serial.printf("IP %s  sent %lu  failed %lu  signal %d\n",
                          WiFi.localIP().toString().c_str(),
                          (unsigned long)sentCount, (unsigned long)failCount, WiFi.RSSI());
            Serial.println(msg);
        }
    }

    delay(1);
}