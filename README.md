# HS OS: turning a cheap Android phone into an IIoT gateway

[العربية](README.ar.md)

HS OS is my attempt to take a **VFONE Moon**, a low-cost Android phone (Spreadtrum **SC7731C**, quad Cortex-A7 at 1.2 GHz, 1 GB RAM, 480×960 screen, Android 6.0), and turn it into a dedicated **field gateway and touch HMI** for ESP32 sensor nodes.

A phone like this already has a screen, a battery (built-in UPS), Wi-Fi, Bluetooth and a SIM modem. Used as a gateway it costs a fraction of an industrial panel. The hard part is that the phone has **no kernel source, no unlocked tooling and no public firmware**, so most of the work was reverse engineering.

The project went through two attempts. Both are in this repo.

## Attempt 1: Android kiosk gateway (worked on the device)

`android-kiosk/` is a native Android app (`com.hsos.kiosk`, Java, API 23) that replaces the launcher:

- **TcpMasterService**: background TCP server on port 8080. Each ESP32 slave connects, sends JSON telemetry and receives commands. Every client runs in its own thread.
- **NetworkEngine**: switches the phone's Wi-Fi hotspot on and off (through the hidden `setWifiApEnabled` API) so slaves can join the phone directly, and controls Bluetooth.
- **KioskLauncherActivity / KioskService / BootReceiver**: the app is the HOME screen, starts on boot, restarts itself, and keeps the screen on.
- **MainActivity**: landscape control panel with hotspot, Bluetooth, Wi-Fi and TCP server toggles, slave count, status and live telemetry.

`android-kiosk/scripts/` holds the device-side work. The phone was rooted with Magisk, then:

- `hs_recon.sh` collected a full hardware profile (`docs/device-recon.txt`, serial numbers and addresses removed)
- `debloat.sh` and `lockdown.sh` removed or disabled the stock apps, keyguard and hardware buttons
- `deploy.sh` / `deploy.ps1` installed the app as a privileged system app, granted its permissions and set it as the default launcher

The kiosk app was installed and running on the phone. The aggressive purge of system packages then put Android into a crash loop. `fix_boot.sh`, `post-fs-data.sh` (a Magisk boot script that makes Android rebuild `packages.xml`) and `fix_packages.zip` are the recovery steps.

## Firmware recovery tools

`firmware-tools/` works on a full flash backup taken with Miracle Box (`.mira` file):

- `analyze_mira*.py`: step-by-step reverse engineering of the undocumented `.mira` layout and the ext4 system partition inside it
- `extract_partitions.py`, `extract_mira*.py`: cut boot, recovery, system and cache images out of the backup
- `carve_boot.py`: finds the `ANDROID!` header, parses the v0 boot image and writes an exact `boot.img`
- `flash_partitions.ps1`: writes the images back over ADB/fastboot, waiting for the phone at every step
- `monitor_devices.ps1`: watches Windows USB/COM devices in real time to catch the Spreadtrum download mode

## Attempt 2: postmarketOS port (built, boot not confirmed)

`postmarketos/` ports real Linux (postmarketOS, Alpine based) to the phone:

- `pmaports/device/testing/device-vfone-moon/deviceinfo`: screen, touch, USB IDs, boot image offsets and command line, all measured from the device
- `pmaports/device/testing/linux-vfone-moon/APKBUILD`: since the SC7731C kernel source is not public, it packages the stock 3.10.65 kernel taken from `boot.img`
- `setup_pmos_vfone_moon.sh`: one script that runs pmbootstrap inside WSL and builds the boot image and rootfs

The build produced a boot image and rootfs image. Booting them on the phone is the next step and is not confirmed yet.

### Kiosk screen: `kiosk-web/`

The landscape screen the phone shows after boot: uptime, SSH and network state, RAM and storage, plus terminal and settings tabs. `backend.sh` reads `/proc` every 3 seconds and writes `data.json` to the web root (`/var/www/localhost/htdocs`), and the page reads that file. RAM, storage, uptime and IP are live; the terminal tab and the settings toggles are visual only for now.

![Kiosk screen: uptime, SSH, network, RAM and storage](docs/screenshots/kiosk-home.webp)

<sub>Screenshot of the real page in a desktop browser at the phone's landscape size, with a sample `data.json`.</sub>

## Status

| Part | State |
|---|---|
| Hardware recon | done |
| Kiosk gateway app | built, installed and running on the phone |
| Debloat / lockdown | done, caused a boot loop, recovery scripts included |
| Firmware backup tools | done |
| postmarketOS image | built, boot test pending |

## Firmware backup

A cleaned full backup of the stock firmware (IMEI, user data and logs removed) is attached to the release. Read [docs/firmware-backup.md](docs/firmware-backup.md) before using it.

The APK builds, the Android SDK and the debug keystore are not in this repo.

## Warning

These scripts remount `/system`, delete system apps and remove the lock screen. They can brick a phone. Use them only on a device you own and have a full backup of.

## Author

Hussein Fadhel Ahmed, control and automation engineer, Basra, Iraq. [husseinfadhel.com](https://husseinfadhel.com)

MIT licence.
