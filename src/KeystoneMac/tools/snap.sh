#!/bin/zsh
# Snapshots of every page in light and dark, with seed data, on a fresh test store.
# Usage: tools/snap.sh            all pages
#        APP_SNAPSHOT_PAGES=all,settings tools/snap.sh
#        tools/snap.sh -AppleShowScrollBars Always     see the scroll bars as people with a mouse see them
set -u
app=~/Applications/Keystone.app/Contents/MacOS/Keystone
store=/tmp/Keystone-test.store
shots=/tmp/Keystone-shots
# A crashed run leaves saved window state, and the next launch would wait on a "reopen windows?" alert.
rm -rf ~/Library/Saved\ Application\ State/ch.keystone.native.savedState
# Seed data only fills an empty store, so start from nothing.
rm -f $store $store-shm $store-wal
rm -rf ${store%.store}-documents   # the test documents folder next to the store
rm -rf $shots
APP_STORE=$store APP_SEED=1 APP_SNAPSHOT=$shots $app "$@" 2>&1 | tee /tmp/Keystone-snap.log
# Without Screen Recording permission the captures draw the views themselves: sidebars, toolbars and inspector
# forms come out blank or pink. Say so, so nobody reviews them as if they were real.
if grep -q "fallback" /tmp/Keystone-snap.log; then
  print -u2 "WARNING: snapshots used the fallback (no Screen Recording permission for the app that ran this script)."
  print -u2 "         Sidebars, toolbars, glass and inspector forms are not shown as people see them."
fi
