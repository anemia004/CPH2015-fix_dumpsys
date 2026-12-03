SKIPUNZIP=1

ui_print "- Extracting module files"
unzip -o "$ZIPFILE" 'module.prop' 'post-fs-data.sh' -d "$MODPATH" >&2

# Locate magiskboot (Magisk, KernelSU, APatch)
MAGISKBOOT=""
for bin in \
  /data/adb/magisk/magiskboot \
  /data/adb/ksu/bin/magiskboot \
  /data/adb/ap/bin/magiskboot \
  "$(command -v magiskboot 2>/dev/null)"; do
  if [ -n "$bin" ] && [ -x "$bin" ]; then
    MAGISKBOOT="$bin"
    break
  fi
done
[ -n "$MAGISKBOOT" ] || abort "! magiskboot not found. Flash from Magisk, KernelSU, or APatch."

# Locate untouched stock dumpsys (supports clean re-flash / upgrades)
SRC_BIN=""
OLD_STOCK="/data/adb/modules/$MODID/dumpsys.stock"
MIRROR_BIN=""
if command -v magisk >/dev/null 2>&1; then
  M_PATH="$(magisk --path 2>/dev/null)"
  [ -f "$M_PATH/.magisk/mirror/system/bin/dumpsys" ] && MIRROR_BIN="$M_PATH/.magisk/mirror/system/bin/dumpsys"
fi

if [ -f "$OLD_STOCK" ]; then
  SRC_BIN="$OLD_STOCK"
elif [ -n "$MIRROR_BIN" ]; then
  SRC_BIN="$MIRROR_BIN"
elif [ -f /system/bin/dumpsys ]; then
  SRC_BIN="/system/bin/dumpsys"
elif [ -f /system_root/system/bin/dumpsys ]; then
  SRC_BIN="/system_root/system/bin/dumpsys"
else
  abort "! /system/bin/dumpsys not found."
fi

# Guard against upgrading on top of a manual fix without a stock backup
if $BOOTMODE && [ ! -f "$OLD_STOCK" ] && [ -z "$MIRROR_BIN" ]; then
  TEST_OUT=$("$SRC_BIN" -l 2>&1)
  if [ $? -eq 0 ] && ! echo "$TEST_OUT" | grep -qi "not allow dumpsys"; then
    abort "! dumpsys already works as root. Remove any older manual fix and reboot first."
  fi
fi

# Verify OEM root block exists
if ! grep -Fqa "not allow dumpsys when user is root role" "$SRC_BIN"; then
  abort "! OEM root-role restriction not found in dumpsys. Module not needed."
fi

mkdir -p "$MODPATH/system/bin"
cp -af "$SRC_BIN" "$MODPATH/dumpsys.stock"
cp -af "$SRC_BIN" "$MODPATH/system/bin/dumpsys"
TARGET="$MODPATH/system/bin/dumpsys"

PATCHED=0

# Tier 1: Exact ARM64 branch patch (cbnz w0, 0x4090 -> b 0x4090)
ui_print "- Attempting branch-level root-check bypass"
"$MAGISKBOOT" hexpatch "$TARGET" \
  58feff9720040035 \
  58feff9721000014 >/dev/null 2>&1

if ! cmp -s "$MODPATH/dumpsys.stock" "$TARGET"; then
  ui_print "- Applied 4-byte ARM64 branch patch (zero side effects)"
  PATCHED=1
fi

# Tier 2: Fallback SELinux context whitelist patch for other OEM builds
if [ "$PATCHED" -eq 0 ] && grep -Fqa "u:r:rutilsdaemon:s0" "$TARGET"; then
  CTX=$(tr -d '\0\r\n' < /proc/self/attr/current 2>/dev/null)
  [ -z "$CTX" ] && CTX="u:r:magisk:s0"

  if [ "${#CTX}" -le 19 ]; then
    CTX_HEX=$(printf '\%s' "$CTX" | od -An -tx1 | tr -d ' \n')
    while [ "${#CTX_HEX}" -lt 38 ]; do
      CTX_HEX="${CTX_HEX}00"
    done

    ui_print "- Branch offset differs; falling back to SELinux context patch ($CTX)"
    "$MAGISKBOOT" hexpatch "$TARGET" \
      753a723a727574696c736461656d6f6e3a7330 \
      "$CTX_HEX" >/dev/null 2>&1

    if ! cmp -s "$MODPATH/dumpsys.stock" "$TARGET"; then
      ui_print "- Applied SELinux context whitelist patch"
      PATCHED=1
    fi
  fi
fi

[ "$PATCHED" -eq 1 ] || abort "! Could not patch dumpsys on this firmware build."

# Match stock ownership (root:shell), mode (0755), and SELinux label
set_perm "$TARGET" 0 2000 0755 u:object_r:system_file:s0
chmod 0644 "$MODPATH/dumpsys.stock"

# Live self-test when flashing inside Android
if $BOOTMODE; then
  ui_print "- Running live self-test as uid 0"
  OUT=$("$TARGET" -l 2>&1)
  RC=$?
  if [ "$RC" -ne 0 ] \vert{}\vert{} echo "$OUT" | grep -qi "not allow dumpsys"; then
    abort "! Self-test failed (exit $RC):$OUT"
  fi
  getprop ro.build.fingerprint > "$MODPATH/build.fp"
  ui_print "- Self-test passed"
fi

ui_print "- Done! Reboot to apply."
