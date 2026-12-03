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

1. Download the latest `oem_root_dumpsys_fix-*.zip` from **Releases**.
2. Flash in Magisk, KernelSU, or APatch and reboot.
3. Verify as root:
   ```sh
   su -c "dumpsys -l | head -n 5"
   ```

## Caveats & Notes

- **OTA updates & custom ROMs:** Because the module overlays a patched copy of your current firmware's `dumpsys` binary, `post-fs-data.sh` automatically disables the module if `ro.build.fingerprint` changes after an OTA or ROM flash. Re-flash the ZIP (or remove the module if your new ROM doesn't have the restriction) and reboot.
- **Dirty ROM flashes / manual fixes:** Always flash this module against an unmodified stock `/system/bin/dumpsys`. If you previously replaced `dumpsys` manually, restore the stock binary first so `dumpsys.stock` is backed up cleanly.
- **Tier 2 fallback (`rutilsdaemon`):** On firmware builds where the ARM64 branch offset doesn't match Tier 1, the fallback replaces the `u:r:rutilsdaemon:s0` SELinux context string with your active root context (`u:r:magisk:s0`, `u:r:su:s0`, etc.), which revokes `dumpsys` access from the OEM `rutilsdaemon` service while keeping all user-facing and root module functions working normally.
- **Systemless & reversible:** `/system/bin/dumpsys` on your system partition is never modified. Disabling or removing the module in your root manager restores stock behavior on the next reboot.

## License

MIT
