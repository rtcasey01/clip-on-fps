
#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BNO055.h>
#include <utility/imumaths.h>

Adafruit_BNO055 bno(55, 0x28, &Wire);

constexpr uint32_t sampleInterval = 250;
uint32_t lastSampleAt = 0;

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
}

void loop() {

    uint32_t now = millis();

    if (now - lastSampleAt >= sampleInterval) {

        lastSampleAt = now;

        imu::Vector<3> euler =
            bno.getVector(Adafruit_BNO055::VECTOR_EULER);

        float heading = euler.x();
        float pitch = euler.z();

        Serial.printf(
            "Heading: %.2f\tPitch: %.2f\n",
            heading,
            pitch
        );
    }

    delay(1);
}
