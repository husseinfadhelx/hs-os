# VFONE Moon stock firmware backup (clean)

As far as I know there is no public firmware for this phone, so I am sharing my own full flash backup, taken with Miracle Box.

- File: `VFONE-Moon-SC7731C-stock-clean.mira.gz` on the [v1.0 release](https://github.com/husseinfadhelx/hs-os/releases) (680 MB; unpacks to 5,883,555,840 bytes with 7-Zip or `gunzip`)
- SHA-256 of the unpacked `.mira`: `56d4e3334ee564b73e08ed1468ab370f39eb9ddb0dd57726e211d3bd573dece5`
- Build: `J106C_VFONE_Moon_B18_V001_20210415`, Android 6.0, kernel 3.10.65, SC7731C
- Partitions inside: splloader, wmodem, wdsp, wcnmodem, logo, fbootlogo, boot, recovery, persist, system, cache, userdata

## What was removed before sharing

| Partition | Change | Why |
|---|---|---|
| prodnv | filled with zeros | holds the phone's IMEI and production data |
| wfixnv1 | filled with zeros | holds the phone's IMEI and RF calibration |
| userdata | filled with zeros | user data, saved Wi-Fi networks |
| cache | replaced with an empty ext4 of the same size | logs held the device serial number |

Everything else is byte-for-byte the original.

## Before you restore it

Because `prodnv` and `wfixnv1` are blank, a phone restored from this file needs **its own** NV backup, or it will have no IMEI and weak or no signal. Back up your own phone's NV partitions first. Do not write someone else's IMEI to a phone.

Restore the full file only to a VFONE Moon with the same board (SC7731C, 480×960). The first boot after restore will be a factory-reset state.
