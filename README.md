# ESP32 WiFi Patch for Luckfox Pico Mini B
## ESP-Hosted-NG via SPI — Deployment & Compilation Guide

[English Version](README_EN.md)

Dokumen ini menjelaskan cara menambahkan fungsionalitas Wi-Fi dan Bluetooth pada board **Luckfox Pico Mini B** menggunakan co-processor **ESP32** (via SPI). 

Tersedia **2 cara** untuk mengimplementasikannya:
1. **Cara 1: Menggunakan Berkas Pre-compiled** (Cepat & Instan)
2. **Cara 2: Kompilasi Ulang dari Awal** (Kustomisasi & Pemahaman Source Code)

---

## Repositori & Tools yang Dibutuhkan

Jika Anda ingin melakukan kompilasi dari awal, Anda memerlukan repositori berikut:
1. **Luckfox Pico SDK**: SDK resmi untuk build kernel & DTB RV1103.
   * Repo: `https://github.com/luckfox-co/luckfox-pico`
2. **ESP-Hosted (Branch: `release/v1.0.6` atau main)**: Driver host Linux dan firmware slave.
   * Repo: `https://github.com/espressif/esp-hosted`
3. **ESP-IDF Toolchain**: Toolchain resmi Espressif untuk compile dan flash firmware ESP32.
   * Repo: `https://github.com/espressif/esp-idf` (Rekomendasi versi v5.x)
4. **Docker**: Opsional, tetapi sangat disarankan untuk menjalankan build environment Luckfox SDK (menggunakan image `luckfox-builder`).

---

## Skema Koneksi Pin (Wiring Diagram)

Hubungkan pin fisik Luckfox Pico Mini B dan ESP32 Dev Board (level logika **3.3V**):

| Fungsi | Pin Luckfox Pico | GPIO Linux | Arah (Host) | Pin ESP32 Dev |
| :--- | :--- | :--- | :--- | :--- |
| **SPI0_CLK** | Pin 20 (`GPIO1_C1`) | SPI0 Clock | Output | `GPIO18` |
| **SPI0_MISO**| Pin 22 (`GPIO1_C3`) | SPI0 MISO  | Input  | `GPIO19` |
| **SPI0_MOSI**| Pin 21 (`GPIO1_C2`) | SPI0 MOSI  | Output | `GPIO23` |
| **SPI0_CS0** | Pin 19 (`GPIO1_C0`) | SPI0 CS    | Output | `GPIO5`  |
| **Handshake**| Pin 34 (`GPIO1_C7`) | `GPIO55`   | Input  | `GPIO4`  |
| **Data Ready**| Pin 35 (`GPIO1_C6`)| `GPIO54`   | Input  | `GPIO2`  |
| **Reset/EN** | Pin 37 (`GPIO1_C4`) | `GPIO52`   | Output | `EN/RST` |
| **Power**    | VBUS (5V)           | -          | -      | `VIN/5V` |
| **GND**      | Pin 38 / 40         | Ground     | -      | `GND`    |

> [!WARNING]
> **PENTING:** Gunakan pin **VBUS (5V)** dari Pico ke pin **VIN/5V** ESP32. Jangan menggunakan pin **3.3V** karena regulator daya Pico tidak cukup kuat menyuplai arus saat Wi-Fi ESP32 aktif (bisa memicu kerusakan atau bootloop).

---

## 🛠️ CARA 1: Menggunakan Berkas Pre-compiled (Cepat)

Gunakan opsi ini jika Anda tidak ingin melakukan kompilasi ulang kernel atau driver. Seluruh berkas biner stabil (`boot.img` dan driver `.ko` yang sudah dipatch) telah disertakan di folder ini.

### Langkah 1: Flash & Salin Driver Otomatis
Hubungkan Luckfox Pico via USB ke Mac/PC Anda, lalu jalankan script deploy:
```bash
cd /Users/macbook/Downloads/luckfox1/esp32_wifi_patch
./deploy_esp32_wifi.sh
```
Script ini akan:
1. Memeriksa versi kernel berjalan. Jika belum sesuai, script akan mem-flash `boot.img` ke partisi boot (`/dev/mtdblock3`) dan mereboot board secara otomatis.
2. Menyalin modul-modul driver (`cfg80211.ko`, `mac80211.ko`, `libarc4.ko`, `esp32_spi.ko`) ke `/oem/usr/ko/esp32/`.
3. Memasang script pemuat driver di `/oem/load_esp32_spi.sh` dan menjalankannya.

### Langkah 2: Koneksi WiFi
Kirim kredensial WiFi ke Luckfox:
```bash
adb shell "cat > /etc/wpa_supplicant.conf << 'EOF'
ctrl_interface=/var/run/wpa_supplicant
ap_scan=1
update_config=1

network={
    ssid=\"Kaylaa\"
    psk=fa6db89abf625328cfca6258d9f28f86366d4c639899d160cba97b0e54786170
    key_mgmt=WPA-PSK
}
EOF"
```
*(Catatan: Anda dapat membuat HASH PSK untuk password kustom menggunakan python script yang ada di bagian bawah dokumen ini).*

Jalankan wpa_supplicant dan minta IP dinamis:
```bash
adb shell "mkdir -p /var/run/wpa_supplicant && \
  wpa_supplicant -B -i wlan0 -c /etc/wpa_supplicant.conf -D nl80211 -C /var/run/wpa_supplicant && \
  sleep 10 && udhcpc -i wlan0 -q"
```

---

## 🏗️ CARA 2: Kompilasi Ulang dari Awal (Compile from Scratch)

Ikuti langkah-langkah di bawah ini untuk membangun seluruh sistem dari source code mentah.

