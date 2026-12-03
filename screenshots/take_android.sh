#!/usr/bin/env bash
# Google Play phone screenshots: raw shots at exactly 1080×2400 (9:20, a current
# Pixel's shape; compose_android.py frames them on 9:16 slides), English,
# Turkish and French, on an Android emulator (Pixel-class, 420 dpi, Google APIs
# image, no Play Store). Runs on Linux with KVM (x86_64; Codemagic linux_x2) or
# on a real arm64 Mac (not Codemagic's: its Macs are VMs, HVF fails), after:
#   flutter build apk --debug -t screenshots/main.dart
# Writes screenshots/out-android-raw/<lang>/NN_<shot>.png; compose_android.py
# turns them into the slides. See screenshots/main.dart for the request/ready
# handshake, which is the same as on iOS.
#
# Environment (all optional): ANDROID_SDK_ROOT / ANDROID_HOME (the SDK),
# API (34), ABI (arm64-v8a on arm64 hosts, x86_64 otherwise), LANGS ("en tr fr"),
# SHOTS (a subset, in this order), OUT, APK, PORT (5580), RAM (MB, 2048), CORES (2).
set -euo pipefail

cd "$(dirname "$0")/.."
APK=${APK:-build/app/outputs/flutter-apk/app-debug.apk}
PKG=ca.papemosque.app
OUT=${OUT:-screenshots/out-android-raw}
read -r -a SHOTS <<< "${SHOTS:-prayer_light notifications widget times monthly news community event donate marriage language prayer_dark}"
read -r -a LANGS <<< "${LANGS:-en tr fr}"
API=${API:-34}
case "$(uname -m)" in arm64 | aarch64) ABI=${ABI:-arm64-v8a} ;; *) ABI=${ABI:-x86_64} ;; esac
SDK=${ANDROID_SDK_ROOT:-${ANDROID_HOME:?set ANDROID_SDK_ROOT}}
# The emulator reads either variable; make both name the same SDK.
export ANDROID_SDK_ROOT=$SDK ANDROID_HOME=$SDK
PORT=${PORT:-5580}
AVD=pape_play_shots
IMAGE="system-images;android-$API;google_apis;$ABI"
export ANDROID_SERIAL=emulator-$PORT
export ANDROID_AVD_HOME=${ANDROID_AVD_HOME:-$HOME/.android/avd}
W=1080 H=2400

[ -f "$APK" ] || { echo "No $APK: build it first"; exit 1; }
if [ "$(uname -s)" = Linux ] && [ ! -w /dev/kvm ]; then
  echo "No writable /dev/kvm: the emulator needs KVM (on Codemagic use instance_type linux_x2)"; exit 1
fi
ADB="$SDK/platform-tools/adb"
[ -x "$ADB" ] || ADB=$(command -v adb)
EMULATOR="$SDK/emulator/emulator"

