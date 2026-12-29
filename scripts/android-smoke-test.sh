#!/usr/bin/env bash
# Installs the release APK on the running emulator, opens it and fails if it
# crashes or throws during startup. Usage: android-smoke-test.sh <apk>
set -euo pipefail

package=com.billboy.billboy
adb install "$1"
adb logcat -c
adb shell am start -W -n "$package/.MainActivity"
sleep 25

adb exec-out screencap -p > smoke-screenshot.png
adb logcat -d > smoke-logcat.txt

if ! adb shell pidof "$package" > /dev/null; then
  echo "::error::BillBoy is not running after launch"
  grep -A40 "FATAL EXCEPTION" smoke-logcat.txt || true
  exit 1
fi
if grep -A20 -E "E/flutter|E flutter" smoke-logcat.txt; then
  echo "::error::BillBoy threw an error during startup"
  exit 1
fi
echo "BillBoy opened without errors"
