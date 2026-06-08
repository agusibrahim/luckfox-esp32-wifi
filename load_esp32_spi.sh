#!/bin/sh
#
# script to load esp32_spi.ko on Luckfox Pico Mini B
#

# Reset pin GPIO 52 (GPIO1_C4)
RESETPIN=52

echo "=== Loading ESP32 SPI Hosted Driver ==="

# 1. Unload module if already loaded
if lsmod | grep -q esp32_spi; then
    echo "Uninstalling existing esp32_spi module..."
    rmmod esp32_spi 2>/dev/null
    sleep 1
fi

# 2. Insert dependencies
echo "Loading dependencies..."
insmod /oem/usr/ko/esp32/libarc4.ko 2>/dev/null
insmod /oem/usr/ko/esp32/cfg80211.ko 2>/dev/null
insmod /oem/usr/ko/esp32/mac80211.ko 2>/dev/null

# 3. Load host driver module
if [ -f "/oem/usr/ko/esp32/esp32_spi.ko" ]; then
    echo "Loading esp32_spi.ko with resetpin=${RESETPIN}..."
    insmod /oem/usr/ko/esp32/esp32_spi.ko resetpin=${RESETPIN}
else
    echo "ERROR: esp32_spi.ko not found in /oem/usr/ko/esp32/!"
    exit 1
fi

# 4. Wait for initialization
echo "Waiting for ESP32 initialization..."
sleep 4

# 5. Bring up interface
if ifconfig -a | grep -q wlan0; then
    echo "Bringing up wlan0 interface..."
    ifconfig wlan0 up
    echo "wlan0 is UP!"
else
    echo "WARNING: wlan0 interface not found. Check 'dmesg' for details."
fi

# 6. Check Bluetooth status
if hciconfig -a 2>/dev/null | grep -q hci0; then
    echo "Bluetooth hci0 interface detected!"
    hciconfig hci0 up 2>/dev/null
else
    echo "WARNING: hci0 interface not found. Check 'dmesg' for details."
fi

echo "=== Driver load process completed ==="
