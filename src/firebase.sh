#!/bin/zsh
# Sends the phone apps to testers with Firebase App Distribution.
#   src/firebase.sh "What's new"          both apps
#   src/firebase.sh --ios "What's new"    only one (--ios or --android)
#   src/firebase.sh --build               builds both into artifacts/, sends nothing
# Needs the firebase command, signed in, a paid Apple Developer membership, and the app ids and testers in
# ~/Library/Developer/Keystone/firebase.env (IOS_APP, ANDROID_APP, TESTERS): never in this repo. Only the apps go to
# Firebase; they contain none of its code.
set -euo pipefail
here=${0:A:h}
cd $here/..
apps=(ios android) send=1
case "${1:-}" in
  --ios) apps=(ios); shift ;;
  --android) apps=(android); shift ;;
  --build) send=; shift ;;
esac
if [[ -n $send ]]; then
  notes=${1:?"Say what is new, like: src/firebase.sh \"Faster scans\""}
  source ~/Library/Developer/Keystone/firebase.env
fi
# Phones only take a build with a higher number as an update.
export BUILD=$(git rev-list --count HEAD)
mkdir -p artifacts
for app in $apps; do
  if [[ $app == ios ]]; then
    team=$(security find-certificate -c "Apple Development" -p 2>/dev/null | openssl x509 -noout -subject | sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p')
    [[ -n "$team" ]] || { echo "No Apple Development certificate. Add your Apple ID in Xcode ▸ Settings ▸ Accounts."; exit 1; }
    work=$(mktemp -d)
    plutil -create xml1 $work/export.plist
    plutil -insert method -string release-testing $work/export.plist
    plutil -insert teamID -string $team $work/export.plist
    xcodebuild -project src/KeystonePhone/KeystonePhone.xcodeproj -scheme KeystonePhone -configuration Release -destination generic/platform=iOS \
      -derivedDataPath ~/Library/Developer/Keystone/phone-build -archivePath $work/Keystone.xcarchive -allowProvisioningUpdates \
      DEVELOPMENT_TEAM=$team CURRENT_PROJECT_VERSION=$BUILD -quiet archive
    xcodebuild -exportArchive -archivePath $work/Keystone.xcarchive -exportPath $work/out -exportOptionsPlist $work/export.plist \
      -allowProvisioningUpdates -quiet
    file=artifacts/Keystone-iPhone.ipa
    cp $work/out/Keystone.ipa $file
    rm -rf $work
    id=${IOS_APP:-}
  else
    src/KeystoneAndroid/build.sh --apk
    file=$(ls -t artifacts/Keystone-Android-*.apk | head -1)
    id=${ANDROID_APP:-}
  fi
  echo "built $file ($BUILD)"
  [[ -z $send ]] || firebase appdistribution:distribute $file --app $id --release-notes "$notes" --testers "$TESTERS" --non-interactive
done
