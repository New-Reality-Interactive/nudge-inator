# Sourced by the release screenshot scripts (site-shots.sh, app-store-shots.sh), which take their shots
# on the same simulator and status bar: finds the simulator named in $simulator, boots it if it isn't
# running (shutting it down again on exit), and overrides its status bar to 8:20 AM with full bars,
# the time the screenshots harness's seed is built around (release.md, Website screenshots), clearing
# it on exit. Sets $udid.
udid="$(xcrun simctl list devices available | awk -v name="$simulator" '{ l=$0; sub(/^ +/,"",l) } index(l, name " (")==1 { match(l,/[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}/); print substr(l,RSTART,RLENGTH); exit }')"
[ -n "$udid" ] || { echo "FAIL: no simulator named $simulator"; exit 1; }

booted_here=0
xcrun simctl list devices | grep "$udid" | grep -q Booted || { xcrun simctl boot "$udid" && booted_here=1; }
xcrun simctl bootstatus "$udid" -b > /dev/null
cleanup() {
  xcrun simctl status_bar "$udid" clear 2> /dev/null
  [ "$booted_here" = 1 ] && xcrun simctl shutdown "$udid" 2> /dev/null
}
trap cleanup EXIT
xcrun simctl status_bar "$udid" override --time "8:20" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --operatorName "" --batteryState discharging --batteryLevel 100
