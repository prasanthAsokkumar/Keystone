#!/bin/zsh
# Runs the in-app self-test against a fresh store in /tmp. Exit code 0 when every check passed.
set -u
rm -rf ~/Library/Saved\ Application\ State/ch.keystone.native.savedState
store=/tmp/Keystone-self.store
rm -f $store $store-shm $store-wal
rm -rf ${store%.store}-documents   # the test documents folder next to the store
# The Earlier Keystone import reads a copy of the made-up Meier database, never the real one.
earlier=/tmp/Keystone-earlier.db
cp "${0:A:h}/../Tests/KeystoneKitTests/Fixtures/earlier-keystone.db" $earlier
APP_STORE=$store APP_EARLIER_DB=$earlier ~/Applications/Keystone.app/Contents/MacOS/Keystone --selftest
