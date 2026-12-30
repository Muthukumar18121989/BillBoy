#!/usr/bin/env bash
# Schedules a warranty reminder, moves the emulator's clock past it and fails
# unless the notification appears. Usage: android-reminder-test.sh <apk>
set -euo pipefail

package=com.billboy.billboy
adb root
adb wait-for-device
adb uninstall "$package" > /dev/null 2>&1 || true
adb install "$1"
adb shell pm grant "$package" android.permission.POST_NOTIFICATIONS
adb logcat -c
adb shell am start -W -n "$package/.MainActivity"

for _ in $(seq 1 30); do
  adb logcat -d > smoke-reminder-logcat.txt
  grep -q REMINDERS_SYNCED smoke-reminder-logcat.txt && break
  sleep 1
done
if ! grep -q REMINDERS_SYNCED smoke-reminder-logcat.txt || grep "ReminderService failed" smoke-reminder-logcat.txt; then
  echo "::error::Reminders were not scheduled"
  grep -E "flutter|AndroidRuntime" smoke-reminder-logcat.txt || true
  exit 1
fi

# Close the app: the reminder must arrive without it.
adb shell input keyevent KEYCODE_HOME
adb shell am kill "$package"

# Noon tomorrow. Inexact alarms may arrive some time after 9 am.
now=$(adb shell date +%s | tr -d '\r')
adb shell settings put global auto_time 0
adb shell date "$(date -u -d "@$((now + 86400))" +%m%d1200%Y.00)"

for _ in $(seq 1 60); do
  if adb shell dumpsys notification --noredact | grep -q "Smoke Test Phone warranty ends in 1 day"; then
    adb shell cmd statusbar expand-notifications
    sleep 2
    adb exec-out screencap -p > smoke-reminder.png
    echo "The warranty reminder appeared"
    exit 0
  fi
  sleep 1
done
echo "::error::The warranty reminder did not appear"
adb shell dumpsys alarm | grep -A8 "$package" || true
exit 1
