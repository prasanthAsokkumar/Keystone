#!/bin/zsh
# Builds Keystone and installs it to ~/Applications/Keystone.app.
# Build products live in ~/Library/Developer/Keystone, outside the repo
# (and outside Dropbox or iCloud, which would try to sync them).
#
# Usage: ./build.sh            release build, install
#        ./build.sh --debug    debug build, install
#        ./build.sh --open     install, then quit the running copy and open the new one
#        ./build.sh --dmg      make artifacts/Keystone-<version>.dmg for other people (Apple silicon and Intel);
#                              your installed copy stays as it is. The version is in Info.plist.in.
set -euo pipefail
here=${0:A:h}
name="Keystone"
scratch="$HOME/Library/Developer/$name/build"
config=release
[[ " $* " == *" --debug "* ]] && config=debug
dmg=false
archs=("$(uname -m)")
build_args=()
app="$HOME/Applications/$name.app"
widget_dir="$HOME/Library/Developer/$name/widget"
if [[ " $* " == *" --dmg "* ]]; then
  dmg=true
  config=release
  archs=(arm64 x86_64)
  build_args=(--arch arm64 --arch x86_64)
  scratch="$HOME/Library/Developer/$name/dist-build"
  app="$HOME/Library/Developer/$name/dist/$name.app"
  widget_dir="$HOME/Library/Developer/$name/dist-widget"
  # An Apple Development certificate only counts on your own Macs, and it carries your name.
  SIGN_IDENTITY=-
fi

# Sign with your Apple Development certificate when you have one (Xcode >
# Settings > Accounts). Otherwise sign ad hoc, which is fine for your own Mac.
identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
fi
[[ -n "$identity" ]] || identity=-

build_log=$(mktemp)
build_ok=1
swift build -c "$config" "${build_args[@]}" --package-path "$here" --scratch-path "$scratch" > "$build_log" 2>&1 || build_ok=0
grep -E "error|warning|Build complete" "$build_log" | grep -v "^\[" || true
rm -f "$build_log"
[[ "$build_ok" == 1 ]] || { echo "build failed"; exit 1; }
bin="$(swift build -c "$config" "${build_args[@]}" --package-path "$here" --scratch-path "$scratch" --show-bin-path 2>/dev/null)/$name"
[[ -x "$bin" ]] || { echo "build failed"; exit 1; }
# swift build can report success while an edited file failed to compile. Catch that.
stale=$(find "$here/Sources" -name '*.swift' -newer "$bin" | head -1)
if [[ -n "$stale" ]]; then
  echo "build failed: binary is older than $stale"
  swift build -c $config "${build_args[@]}" --package-path "$here" --scratch-path "$scratch" 2>&1 | grep -E "error" | head -20
  exit 1
fi

mkdir -p "${app:h}"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
sed -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" "$here/Info.plist.in" > "$app/Contents/Info.plist"
# The icon: Icon/AppIcon.icon -> Resources/Assets.car + AppIcon.icns, rebuilt when it changed.
if [[ -d "$here/Icon/AppIcon.icon" ]]; then
  car="$here/Resources/Assets.car"
  if [[ ! -f "$car" || -n "$(find "$here/Icon/AppIcon.icon" -newer "$car" | head -1)" ]]; then
    "$here/tools/make_icon.sh"
  fi
  cp -X "$car" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
fi
# Translations: the String Catalog compiled into en.lproj and de.lproj (S-055).
if [[ -f "$here/Resources/Localizable.xcstrings" ]]; then
  xcrun xcstringstool compile "$here/Resources/Localizable.xcstrings" --output-directory "$app/Contents/Resources" >/dev/null
fi
# The desktop widget (S-064): a WidgetKit extension built with swiftc, as a Swift package can't make an .appex. It is
# rebuilt only when one of its three source files changed.
widget_bin="$widget_dir/KeystoneWidget"
widget_sources=("$here/Widget/WidgetMain.swift" "$here/Sources/Keystone/Widget/WidgetViews.swift" "$here/Sources/KeystoneKit/WidgetData.swift")
if [[ ! -x "$widget_bin" || -n "$(find "${widget_sources[@]}" -newer "$widget_bin" | head -1)" ]]; then
  mkdir -p "${widget_bin:h}"
  slices=()
  for arch in "${archs[@]}"; do
    rm -f "$widget_bin-$arch"
    xcrun swiftc -target "$arch-apple-macos26.0" -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
      -parse-as-library -application-extension -O -module-name KeystoneWidget -framework WidgetKit -framework SwiftUI \
      -Xlinker -e -Xlinker _NSExtensionMain "${widget_sources[@]}" -o "$widget_bin-$arch" 2>&1 | grep -E "error|warning" || true
    slices+=("$widget_bin-$arch")
  done
  lipo -create "${slices[@]}" -output "$widget_bin" || true
  [[ -x "$widget_bin" ]] || { echo "widget build failed"; exit 1; }
fi
appex="$app/Contents/PlugIns/KeystoneWidget.appex"
mkdir -p "$appex/Contents/MacOS"
cp "$widget_bin" "$appex/Contents/MacOS/KeystoneWidget"
cat > "$appex/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Keystone</string>
    <key>CFBundleDisplayName</key><string>Keystone</string>
    <key>CFBundleIdentifier</key><string>ch.keystone.native.widget</string>
    <key>CFBundleExecutable</key><string>KeystoneWidget</string>
    <key>CFBundlePackageType</key><string>XPC!</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
PLIST
if $dmg; then
  # Debug symbols hold the paths of this Mac, your user name included.
  strip -Sx "$app/Contents/MacOS/$name" "$appex/Contents/MacOS/KeystoneWidget" 2>/dev/null
fi
xattr -cr "$app"
codesign --force --sign "$identity" --entitlements "$here/Widget/KeystoneWidget.entitlements" "$appex" 2>&1 | grep -v "replacing existing signature" || true
codesign --force --sign "$identity" "$app" 2>&1 | grep -v "replacing existing signature" || true
if $dmg; then
  codesign --verify --deep --strict "$app"
  version=$(defaults read "$app/Contents/Info" CFBundleShortVersionString)
  out="$here/../../artifacts"
  stage=$(mktemp -d)
  mkdir -p "$out"
  ditto "$app" "$stage/$name.app"
  ln -s /Applications "$stage/Applications"
  cp "$here/tools/dmg-readme.txt" "$stage/Read Me First – Zuerst lesen.txt"
  rm -f "$out/$name-$version.dmg"
  hdiutil create -volname "$name $version" -srcfolder "$stage" -format UDZO "$out/$name-$version.dmg" >/dev/null
  rm -rf "$stage"
  echo "made ${out:A}/$name-$version.dmg"
  exit 0
fi
# Tell macOS about the widget now, rather than at its next scan.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" >/dev/null 2>&1 || true
echo "installed $app (signed: ${identity})"

if [[ " $* " == *" --open "* ]]; then
  osascript -e "quit app \"$name\"" 2>/dev/null || true
  sleep 0.5
  open "$app"
fi
