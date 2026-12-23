#!/usr/bin/env bash
# Install the APK on the running emulator, start a battle with real touches,
# background/resume it and fail on crashes or script errors.
set -uo pipefail
APK="$1"
PKG=com.surgelegion.game
mkdir -p emulator

fail() {
  adb logcat -d > emulator/logcat.txt
  grep -E "FATAL|Fatal signal|SCRIPT ERROR|Parse Error|SURGE_|godot *:" emulator/logcat.txt | tail -9 |
    while IFS= read -r l; do echo "::error::$l"; done
  echo "::error::$1"
  exit 1
}

wait_for() {
  for _ in $(seq 1 60); do
    adb logcat -d | grep -Fq "$1" && return 0
    sleep 2
  done
  fail "timeout waiting for '$1'"
}

adb install -r "$APK" || fail "install failed"
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
wait_for "SURGE_SCREEN: menu"
sleep 8
# Dismiss the immersive-mode system hint if it is shown.
adb shell input keyevent KEYCODE_TAB; adb shell input keyevent KEYCODE_ENTER
sleep 2
adb exec-out screencap -p > emulator/menu.png
size=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1)
W=${size%x*}; H=${size#*x}
# The play button sits above the two navigation rows and the daily gift.
for frac in 66 70 62 74 58; do
  adb shell input tap $((W / 2)) $((H * frac / 100))
  sleep 3
  adb logcat -d | grep -Fq "SURGE_BATTLE_START" && break
done
wait_for "SURGE_BATTLE_START"
adb shell input swipe $((W / 2)) $((H * 75 / 100)) $((W * 62 / 100)) $((H * 75 / 100)) 6000
adb exec-out screencap -p > emulator/battle.png
# Background and resume: the game must pause, save and come back.
adb shell input keyevent KEYCODE_HOME
sleep 3
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 6
adb exec-out screencap -p > emulator/resumed.png
adb shell pidof "$PKG" >/dev/null || fail "process died after resume"
mem=$(adb shell dumpsys meminfo "$PKG" | grep -E "TOTAL PSS|TOTAL:" | head -1 | tr -s ' ')
echo "::notice title=Emulator memory::$mem"
adb logcat -d > emulator/logcat.txt
if grep -qE "FATAL EXCEPTION|Fatal signal|SCRIPT ERROR|Parse Error" emulator/logcat.txt; then
  fail "runtime errors in logcat"
fi
echo "::notice title=Emulator::install, launch, battle input, background and resume passed"
