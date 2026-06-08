# ESP32 WiFi Patch for Luckfox Pico Mini B
## ESP-Hosted-NG via SPI — Deployment & Compilation Guide

[Versi Bahasa Indonesia](README.md)

This document describes how to add Wi-Fi and Bluetooth functionality to the **Luckfox Pico Mini B** board using an **ESP32** co-processor (via SPI interface).

Two setup methods are available:
1. **Method 1: Using Pre-compiled Binaries** (Quick & Instant)
2. **Method 2: Compiling From Scratch** (Customization & Deeper Understanding)

---

## Required Repositories & Tools

If you plan to compile from scratch, you will need:
1. **Luckfox Pico SDK**: Official SDK for building the kernel & DTB of RV1103.
   * Repo: `https://github.com/luckfox-co/luckfox-pico`
2. **ESP-Hosted (Branch: `release/v1.0.6` or main)**: Espressif host driver and slave firmware.
   * Repo: `https://github.com/espressif/esp-hosted`
3. **ESP-IDF Toolchain**: Espressif's official toolchain for compiling and flashing ESP32 slave firmware.
   * Repo: `https://github.com/espressif/esp-idf` (v5.x recommended)
4. **Docker**: Optional but highly recommended for running the Luckfox SDK build environment (using the `luckfox-builder` image).

---

## Wiring Diagram (Pin Mapping)

Connect the physical pins of the Luckfox Pico Mini B and ESP32 Dev Board (logic level **3.3V**):

| Function | Luckfox Pico Pin | Linux GPIO | Direction (Host) | ESP32 Dev Pin |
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
> **IMPORTANT:** Connect the **VBUS (5V)** pin of the Pico to the **VIN/5V** pin of the ESP32. Do not use the **3.3V** pin, as the Pico's onboard voltage regulator is not powerful enough to supply the current required when the ESP32 Wi-Fi radio is active.

---

## 🛠️ METHOD 1: Using Pre-compiled Binaries (Quick)

Use this method if you do not want to recompile the kernel or the driver yourself. The compiled stable binary files (`boot.img` and patched driver `.ko` files) are included in this repository.

### Step 1: Automated Deployment
Connect the Luckfox Pico to your Mac/PC via USB, then run the deploy script:
```bash
cd /Users/macbook/Downloads/luckfox1/esp32_wifi_patch
./deploy_esp32_wifi.sh
```
This script will:
1. Verify the current running kernel version. If it does not match, the script flashes `boot.img` to the boot partition (`/dev/mtdblock3`) and restarts the board automatically.
2. Push the driver modules (`cfg80211.ko`, `mac80211.ko`, `libarc4.ko`, `esp32_spi.ko`) to `/oem/usr/ko/esp32/`.
3. Set up the helper loading script at `/oem/load_esp32_spi.sh` and execute it.

### Step 2: Connect to WiFi
Push the WiFi credentials config to the Luckfox board:
```bash
adb shell "cat > /etc/wpa_supplicant.conf << 'EOF'
ctrl_interface=/var/run/wpa_supplicant
ap_scan=1
update_config=1

network={
    ssid=\"YourSSID\"
    psk=fa6db89abf625328cfca6258d9f28f86366d4c639899d160cba97b0e54786170
    key_mgmt=WPA-PSK
}
EOF"
```
*(Note: You can generate the Hex PSK hash using the Python utility script at the bottom of this page).*

Run wpa_supplicant and request a DHCP IP address:
```bash
adb shell "mkdir -p /var/run/wpa_supplicant && \
  wpa_supplicant -B -i wlan0 -c /etc/wpa_supplicant.conf -D nl80211 -C /var/run/wpa_supplicant && \
  sleep 10 && udhcpc -i wlan0 -q"
```

---

## 🏗️ METHOD 2: Compiling From Scratch

Follow these steps to compile everything from raw source code.

### Step 1: Run the Docker Build Container
Launch the builder container mapping your Luckfox Pico SDK workspace:
```bash
docker run -it --name luckfox_builder -v /path/to/luckfox-pico:/workspace ubuntu:22.04 bash
```

### Step 2: Patch the Luckfox SDK (Kernel & DTS)
1. **Bluetooth Core:** Apply the Bluetooth kernel config patch (`0003-kernel-config-enable-bluetooth.patch`):
   ```bash
   cd /workspace/sysdrv/source/kernel
   git apply /path/to/patches/0003-kernel-config-enable-bluetooth.patch
   ```
