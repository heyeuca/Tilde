#!/bin/bash
# Spike #61: builds the sandboxed (ad-hoc signed) app, opens one document
# straight into Reader, translates it, and prints the timing log.
#
#   spike-61/run.sh <file.md> <target-language> [seconds-to-wait] [extra app args…]
#
# Extra args: -SpikeScrollFraction 0.5 (scroll before translating),
#             -SpikePlainText YES (the plain-string path used before macOS 26.4)
# Leaves the window open; it never touches other running copies of Tilde.
set -euo pipefail
cd "$(dirname "$0")/.."
FILE="$1"; TARGET="$2"; WAIT="${3:-40}"; shift; shift; shift || true
DD="${SPIKE_DERIVED_DATA:-${TMPDIR:-/tmp}/TildeSpike61}"
if [[ -z "${SPIKE_SKIP_BUILD:-}" ]]; then
  xcodebuild -project Tilde.xcodeproj -scheme Tilde -configuration "${SPIKE_CONFIGURATION:-Debug}" \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$DD" \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
    build 2>&1 | grep -E "error:|warning: .*Reader(Translator|Language)|BUILD" | sort -u | cut -c1-300 | tee /dev/stderr | grep -q "BUILD SUCCEEDED" || exit 1
fi
APP="$DD/Build/Products/${SPIKE_CONFIGURATION:-Debug}/Tilde.app"
START="$(date '+%Y-%m-%d %H:%M:%S')"
open -n -a "$APP" "$FILE" --args -SpikeReader YES -SpikeTranslateTo "$TARGET" -ApplePersistenceIgnoreState YES "$@"
sleep "$WAIT"
/usr/bin/log show --start "$START" --predicate 'subsystem == "co.euca.Tilde" AND category == "translate"' --style compact \
  | sed -E 's/^[0-9-]+ ([0-9:.]+) .*\[co.euca.Tilde:translate\] /\1 /' | tail -n +2
