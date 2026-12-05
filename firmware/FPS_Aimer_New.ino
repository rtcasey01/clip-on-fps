#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BNO055.h>
#include <utility/imumaths.h>
#include <WiFi.h>
#include <WiFiUdp.h>

// ---------- Settings ----------
const char* WIFI_SSID = "YOUR_HOTSPOT_NAME";      // <-- laptop hotspot name (2.4 GHz)
const char* WIFI_PASS = "YOUR_HOTSPOT_PASSWORD";  // <-- laptop hotspot password
const int   PORT      = 4210;                     // port Godot listens on
// ------------------------------

Adafruit_BNO055 bno(55, 0x28, &Wire);
WiFiUDP udp;
IPAddress broadcastIP(255, 255, 255, 255);   // send to everything on the hotspot

constexpr uint32_t sampleInterval = 10;      // 10 ms = 100 messages per second
uint32_t lastSampleAt = 0;

int shots = 0;   // trigger count  (stays 0 until the click sensor is added)
int rc    = 0;   // recenter count (stays 0 until the button is added)

void connectWiFi() {
    WiFi.mode(WIFI_STA);
    WiFi.setSleep(false);                    // power saving makes aim laggy
    WiFi.begin(WIFI_SSID, WIFI_PASS);
    Serial.print("Connecting to WiFi");
    while (WiFi.status() != WL_CONNECTED) {
        delay(250);
        Serial.printf(" status=%d\n", WiFi.status());
    }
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

    // Initialize I2C
    Wire.begin();
    Wire.setClock(100000);

    // Initialize BNO055
    if (!bno.begin(OPERATION_MODE_NDOF)) {
        Serial.println("BNO055 not found!");
        while (true) {
            delay(100);
        }
    }
    bno.setExtCrystalUse(true);
    Serial.println("BNO055 initialized.");

    connectWiFi();
}

void loop() {
    // Reconnect if the hotspot drops
    if (WiFi.status() != WL_CONNECTED) {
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

        udp.beginPacket(broadcastIP, PORT);
        udp.write((const uint8_t*)msg, strlen(msg));
        udp.endPacket();
    }

    delay(1);
}