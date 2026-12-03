#!/system/bin/sh
MODDIR=${0%/*}
FP_FILE="$MODDIR/build.fp"

if [ -f "$FP_FILE" ]; then
  SAVED_FP=$(cat "$FP_FILE")
  CURR_FP=$(getprop ro.build.fingerprint)
  if [ -n "$CURR_FP" ] && [ "$SAVED_FP" != "$CURR_FP" ]; then
    rm -f "$MODDIR/system/bin/dumpsys"
    touch "$MODDIR/disable"
  fi
fi
