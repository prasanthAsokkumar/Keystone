#!/bin/zsh
# Runs the in-app self-test against a fresh store in /tmp. Exit code 0 when every check passed.
# APP_BIN=<path to Contents/MacOS/Keystone> checks another copy, such as the one in a DMG.
set -u
rm -rf ~/Library/Saved\ Application\ State/ch.keystone.native.savedState
store=/tmp/Keystone-self.store
rm -f $store $store-shm $store-wal
rm -rf ${store%.store}-documents   # the test documents folder next to the store
# The Earlier Keystone import reads a copy of the made-up Meier database, never the real one.
earlier=/tmp/Keystone-earlier.db
cp "${0:A:h}/../Tests/KeystoneKitTests/Fixtures/earlier-keystone.db" $earlier
# One earlier document gets a file in a made-up earlier documents folder, so copying files is checked too.
docs=/tmp/Keystone-earlier-docs
rm -rf $docs && mkdir -p "$docs/Lukas Meier/2026/Bill"
print "Selftest bill for the earlier app" > "$docs/Lukas Meier/2026/Bill/2026-11-01 Selftest bill.txt"
sqlite3 $earlier "UPDATE Documents SET RelativePath = 'Lukas Meier/2026/Bill/2026-11-01 Selftest bill.txt' WHERE Id = 1"
# In English whatever language the app is set to: some checks read its texts. The language comes first, or "(en)" opens as a file.
APP_STORE=$store APP_EARLIER_DB=$earlier APP_EARLIER_DOCS=$docs "${APP_BIN:-$HOME/Applications/Keystone.app/Contents/MacOS/Keystone}" -AppleLanguages "(en)" --selftest &
app=$!
# A run takes under a minute, more on a busy Mac. One that is still going after 5 has hung: record where, then stop it, so a loop of runs
# never waits forever. The last PASS line printed shows the check it was in.
{
  for _ in {1..${SELFTEST_LIMIT:-300}}; do kill -0 $app 2>/dev/null || exit 0; sleep 1; done
  if kill -0 $app 2>/dev/null; then
    print "SELFTEST STUCK after ${SELFTEST_LIMIT:-300} s; main thread in /tmp/Keystone-selftest-hang.txt"
    sample $app 3 -file /tmp/Keystone-selftest-hang.txt >/dev/null 2>&1
    kill $app
  fi
} &
wait $app
code=$?
(( code > 128 )) && exit 2
exit $code
