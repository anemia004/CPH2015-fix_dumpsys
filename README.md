# OEM Root Dumpsys Fix

Systemless Magisk / KernelSU / APatch module that dynamically patches the stock `/system/bin/dumpsys` binary at install time to bypass OEM `uid 0` root-role restrictions.

## Problem

Certain Android 9 OEM ROMs (such as ColorOS / Oppo builds like CPH2015) hardcode a root-role block inside `/system/bin/dumpsys`:

```text
not allow dumpsys when user is root role
```

When root boot scripts (such as Morphe or ReVanced root mount `service.sh`) run `dumpsys package <pkg>` as `uid 0`, package version resolution fails and patched APKs revert to stock after reboot (`Not mounted at boot: the app was not found`).

## How It Works

1. **Dynamic on-device patching:** Copies the device's own `/system/bin/dumpsys` at install time—no proprietary binaries are bundled.
2. **Tier 1 (Branch bypass):** Patches the 4-byte ARM64 conditional branch (`cbnz`) after `getuid()` into an unconditional branch (`b`), preserving all stock strings and OEM daemon checks (`rutilsdaemon`).
3. **Tier 2 (SELinux fallback):** On builds with different instruction offsets, patches the whitelisted `u:r:rutilsdaemon:s0` context to the active root SELinux context (`u:r:magisk:s0`, `u:r:su:s0`, etc.).
4. **Install-time self-test:** Executes the patched binary (`dumpsys -l`) before completing installation and aborts automatically if it fails.
5. **OTA / ROM guard:** Records `ro.build.fingerprint` at install time and automatically disables the overlay in `post-fs-data.sh` if the ROM changes.

## Installation

1. If you previously installed a manual `dumpsys` fix, remove it and reboot first so stock `/system/bin/dumpsys` is active.
2. Download the latest `oem_root_dumpsys_fix-*.zip` from **Releases**.
3. Flash in Magisk, KernelSU, or APatch and reboot.
4. Verify as root:
   ```sh
   su -c "dumpsys -l | head -n 5"
   ```

## License

MIT
