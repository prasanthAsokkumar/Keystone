#!/bin/zsh
# Brings Localizable.xcstrings up to date with the code and lists texts without German. Run after changing texts.
# Texts the Mac app has too, like the kinds' names, take its German.
set -euo pipefail
here=${0:A:h}
"$here/build.sh" >/dev/null
data=(~/Library/Developer/Keystone/phone-build/Build/Intermediates.noindex/KeystonePhone.build/**/*.stringsdata)
xcrun xcstringstool sync "$here/KeystonePhone/Localizable.xcstrings" --stringsdata $data
python3 - "$here/KeystonePhone/Localizable.xcstrings" "$here/../KeystoneMac/Resources/Localizable.xcstrings" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1])); strings = d["strings"]; mac = json.load(open(sys.argv[2]))["strings"]
for k in [k for k, v in strings.items() if v.get("extractionState") == "stale"]: del strings[k]
for k, v in strings.items():
    if "de" not in v.get("localizations", {}) and "de" in mac.get(k, {}).get("localizations", {}):
        v.setdefault("localizations", {})["de"] = mac[k]["localizations"]["de"]
open(sys.argv[1], "w").write(json.dumps(d, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
missing = [k for k, v in strings.items() if re.search("[A-Za-z]", re.sub("%[a-z@]+", "", k)) and "de" not in v.get("localizations", {})]
print(f"{len(strings)} texts, {len(missing)} without German")
for k in missing: print("  ", k)
PY
