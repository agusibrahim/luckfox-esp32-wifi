#!/bin/bash
# =============================================================================
# deploy_esp32_wifi.sh
# Script deploy ESP32 WiFi (ESP-Hosted-NG) ke Luckfox Pico Mini B
# Jalankan dari Mac dengan Luckfox sudah terhubung via USB/ADB
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MODULES_DIR="$SCRIPT_DIR/modules"
KERNEL_DIR="$SCRIPT_DIR/kernel"

echo "============================================="
echo " ESP32 WiFi Deploy Script for Luckfox Pico"
echo "============================================="

# --- Cek ADB ---
if ! adb devices | grep -q "device$"; then
    echo "ERROR: Luckfox tidak terdeteksi via ADB. Hubungkan kabel USB dulu."
    exit 1
fi
echo "[1/5] Luckfox terdeteksi via ADB OK"

# --- Flash boot.img jika belum (cek kernel version) ---
KERNEL_VER=$(adb shell "cat /proc/version" 2>/dev/null | grep -o '5\.10\.[0-9]*' || echo "unknown")
if [[ "$KERNEL_VER" != "5.10.160" ]]; then
    echo "[2/5] Kernel saat ini: $KERNEL_VER — Flashing boot.img (5.10.160)..."
    adb push "$KERNEL_DIR/boot.img" /tmp/boot.img
    adb shell "dd if=/tmp/boot.img of=/dev/mtdblock3 && sync"
    echo "      boot.img flashed. Board akan reboot..."
    adb reboot
    echo "      Tunggu 15 detik..."
    sleep 15
    adb wait-for-device
    echo "      Board sudah online kembali."
else
    echo "[2/5] Kernel 5.10.160 sudah aktif — skip flash boot.img"
fi

# --- Deploy modules ---
echo "[3/5] Deploy kernel modules ke /oem/usr/ko/esp32/ ..."
adb shell "mkdir -p /oem/usr/ko/esp32"
adb push "$MODULES_DIR/libarc4.ko"    /oem/usr/ko/esp32/
adb push "$MODULES_DIR/cfg80211.ko"   /oem/usr/ko/esp32/
adb push "$MODULES_DIR/mac80211.ko"   /oem/usr/ko/esp32/
adb push "$MODULES_DIR/esp32_spi.ko"  /oem/usr/ko/esp32/
echo "      Modules deployed OK"

# --- Deploy load script ---
echo "[4/5] Deploy load_esp32_spi.sh ke /oem/ ..."
adb push "$SCRIPT_DIR/load_esp32_spi.sh" /oem/load_esp32_spi.sh
adb shell "chmod +x /oem/load_esp32_spi.sh"
echo "      Script deployed OK"

# --- Load driver ---
echo "[5/5] Menjalankan driver ESP32..."
adb shell "/oem/load_esp32_spi.sh"

echo ""
echo "============================================="
echo " DONE! Gunakan perintah ini untuk koneksi WiFi:"
echo ""
echo "  adb shell 'wpa_supplicant -B -i wlan0 -c /etc/wpa_supplicant.conf -D nl80211 -C /var/run/wpa_supplicant && sleep 10 && udhcpc -i wlan0 -q'"
echo ""
echo " Edit SSID/password di: /etc/wpa_supplicant.conf"
echo "============================================="
