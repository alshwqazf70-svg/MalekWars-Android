#!/usr/bin/env bash
set -euo pipefail

# The emulator boots in parallel with android-apk. Wait for that job to
# publish its debug APK artifact without serializing boot.
mkdir -p build/android-runtime
APK_READY=0
for attempt in $(seq 1 90); do
  rm -rf /tmp/malekwars-apk-artifact
  if gh run download "$GITHUB_RUN_ID" --repo "$GITHUB_REPOSITORY" \
    --name MalekWars-debug-apk --dir /tmp/malekwars-apk-artifact \
    >/tmp/malekwars-artifact-download.log 2>&1; then
    APK_PATH="$(find /tmp/malekwars-apk-artifact -type f -name 'MalekWars-debug.apk' -print -quit)"
    if [ -n "$APK_PATH" ]; then
      cp "$APK_PATH" build/MalekWars-debug.apk
      APK_READY=1
      break
    fi
  fi
  echo "Waiting for parallel APK build artifact ($attempt/90)..."
  sleep 10
done
if [ "$APK_READY" -ne 1 ]; then
  cat /tmp/malekwars-artifact-download.log || true
  echo "Timed out waiting for MalekWars-debug-apk artifact"
  exit 1
fi

test -s build/MalekWars-debug.apk
ls -lh build/MalekWars-debug.apk
adb wait-for-device
adb install -r build/MalekWars-debug.apk
adb logcat -c
adb shell am force-stop com.malekwars.android
adb shell monkey -p com.malekwars.android -c android.intent.category.LAUNCHER 1
sleep 15
adb shell screencap -p /sdcard/malekwars-startup.png
adb pull /sdcard/malekwars-startup.png build/android-runtime/startup.png
adb shell input tap 540 945
sleep 6
adb shell input tap 540 900
sleep 25
adb shell screencap -p /sdcard/malekwars-kingdom.png
adb pull /sdcard/malekwars-kingdom.png build/android-runtime/kingdom.png
adb logcat -d > build/android-runtime/logcat.txt
grep -q "NAME_KINGDOM_UI_READY" build/android-runtime/logcat.txt
grep -q "SCENE_READY: res://scenes/kingdom.tscn" build/android-runtime/logcat.txt
if grep -E "FATAL EXCEPTION|SCRIPT ERROR|Parse Error|EGL_BAD|OpenGL ES.*failed|Vulkan.*failed" build/android-runtime/logcat.txt; then
  echo "Android runtime reported a fatal/script/graphics error"
  exit 1
fi

python3 -m venv /tmp/malekwars-pillow
/tmp/malekwars-pillow/bin/pip install --disable-pip-version-check pillow
/tmp/malekwars-pillow/bin/python - <<'PY'
from PIL import Image
from pathlib import Path

for name in ("startup.png", "kingdom.png"):
    path = Path("build/android-runtime") / name
    image = Image.open(path).convert("RGB")
    image.thumbnail((240, 400))
    colors = image.quantize(colors=64).getcolors(240 * 400) or []
    distinct = len(colors)
    pixels = list(image.getdata())
    bright = sum(1 for red, green, blue in pixels if max(red, green, blue) > 35)
    coverage = bright / max(1, len(pixels))
    print(f"ANDROID_SCREEN_CHECK {name}: size={image.size} distinct={distinct} non_dark={coverage:.3f}")
    if distinct < 18 or coverage < 0.08:
        raise SystemExit(f"Android screen appears blank: {name}")
PY
