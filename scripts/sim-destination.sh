#!/usr/bin/env bash
# Prints an xcodebuild -destination for the first available iPhone simulator on the newest iOS runtime.
set -euo pipefail

JSON="$(xcrun simctl list devices available --json)"
UDID="$(jq -r '
  .devices
  | to_entries
  | map(select(.key | test("SimRuntime\\.iOS-")))
  | map(.version = (.key | capture("iOS-(?<v>[0-9-]+)").v | split("-") | map(tonumber)))
  | sort_by(.version) | reverse
  | map(.value[] | select(.isAvailable and (.name | startswith("iPhone"))))
  | first | .udid // empty
' <<<"$JSON")"

if [[ -z "$UDID" ]]; then
  echo "No available iPhone simulator found" >&2
  exit 1
fi
echo "platform=iOS Simulator,id=$UDID"
