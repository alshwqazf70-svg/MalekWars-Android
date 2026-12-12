#!/usr/bin/env bash
set -euo pipefail

# Wait for the parallel Android APK job to publish its debug artifact.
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
adb shell pm clear com.malekwars.android
adb logcat -c
adb shell monkey -p com.malekwars.android -c android.intent.category.LAUNCHER 1

wait_for_log() {
  local marker="$1"
  local timeout_seconds="$2"
  local elapsed=0
  while [ "$elapsed" -lt "$timeout_seconds" ]; do
    if adb logcat -d -s godot:I godot:E | grep -Fq "$marker"; then
      return 0
    fi
    sleep 2
    elapsed=$((elapsed + 2))
  done
  echo "Timed out waiting for Android runtime marker: $marker"
  adb logcat -d > build/android-runtime/logcat.txt
  return 1
}

# Godot can take longer to initialize on a virtualized Android GPU. Wait for
# the actual first-run screen instead of tapping through a boot/ANR dialog.
wait_for_log "NAME_KINGDOM_UI_READY" 90
adb exec-out screencap -p > build/android-runtime/startup.png
test -s build/android-runtime/startup.png

# Dismiss Android's one-time immersive-mode confirmation, then confirm the
# initial kingdom name using the known 1080x1920 emulator layout.
adb shell input tap 875 540
sleep 2
adb shell input tap 540 965
wait_for_log "TITLE_MENU_UI_READY" 45
adb exec-out screencap -p > build/android-runtime/title.png
test -s build/android-runtime/title.png

# Open Play from the title screen and wait for the actual 3D kingdom scene.
adb shell input tap 540 855
wait_for_log "SCENE_READY: res://scenes/kingdom.tscn" 75
sleep 8
adb exec-out screencap -p > build/android-runtime/kingdom.png
test -s build/android-runtime/kingdom.png
adb logcat -d > build/android-runtime/logcat.txt

if grep -E "FATAL EXCEPTION|Fatal signal|SIGSEGV|SCRIPT ERROR|Parse Error|EGL_BAD|OpenGL ES.*failed|Vulkan.*failed|مورد الخط غير موجود|تعذر تحميل مورد الخط" build/android-runtime/logcat.txt; then
  echo "Android runtime reported a fatal/script/font/graphics error"
  exit 1
fi

python3 -m venv /tmp/malekwars-pillow
/tmp/malekwars-pillow/bin/pip install --disable-pip-version-check pillow
/tmp/malekwars-pillow/bin/python - <<'PY'
from PIL import Image
from pathlib import Path

for name in ("startup.png", "title.png", "kingdom.png"):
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
