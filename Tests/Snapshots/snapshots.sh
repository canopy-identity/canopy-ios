#!/bin/sh
# Draws every state of the embedded forms on an iPhone SE (3rd generation) simulator and either
# checks the images against the approved ones or records new ones.
#
#   snapshots.sh check
#       Compares against the snapshots repository at the commit in Tests/Snapshots/pin, fetched
#       into .build/snapshots, or against the checkout CANOPY_SNAPSHOTS_REFERENCE names. Exits
#       non-zero when any state differs, with each one's images under .build/snapshots/failures.
#
#   snapshots.sh record <checkout of canopy-mobile-snapshots>
#       Replaces the checkout's ios folder with every state drawn now, and writes
#       ios/rendered-with.txt. Commits nothing.
#
# The brand variant is drawn with the look in the fixtures folder of the same checkout.
#
# The simulator is the one named "Canopy Snapshots" on the iOS runtime of the selected Xcode's
# simulator SDK, created when there is none. It is shut down afterwards if this script booted it.

set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
work="$root/.build/snapshots"
repository=https://github.com/canopy-identity/canopy-mobile-snapshots.git
device_name="Canopy Snapshots"
device_type=com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation
udid=
booted_here=

usage() {
  echo "usage: $0 check | record <checkout of canopy-mobile-snapshots>" >&2
  exit 64
}

shut_down() {
  if [ -n "$booted_here" ]; then
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
  fi
}

trap shut_down EXIT INT TERM

# The runtime the simulator SDK is built for, as "<identifier> <version> <build>".
runtime() {
  sdk=$(xcrun --sdk iphonesimulator --show-sdk-version)
  found=$(xcrun simctl list runtimes --json | jq -r --arg sdk "$sdk" '
    [.runtimes[] | select(.platform == "iOS" and .isAvailable
      and (.version == $sdk or (.version | startswith($sdk + "."))))][0]
    | select(. != null) | "\(.identifier) \(.version) \(.buildversion)"')

  if [ -z "$found" ]; then
    echo "No iOS $sdk simulator runtime is installed (Xcode > Settings > Components)." >&2
    exit 1
  fi

  echo "$found"
}

# Finds the "Canopy Snapshots" simulator on the runtime, or creates it, and boots it.
boot() {
  runtime_id=$1
  udid=$(xcrun simctl list devices --json | jq -r --arg runtime "$runtime_id" \
    --arg name "$device_name" \
    '[.devices[$runtime][]? | select(.name == $name and .isAvailable)][0].udid // empty')

  if [ -z "$udid" ]; then
    udid=$(xcrun simctl create "$device_name" "$device_type" "$runtime_id")
    echo "Created the $device_name simulator ($udid)."
  fi

  state=$(xcrun simctl list devices --json |
    jq -r --arg udid "$udid" '[.devices[][] | select(.udid == $udid)][0].state')

  if [ "$state" != "Booted" ]; then
    booted_here=1
    xcrun simctl bootstatus "$udid" -b >/dev/null
  fi
}

# The fixtures folder of a checkout of the snapshots repository: what the brand variant is drawn
# with on every platform.
fixtures() {
  if [ ! -f "$1/fixtures/brand-theme.json" ] || [ ! -f "$1/fixtures/brand-logo.png" ]; then
    echo "$1/fixtures has no brand-theme.json and brand-logo.png to draw the brand variant." >&2
    exit 1
  fi

  echo "$1/fixtures"
}

# Runs the snapshot tests in a mode, with the images directory, the fixtures one and, comparing,
# the failures one. The results go to a bundle the failures are read back from.
run_tests() {
  rm -rf "$work/results.xcresult"
  TEST_RUNNER_CANOPY_SNAPSHOTS_MODE=$1 \
    TEST_RUNNER_CANOPY_SNAPSHOTS=$2 \
    TEST_RUNNER_CANOPY_SNAPSHOTS_FIXTURES=$3 \
    TEST_RUNNER_CANOPY_SNAPSHOTS_FAILURES=${4:-} \
    xcodebuild test \
    -quiet \
    -scheme Canopy-Package \
    -destination "id=$udid" \
    -derivedDataPath "$work/derived-data" \
    -resultBundlePath "$work/results.xcresult" \
    -only-testing:CanopyTests/ScreenSnapshotTests \
    CODE_SIGNING_ALLOWED=NO \
    IPHONEOS_DEPLOYMENT_TARGET=16.0
}

# Every issue the tests recorded, one line each: xcodebuild -quiet prints none of them.
issues() {
  xcrun xcresulttool get test-results tests --path "$work/results.xcresult" 2>/dev/null |
    jq -r '.. | objects | select(.nodeType? == "Failure Message") | .name' |
    sed 's/^[^:]*:[0-9]*: Issue recorded: /  /'
}

# What the images were drawn with, one "name: value" line each.
rendered_with() {
  set -- $1
  xcode=$(xcodebuild -version | tr '\n' ' ' | sed 's/ Build version / (/; s/ *$/)/')
  echo "xcode: $xcode"
  echo "runtime: iOS $2 ($3)"
  echo "device: iPhone SE (3rd generation)"
}

check() {
  if [ -n "${CANOPY_SNAPSHOTS_REFERENCE:-}" ]; then
    reference=$(cd "$CANOPY_SNAPSHOTS_REFERENCE" && pwd)
  else
    pin=$(tr -d '[:space:]' <"$root/Tests/Snapshots/pin")
    reference="$work/reference"
    mkdir -p "$reference"
    git -C "$reference" init -q
    git -C "$reference" fetch -q --depth 1 "$repository" "$pin"
    git -C "$reference" checkout -q --force FETCH_HEAD
    git -C "$reference" clean -q -f -d -x
  fi

  if [ ! -d "$reference/ios" ]; then
    echo "$reference has no ios folder of approved images." >&2
    exit 1
  fi

  brand=$(fixtures "$reference")
  found=$(runtime)
  set -- $found
  approved=$(sed -n 's/^runtime: //p' "$reference/ios/rendered-with.txt" 2>/dev/null || true)
  local_runtime="iOS $2 ($3)"

  if [ "$approved" != "$local_runtime" ]; then
    echo "Note: the approved images were drawn on ${approved:-an unrecorded runtime}, this run" \
      "draws on $local_runtime. Differences may come from the runtime, not the change."
  fi

  failures="$work/failures"
  rm -rf "$failures"
  mkdir -p "$failures"
  boot "$1"

  if run_tests compare "$reference/ios" "$brand" "$failures"; then
    echo "Every state matches its approved image."
  else
    echo "States differ from their approved images, or the tests failed:" >&2
    issues >&2
    echo "Each differing state's actual, expected and diff images are in $failures" >&2
    exit 1
  fi
}

record() {
  [ -d "$1" ] || usage
  checkout=$(cd "$1" && pwd)
  target="$checkout/ios"
  brand=$(fixtures "$checkout")
  found=$(runtime)
  rm -rf "$target"
  mkdir -p "$target"
  boot "${found%% *}"
  run_tests record "$target" "$brand"
  rendered_with "$found" >"$target/rendered-with.txt"
  echo "Recorded every state into $target."
}

[ $# -ge 1 ] || usage

case $1 in
check)
  [ $# -eq 1 ] || usage
  check
  ;;
record)
  [ $# -eq 2 ] || usage
  record "$2"
  ;;
*)
  usage
  ;;
esac
