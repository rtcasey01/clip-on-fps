#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BNO055.h>
#include <utility/imumaths.h>
#include <WiFi.h>
#include <WiFiUdp.h>

// ---------- Settings ----------
const char* WIFI_SSID = "CLIPONFPS";   // laptop hotspot name (2.4 GHz)
const char* WIFI_PASS = "CLIPONFPS";   // laptop hotspot password
const int   PORT      = 4210;          // port Godot listens on
// ------------------------------

Adafruit_BNO055 bno(55, 0x28, &Wire);
WiFiUDP udp;
IPAddress laptopIP(192, 168, 137, 1);  // the laptop is always .1 on its own Windows hotspot

constexpr uint32_t sampleInterval = 10;  // 10 ms = 100 messages per second
uint32_t lastSampleAt = 0;

int shots = 0;   // trigger count  (stays 0 until the click sensor is added)
int rc    = 0;   // recenter count (stays 0 until the button is added)

// Send report counters
uint32_t sentCount = 0;
uint32_t failCount = 0;
uint32_t lastReport = 0;

bool wifiUp() {
    return WiFi.status() == WL_CONNECTED || WiFi.localIP() != IPAddress(0, 0, 0, 0);
}

void connectWiFi() {
    WiFi.persistent(false);
    WiFi.mode(WIFI_STA);
    WiFi.disconnect();
    delay(200);

    // Diagnostics: which networks can the board see?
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
        if (millis() - start > 10000) {          // stuck 10 s? start over
            Serial.println("\nRetrying...");
            WiFi.disconnect();
            delay(200);
            WiFi.begin(WIFI_SSID, WIFI_PASS);
            start = millis();
        }
    }
    WiFi.setSleep(false);        // power saving makes aim laggy; set AFTER connecting
    udp.begin(PORT);             // open the UDP socket once we're connected
    Serial.print("\nWiFi connected, IP: ");
    Serial.println(WiFi.localIP());
}

void setup() {
    Serial.begin(115200);
    while (!Serial && millis() < 3000) {
        delay(10);
    }

    // Enable STEMMA QT power
    #ifdef PIN_I2C_POWER
        pinMode(PIN_I2C_POWER, OUTPUT);
        digitalWrite(PIN_I2C_POWER, HIGH);
    #endif
    delay(100);

    Wire.begin();
    Wire.setClock(100000);

    if (!bno.begin(OPERATION_MODE_NDOF)) {
        Serial.println("BNO055 not found!");
        while (true) {
            delay(100);
        }
    }
    bno.setExtCrystalUse(true);
    Serial.println("BNO055 initialized.");

    // Diagnostics: print WHY it disconnects
    WiFi.onEvent([](WiFiEvent_t event, WiFiEventInfo_t info) {
        if (event == ARDUINO_EVENT_WIFI_STA_DISCONNECTED)
            Serial.printf("\nDisconnected, reason=%d\n", info.wifi_sta_disconnected.reason);
        if (event == ARDUINO_EVENT_WIFI_STA_GOT_IP)
            Serial.println("\nGot IP!");
    });

    connectWiFi();
}

void loop() {
    if (!wifiUp()) {
        connectWiFi();
    }

    uint32_t now = millis();
    if (now - lastSampleAt >= sampleInterval) {
        lastSampleAt = now;

        // Aim as a quaternion (w, x, y, z), the format the game expects
        imu::Quaternion q = bno.getQuat();

        // Message: {"p":1,"q":[w,x,y,z],"shots":N,"rc":N}
        char msg[128];
        snprintf(msg, sizeof(msg),
                 "{\"p\":1,\"q\":[%.4f,%.4f,%.4f,%.4f],\"shots\":%d,\"rc\":%d}",
                 q.w(), q.x(), q.y(), q.z(), shots, rc);

        udp.beginPacket(laptopIP, PORT);
        udp.write((const uint8_t*)msg, strlen(msg));
        if (udp.endPacket()) sentCount++; else failCount++;

        // Once a second: report what's happening
        if (now - lastReport >= 1000) {
            lastReport = now;
            Serial.printf("IP %s  sent %lu  failed %lu  signal %d\n",
                          WiFi.localIP().toString().c_str(),
                          (unsigned long)sentCount, (unsigned long)failCount, WiFi.RSSI());
            Serial.println(msg);   // the last message, so you can check its format
        }
    }

    delay(1);
}