#!/bin/sh
# Builds and runs the speech comparison: sh tools/voice-compare/run.sh record|score [audio dir]
# "score" needs whisper.cpp (brew install whisper.cpp) and its model; without them only Apple's are compared.
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
audio="${2:-$root/voice-test}"
tmp="${TMPDIR:-/tmp}"
bin="$tmp/ca-voice-compare"
# The wake phrase is taken from the app, so both always agree.
{ echo "import Foundation"; sed -n '/^enum WakePhrase/,/^}/p' "$root/app/Voice/Voice.swift"; } > "$tmp/ca-wake-phrase.swift"
# A usage description inside the binary lets macOS ask for the microphone.
plist="$tmp/ca-voice-compare.plist"
printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.buddy.voice-compare</string><key>NSMicrophoneUsageDescription</key><string>Records your test phrases.</string><key>NSSpeechRecognitionUsageDescription</key><string>Transcribes them on this Mac.</string></dict></plist>' > "$plist"
swiftc -O -parse-as-library -module-cache-path "$tmp/ca-module-cache" "$tmp/ca-wake-phrase.swift" "$here/compare.swift" \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$plist" -o "$bin"
exec "$bin" "${1:-score}" "$here" "$audio"
