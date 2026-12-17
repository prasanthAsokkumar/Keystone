#!/bin/zsh
# Builds the iPhone app.
#   ./build.sh             for the simulator
#   ./build.sh --phone     builds and installs it on the iPhone connected to this Mac
set -euo pipefail
here=${0:A:h}
out=~/Library/Developer/Keystone/phone-build
if [[ "${1:-}" == --phone ]]; then
  # The team is read from your own certificate, so it never gets into the project.
  team=$(security find-certificate -c "Apple Development" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null | sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p' || true)
  [[ -n "$team" ]] || { echo "No Apple Development certificate. Add your Apple ID in Xcode ▸ Settings ▸ Accounts."; exit 1; }
  device=$(xcrun devicectl list devices --json-output - 2>/dev/null | python3 -c '
import json, sys
text = sys.stdin.read()
for d in json.loads(text[text.index("{"):])["result"]["devices"]:
    hardware = d.get("hardwareProperties", {})
    # Simulators are listed too, as paired iPhones.
    if hardware.get("deviceType") == "iPhone" and hardware.get("reality") != "simulated" and d.get("connectionProperties", {}).get("pairingState") == "paired":
        print(d["identifier"]); break')
  [[ -n "$device" ]] || { echo "No iPhone found. Connect it with a cable, trust this Mac, and turn on Developer Mode."; exit 1; }
  xcodebuild -project "$here/KeystonePhone.xcodeproj" -scheme KeystonePhone -configuration Release -destination generic/platform=iOS \
    -derivedDataPath $out -allowProvisioningUpdates DEVELOPMENT_TEAM=$team -quiet build
  xcrun devicectl device install app --device "$device" $out/Build/Products/Release-iphoneos/Keystone.app
else
  xcodebuild -project "$here/KeystonePhone.xcodeproj" -scheme KeystonePhone -configuration Debug -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath $out -quiet build
  echo "built $out/Build/Products/Debug-iphonesimulator/Keystone.app"
fi