2. **SPI0 Device Tree:** Resolve the Chip Select conflict on SPI0 using the DTS patch (`0002-dts-free-spi0-chipselect-for-esp32.patch`):
   ```bash
   git apply /path/to/patches/0002-dts-free-spi0-chipselect-for-esp32.patch
   ```
3. **Compile Kernel:** Build the new `boot.img` using the SDK build script:
   ```bash
   cd /workspace
   ./build.sh kernel
   ```
   The binary boot image will be generated under `output/image/boot.img`.

### Step 3: Patch & Build ESP-Hosted-NG Host Driver
1. **Import VFS Namespace:** Open `esp_hosted_ng/host/spi/esp_spi.c` and add the namespace import declaration at the top:
   ```c
   MODULE_IMPORT_NS(VFS_internal_I_am_really_a_filesystem_and_am_NOT_a_driver);
   ```
2. **Skip TX Power Query:** Apply the driver patch (`0001-skip-cmd_get_tx_power-to-avoid-SPI-timeout.patch`) to the `esp-hosted` repository:
   ```bash
   cd /workspace/esp-hosted/esp_hosted_ng/host
   patch -p1 < /path/to/patches/0001-skip-cmd_get_tx_power-to-avoid-SPI-timeout.patch
   ```
3. **Cross-Compile Driver Module:** Run `make` targeting the compiled Luckfox kernel headers directory:
   ```bash
   export PATH=/workspace/tools/linux/toolchain/arm-rockchip830-linux-uclibcgnueabihf/bin:$PATH
   make -C /workspace/sysdrv/source/objs_kernel M=$PWD ARCH=arm CROSS_COMPILE=arm-rockchip830-linux-uclibcgnueabihf-
   ```
4. **Strip Debug Symbols:**
   ```bash
   arm-rockchip830-linux-uclibcgnueabihf-strip --strip-debug esp32_spi.ko
   ```
   This shrinks the driver from ~2.6 MB to ~73 KB, saving precious flash memory on the board.

### Step 4: Compile & Flash ESP32 Slave Firmware
Use ESP-IDF locally on your development machine to compile and flash the slave firmware:
```bash
cp -a /path/to/esp-hosted/esp_hosted_ng/esp/esp_driver/network_adapter ./esp32_slave_firmware
cd esp32_slave_firmware

# Configure settings in sdkconfig.defaults:
# Set SPI Controller = 3 (VSPI), Handshake = 4, DataReady = 2.

source ~/esp/esp-idf/export.sh
idf.py set-target esp32
idf.py build
idf.py -p /dev/cu.usbserial-XXXX flash monitor
```

---

## Detailed Explanations of Patches

* **`0001-skip-cmd_get_tx_power-to-avoid-SPI-timeout.patch`**
  Bypasses the `cmd_get_tx_power` query when bringing the interface up (`ifconfig wlan0 up`). This command frequently times out over the SPI bus during early boot, crashing `wpa_supplicant`. It hardcodes a default transmit power of `20dBm` (`priv->tx_pwr = 80`).
  
* **`0002-dts-free-spi0-chipselect-for-esp32.patch`**
  Deletes display driver `fbtft@0` and generic `spidev@0` child nodes under `&spi0` to free up Chip Select 0 (`GPIO1_C0`) completely for the `esp32_spi.ko` driver.
  
* **`0003-kernel-config-enable-bluetooth.patch`**
  Adds `CONFIG_BT=y` to the Luckfox defconfig to enable core Bluetooth subsystems inside the kernel. The driver depends on Bluetooth core functions (like `hci_alloc_dev` and `hci_register_dev`) and fails to load without them.

---

## 💡 Hex PSK Hash Generator (Python)
Use this script to convert your plain-text SSID and password into a WPA Hex PSK:
```python
python3 -c "
import hashlib, binascii
ssid = b'YourSSID'
pwd  = b'YourPassword'
dk = hashlib.pbkdf2_hmac('sha1', pwd, ssid, 4096, 32)
print(binascii.hexlify(dk).decode())
"
```
Place the resulting string into the `psk=` value in your `/etc/wpa_supplicant.conf` file without quotes.
