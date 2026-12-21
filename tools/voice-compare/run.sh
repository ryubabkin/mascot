#!/bin/sh
# Builds and runs the speech comparison: sh tools/voice-compare/run.sh record|score [audio dir]
# "score" needs whisper.cpp (brew install whisper.cpp) and its model; without them only Apple's are compared.
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
audio="${2:-$root/voice-test}"
tmp="${TMPDIR:-/tmp}"
case "$1" in
  fixtures|report|selftest|playback) exec python3 "$here/lab.py" "$@" ;;
esac
tmp=$(mktemp -d "$tmp/buddy-compare.XXXXXX")
trap 'rm -f "$tmp/ca-wake-phrase.swift" "$tmp/ca-voice-compare.plist" "$bin"; rmdir "$tmp" 2>/dev/null || true' EXIT
bin="$tmp/ca-voice-compare"
# The wake phrase is taken from the app, so both always agree.
{ echo 'import Foundation
enum Persona {
 static let name = "Claude", nameUk = "Клод"'
 sed -n '/static func vocatives/,/^    }/p; /static var spellings/,/^    }/p' "$root/app/Core/Persona.swift"
 echo '}'; sed -n '/^enum WakePhrase/,/^}/p' "$root/app/Voice/Voice.swift"; sed '/^@MainActor final class WordBook/,$d' "$root/app/Voice/Vocabulary.swift"; } > "$tmp/ca-wake-phrase.swift"
# A usage description inside the binary lets macOS ask for the microphone.
plist="$tmp/ca-voice-compare.plist"
printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.buddy.voice-compare</string><key>NSMicrophoneUsageDescription</key><string>Records your test phrases.</string><key>NSSpeechRecognitionUsageDescription</key><string>Transcribes them on this Mac.</string></dict></plist>' > "$plist"
swiftc -O -parse-as-library -module-cache-path "${TMPDIR:-/tmp}/ca-module-cache" "$tmp/ca-wake-phrase.swift" "$here/compare.swift" \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$plist" -o "$bin"
"$bin" "${1:-score}" "$here" "$audio"
