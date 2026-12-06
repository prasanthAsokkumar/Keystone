#!/bin/zsh
# Brings Resources/Localizable.xcstrings up to date with the code: new texts are added, translations kept,
# texts no longer used are marked stale (S-055). Run after changing UI texts, then add their German.
set -euo pipefail
here=${0:A:h:h}
out=$(mktemp -d)
swift build -c debug --package-path "$here" --scratch-path "$HOME/Library/Developer/Keystone/strings-build" \
  -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$out" >/dev/null
xcrun xcstringstool sync "$here/Resources/Localizable.xcstrings" --stringsdata "$out"/*.stringsdata
rm -rf "$out"
python3 - "$here/Resources/Localizable.xcstrings" <<'PY'
import json, re, sys
strings = json.load(open(sys.argv[1]))["strings"]
missing = [k for k, v in strings.items() if re.search("[A-Za-z]", k) and v.get("extractionState") != "stale"
           and "de" not in v.get("localizations", {}) and not v.get("shouldTranslate", True) is False]
print(f"{len(strings)} texts, {len(missing)} without German")
for k in missing[:20]: print("  ", k)
PY