png_size() {
  python3 -c 'import struct, sys
d = open(sys.argv[1], "rb").read(24)
assert d[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
print("%dx%d" % struct.unpack(">II", d[16:24]))' "$1"
}

# --- The system image and the AVD -------------------------------------------
if [ ! -d "$SDK/system-images/android-$API/google_apis/$ABI" ] || [ ! -x "$EMULATOR" ]; then
  SDKMANAGER=$(command -v sdkmanager || ls "$SDK"/cmdline-tools/*/bin/sdkmanager | head -1)
  yes | "$SDKMANAGER" --licenses > /dev/null || true
  "$SDKMANAGER" --install "$IMAGE" emulator platform-tools > /dev/null
fi
case "$ABI" in arm64-v8a) ARCH=arm64 ;; *) ARCH=$ABI ;; esac
# Written by hand rather than with avdmanager, so the screen is exactly
# 1080×2400 at 420 dpi (411 × 914 dp, like a Pixel 7), whatever device profiles the SDK has.
mkdir -p "$ANDROID_AVD_HOME/$AVD.avd"
cat > "$ANDROID_AVD_HOME/$AVD.ini" << EOF
avd.ini.encoding=UTF-8
path=$ANDROID_AVD_HOME/$AVD.avd
target=android-$API
EOF
cat > "$ANDROID_AVD_HOME/$AVD.avd/config.ini" << EOF
avd.ini.encoding=UTF-8
AvdId=$AVD
avd.ini.displayname=Pape Play screenshots
abi.type=$ABI
hw.cpu.arch=$ARCH
image.sysdir.1=system-images/android-$API/google_apis/$ABI/
tag.id=google_apis
target=android-$API
hw.device.manufacturer=Google
hw.device.name=pixel
hw.lcd.width=$W
hw.lcd.height=$H
hw.lcd.density=420
hw.initialOrientation=portrait
hw.ramSize=${RAM:-2048}
hw.cpu.ncore=${CORES:-2}
hw.keyboard=no
hw.mainKeys=no
hw.camera.back=none
hw.camera.front=none
hw.audioInput=no
hw.gpu.enabled=yes
hw.gpu.mode=swiftshader_indirect
disk.dataPartition.size=6G
PlayStore.enabled=false
showDeviceFrame=no
skin.dynamic=yes
fastboot.forceColdBoot=yes
EOF

# --- Boot ---------------------------------------------------------------------
mkdir -p build
LOG=build/emulator.log
"$EMULATOR" -avd "$AVD" -port "$PORT" -no-window -no-audio -no-boot-anim \
  -no-snapshot -wipe-data -gpu swiftshader_indirect > "$LOG" 2>&1 &
EMU_PID=$!
cleanup() {
  status=$?
  # A failed run leaves what the emulator showed, next to its log.
  if [ "$status" != 0 ] && kill -0 "$EMU_PID" 2> /dev/null; then
    "$ADB" exec-out screencap -p > build/failure.png 2> /dev/null || true
    ui_dump > build/failure.xml 2> /dev/null || true
    "$ADB" shell dumpsys activity top > build/failure-views.txt 2> /dev/null || true
    echo "Failed: the screen is in build/failure.png, its views in build/failure.xml and failure-views.txt"
  fi
  if ! kill -0 "$EMU_PID" 2> /dev/null; then
    echo "The emulator stopped during the run (adb then fails with 255); end of $LOG:"
    tail -20 "$LOG"
  fi
  "$ADB" emu kill > /dev/null 2>&1 || true
  sleep 3
  kill "$EMU_PID" > /dev/null 2>&1 || true
}
trap cleanup EXIT

# No `adb wait-for-device`: it waits forever when the emulator fails to start.
for _ in $(seq 1 300); do
  [ "$("$ADB" shell getprop sys.boot_completed 2> /dev/null | tr -d '\r')" = 1 ] && break
  kill -0 "$EMU_PID" 2> /dev/null || { tail -40 "$LOG"; echo "The emulator stopped"; exit 1; }
  sleep 2
done
[ "$("$ADB" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { echo "Boot timed out"; exit 1; }
size=$("$ADB" shell wm size | tr -d '\r' | sed 's/.*: //')
[ "$size" = "${W}x${H}" ] || { echo "The emulator's screen is $size, not ${W}x${H}"; exit 1; }
echo "Booted: Android $("$ADB" shell getprop ro.build.version.release | tr -d '\r'), $ABI, $size"

"$ADB" shell settings put global window_animation_scale 0
"$ADB" shell settings put global transition_animation_scale 0
"$ADB" shell settings put global animator_duration_scale 1
"$ADB" shell settings put system screen_off_timeout 1800000
"$ADB" shell svc power stayon true
# A slow emulator can raise "System UI isn't responding" over the screen.
"$ADB" shell settings put global hide_error_dialogs 1
# Gesture navigation: a thin handle instead of the three buttons, as most
# phones ship now. The app draws edge to edge under it.
"$ADB" shell cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.gestural || true
# Dismiss anything the first boot put up, then wait for the launcher to settle.
"$ADB" shell input keyevent KEYCODE_WAKEUP
"$ADB" shell wm dismiss-keyguard || true
"$ADB" shell input keyevent KEYCODE_HOME
sleep 5

demo() {
  "$ADB" shell settings put global sysui_demo_allowed 1
  b() { "$ADB" shell am broadcast -a com.android.systemui.demo -e command "$@" > /dev/null; }
  b enter
  b clock -e hhmm 0941
  b battery -e level 100 -e plugged false -e powersave false
  b network -e wifi show -e level 4 -e fully true
  b network -e mobile hide
  b network -e airplane hide
  b notifications -e visible false
  b status -e volume hide -e bluetooth hide -e location hide -e alarm hide \
    -e zen hide -e mute hide -e speakerphone hide -e sync hide -e tty hide -e eri hide -e cast hide -e hotspot hide
}

# --- The app ------------------------------------------------------------------
"$ADB" install -r -g "$APK" > /dev/null
# Real permissions, so the reminders sheet and the widget's countdown show what
# a member who allowed them sees. Nothing is scheduled (screenshots/main.dart).
# Exact alarms only after the widgets are pinned (below).
"$ADB" shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2> /dev/null || true
"$ADB" shell appops set "$PKG" SCHEDULE_EXACT_ALARM deny || true

run_as() { "$ADB" shell "run-as $PKG sh -c '$1'" | tr -d '\r'; }

# The folder the Dart side reads (Directory.systemTemp, screenshots/main.dart):
# launch once with no request, which answers in the default folder.
"$ADB" shell am start -W -n "$PKG/.MainActivity" > /dev/null
DIR=
for _ in $(seq 1 90); do
  DIR=$(run_as 'for d in code_cache cache; do [ -f $d/shot_ready ] && echo $d && break; done; true')
  [ -n "$DIR" ] && break
  sleep 1
done
[ -n "$DIR" ] || { "$ADB" logcat -d -t 200 | tail -80; echo "The app never wrote shot_ready"; exit 1; }
echo "Handshake folder: $DIR"
"$ADB" shell am force-stop "$PKG"

# The screen's UI tree (uiautomator), for finding buttons and checking what's shown.
# Never fails (an empty answer instead), so `$(ui_dump | …)` can't stop the script.
ui_dump() {
  { "$ADB" shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1 && "$ADB" exec-out cat /sdcard/ui.xml; } || true
}

# Prints the centre of the launcher's "Add to home screen" button, if shown.
add_button() {
  python3 -c '
import re, sys, xml.etree.ElementTree as ET
try:
    root = ET.fromstring(sys.stdin.read())
except ET.ParseError:
    sys.exit()
for n in root.iter("node"):
    text = (n.get("text") or "").strip().lower()
    rid = n.get("resource-id") or ""
    if rid.endswith(":id/add_button") or text in ("add to home screen", "add automatically", "add"):
        x0, y0, x1, y1 = map(int, re.findall(r"\d+", n.get("bounds")))
        print((x0 + x1) // 2, (y0 + y1) // 2)
        break'
}

# Pins one of the real widgets on the launcher's home screen (debug-only
# WidgetPinActivity) and accepts the launcher's sheet. Taps again until the
# sheet is gone: a tap while it is still sliding in is lost.
pin_widget() {
  "$ADB" shell am start -W -n "$PKG/.widget.WidgetPinActivity" --es widget "$1" > /dev/null
  local tapped=0
  for _ in $(seq 1 30); do
    sleep 2
    xy=$(ui_dump | add_button)
    if [ -z "$xy" ]; then
      [ "$tapped" = 1 ] && { echo "Pinned the $1 widget"; return 0; }
      continue
    fi
    sleep 1
    # shellcheck disable=SC2086
    "$ADB" shell input tap $xy
    tapped=1
  done
  echo "Couldn't pin the $1 widget: no launcher sheet, or it never closed"
  return 1
}

# The Pixel launcher puts pinned widgets on its second home page (the first
# keeps the date row and the app suggestions): home, then one page across.
# How many of the launcher's views with this id from our widgets are visible
# (flag V), waiting up to 20 s for at least [2]. Read from the view tree in
# `dumpsys activity top`: uiautomator can't dump this page, because the ticking
# countdown never lets the screen go idle ("null root node").
widget_views() {
  local n=0
  for _ in $(seq 1 10); do
    n=$("$ADB" shell dumpsys activity top 2> /dev/null \
      | { grep -E "\{[0-9a-f]+ V[^ ]* .* app:id/$1\}" || true; } | wc -l | tr -d ' ')
    [ "$n" -ge "${2:-2}" ] && break
    sleep 2
  done
  echo "$n"
}

widget_page() {
  "$ADB" shell input keyevent KEYCODE_HOME
  sleep 3
  "$ADB" shell input swipe 900 960 150 960 300
  sleep 3
}

# Medium first, so it takes the upper free cells and the small one goes under it.
for shot in "${SHOTS[@]}"; do
  if [ "$shot" = widget ]; then
    "$ADB" shell input keyevent KEYCODE_HOME
    sleep 2
    pin_widget medium
    pin_widget small
    widget_page
    count=$(widget_views widget_root)
    [ "$count" -ge 2 ] || { echo "The home screen shows $count of the 2 widgets"; exit 1; }
    break
  fi
done
# Now exact alarms: the widgets redraw with their countdown (they listen for
# this permission's change). Before this, the countdown wasn't there: it ticks
# every second, and uiautomator then never finds the screen idle enough to
# read the launcher's sheet.
"$ADB" shell appops set "$PKG" SCHEDULE_EXACT_ALARM allow

for lang in "${LANGS[@]}"; do
  mkdir -p "$OUT/$lang"
  n=0
  for shot in "${SHOTS[@]}"; do
    n=$((n + 1))
    file=$(printf '%s/%s/%02d_%s.png' "$OUT" "$lang" "$n" "$shot")
    echo "== $lang $shot"
    if [ "$shot" = prayer_dark ]; then night=yes; else night=no; fi
    "$ADB" shell cmd uimode night "$night" > /dev/null
    run_as "rm -f $DIR/shot_ready; echo \"$shot $lang\" > $DIR/shot_request"
    "$ADB" shell am start -W -n "$PKG/.MainActivity" > /dev/null
    got=
    for _ in $(seq 1 90); do
      got=$(run_as "cat $DIR/shot_ready 2>/dev/null || true")
      [ -n "$got" ] && break
      sleep 1
    done
    [ -n "$got" ] || { echo "Timed out waiting for $lang $shot"; exit 1; }
    # A wrong screen must fail the build, never pass as a green run.
    case "$got" in failed:*) echo "$lang $shot: ${got#failed: }"; exit 1 ;; esac
    [ "$got" = "$shot $lang" ] || { echo "Asked for '$shot $lang', the app opened '$got'"; exit 1; }
    if [ "$shot" = widget ]; then
      # The app has written the widgets' data in this language; show them.
      widget_page
      # The widgets must show this run's data in this language, never "open the app".
      ready=$(widget_views widget_ready)
      [ "$ready" -ge 2 ] || { echo "$lang widget: $ready of the 2 widgets show prayer times"; exit 1; }
    fi
    demo
    sleep 2
    "$ADB" exec-out screencap -p > "$file"
    "$ADB" shell am force-stop "$PKG"
    size=$(png_size "$file")
    [ "$size" = "${W}x${H}" ] || { echo "$file is $size, not ${W}x${H}"; exit 1; }
    echo "   $file ($size)"
  done
done