### Langkah 1: Setup Lingkungan Build (Docker)
Jalankan kontainer builder dengan memetakan repositori SDK Luckfox:
```bash
docker run -it --name luckfox_builder -v /path/to/luckfox-pico:/workspace ubuntu:22.04 bash
```
*(Pastikan dependencies seperti `bc`, `bison`, `flex`, `rsync`, dan toolchain compiler ARM uClibc sudah terpasang).*

### Langkah 2: Patching Kernel & Device Tree Luckfox
1. **Bluetooth Core:** Salin dan aplikasikan file patch Bluetooth (`0003-kernel-config-enable-bluetooth.patch`) ke repositori kernel SDK Luckfox:
   ```bash
   cd /workspace/sysdrv/source/kernel
   git apply /path/to/patches/0003-kernel-config-enable-bluetooth.patch
   ```
2. **SPI0 Device Tree:** Lepaskan konflik Chip Select pada SPI0 dengan mengaplikasikan patch DTS (`0002-dts-free-spi0-chipselect-for-esp32.patch`):
   ```bash
   git apply /path/to/patches/0002-dts-free-spi0-chipselect-for-esp32.patch
   ```
3. **Kompilasi Kernel:** Jalankan skrip build SDK Luckfox untuk merakit kernel baru (`boot.img`):
   ```bash
   cd /workspace
   ./build.sh kernel
   ```
   Biner boot image akan dihasilkan di folder `output/image/boot.img`.

### Langkah 3: Patching & Kompilasi Driver ESP-Hosted-NG
1. **Import Namespace VFS:** Buka berkas `esp_hosted_ng/host/spi/esp_spi.c` lalu tambahkan baris berikut di bagian atas berkas:
   ```c
   MODULE_IMPORT_NS(VFS_internal_I_am_really_a_filesystem_and_am_NOT_a_driver);
   ```
2. **Skip TX Power Query:** Terapkan patch `0001-skip-cmd_get_tx_power-to-avoid-SPI-timeout.patch` pada repositori `esp-hosted`:
   ```bash
   cd /workspace/esp-hosted/esp_hosted_ng/host
   patch -p1 < /path/to/patches/0001-skip-cmd_get_tx_power-to-avoid-SPI-timeout.patch
   ```
3. **Kompilasi Modul Driver:** Jalankan perintah `make` dengan menargetkan kernel objs compiler cross-ARM:
   ```bash
   export PATH=/workspace/tools/linux/toolchain/arm-rockchip830-linux-uclibcgnueabihf/bin:$PATH
   make -C /workspace/sysdrv/source/objs_kernel M=$PWD ARCH=arm CROSS_COMPILE=arm-rockchip830-linux-uclibcgnueabihf-
   ```
4. **Penyusutan Ukuran Driver (Strip Debug Symbols):**
   ```bash
   arm-rockchip830-linux-uclibcgnueabihf-strip --strip-debug esp32_spi.ko
   ```
   Ukurannya akan menyusut dari ~2.6 MB menjadi ~73 KB, sangat hemat untuk penyimpanan flash.

### Langkah 4: Compile & Flash Firmware ESP32 Slave
Gunakan ESP-IDF di komputer lokal Mac Anda untuk merakit firmware:
```bash
# Salin source code firmware slave
cp -a /path/to/esp-hosted/esp_hosted_ng/esp/esp_driver/network_adapter ./esp32_slave_firmware
cd esp32_slave_firmware

# Konfigurasikan pin default melalui sdkconfig.defaults
# Masukkan parameter SPI Controller = 3 (VSPI), Handshake = 4, DataReady = 2, Reset = 52.

source ~/esp/esp-idf/export.sh
idf.py set-target esp32
idf.py build
idf.py -p /dev/cu.usbserial-XXXX flash monitor
```

---

## Penjelasan Berkas Patch di Folder `patches/`

* **`0001-skip-cmd_get_tx_power-to-avoid-SPI-timeout.patch`**
  Memotong panggilan fungsi kueri daya pancar (`cmd_get_tx_power`) saat adapter diaktifkan (`ifconfig wlan0 up`). Panggilan ini seringkali menyebabkan *command timeout* karena ketidakstabilan bus SPI pada kecepatan inisiasi awal, yang berujung pada crash program `wpa_supplicant`. Nilai daya pancar diganti statis ke 20dBm (`priv->tx_pwr = 80`).
  
* **`0002-dts-free-spi0-chipselect-for-esp32.patch`**
  Menghilangkan deklarasi display driver `fbtft@0` dan generic `spidev@0` di bus `&spi0` untuk membebaskan jalur Chip Select 0 (`GPIO1_C0`) secara penuh sehingga dapat digunakan langsung oleh driver `esp32_spi.ko`.
  
* **`0003-kernel-config-enable-bluetooth.patch`**
  Menambahkan setelan `CONFIG_BT=y` pada defconfig agar kernel Linux build Luckfox menyertakan pustaka Bluetooth inti. Tanpa patch ini, modul `esp32_spi.ko` tidak bisa dimuat karena kekurangan dependensi simbol Bluetooth kernel.

---

## 💡 Tips Generator Password Hash (Mac/Linux)
Gunakan python script berikut di komputer Anda untuk mengonversi SSID dan Password WiFi menjadi HASH PSK hex:
```python
python3 -c "
import hashlib, binascii
ssid = b'NamaSSIDAnda'
pwd  = b'PasswordWiFiAnda'
dk = hashlib.pbkdf2_hmac('sha1', pwd, ssid, 4096, 32)
print(binascii.hexlify(dk).decode())
"
```
Salin hasilnya dan masukkan ke nilai parameter `psk=` di `/etc/wpa_supplicant.conf` tanpa tanda kutip.
