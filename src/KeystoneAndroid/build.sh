#!/bin/zsh
# Builds the Android app.
#   ./build.sh             tests, lint, and a debug build for the emulator
#   ./build.sh --phone     builds and installs it on the Android phone connected to this Mac
#   ./build.sh --apk       puts Keystone-Android-<version>.apk into artifacts/
# Needs a JDK 17 or later and the Android SDK (platform 37): from the folder below if it is there, else from JAVA_HOME and ANDROID_HOME.
set -euo pipefail
here=${0:A:h}
tools=~/Library/Developer/Keystone/android
if [[ -d $tools ]]; then
  export JAVA_HOME=$tools/jdk/Contents/Home ANDROID_HOME=$tools/sdk GRADLE_USER_HOME=$tools/gradle-home
  unset ANDROID_SDK_ROOT
fi
cd $here
case "${1:-}" in
  --phone)
    device=$($ANDROID_HOME/platform-tools/adb devices | awk '$2 == "device" && $1 !~ /^emulator/ { print $1; exit }')
    [[ -n "$device" ]] || { echo "No Android phone found. Connect it with a cable, turn on USB debugging, and allow this Mac on the phone."; exit 1; }
    ./gradlew -q assembleRelease ${BUILD:+-Pbuild=$BUILD}
    $ANDROID_HOME/platform-tools/adb -s "$device" install -r app/build/outputs/apk/release/app-release.apk ;;
  --apk)
    ./gradlew -q assembleRelease ${BUILD:+-Pbuild=$BUILD}
    version=$(sed -nE 's/.*versionName = "(.*)"/\1/p' app/build.gradle.kts)
    mkdir -p ../../artifacts && cp app/build/outputs/apk/release/app-release.apk ../../artifacts/Keystone-Android-$version.apk
    echo "wrote artifacts/Keystone-Android-$version.apk" ;;
  *)
    ./gradlew -q testDebugUnitTest lintDebug assembleDebug
    echo "built $here/app/build/outputs/apk/debug/app-debug.apk" ;;
esac
