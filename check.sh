#!/bin/sh
# Builds a test copy of the app in a temporary folder and runs every check that needs no person:
# one PASS or FAIL line each. The installed app is not touched or restarted.
#   sh check.sh           app self-tests and the helper's tests without a model (one of them asks
#                         Wikipedia about a public topic, so it needs the network)
#   sh check.sh --iteration  fast offline grading, case selection cache replay and timing only
#   sh check.sh --cloud   also the helper's tests against cloud Claude (uses the default profile), and
#                         the judgement sets (bridge/test/test-sets.mjs)
# Run it in a normal terminal: inside a sandbox the clipboard, sound and temporary-file tests fail.
# Not covered (they need a file, a recording or a person): --selftest-layout,
# -whisper, -speech, -find, -view, -access, -windows, and "--selftest cloud|local".
src=$(cd "$(dirname "$0")" && pwd)
# Print the actual commands without building, opening the app or calling any service.
iteration() {
  run 15 voice-baseline sh "$src/tools/voice-compare/run.sh" selftest
  run 15 voice-contour node "$src/tools/voice-contour.mjs" --selftest
  run 30 helper-outcomes node test/test-outcomes.mjs
  run 15 helper-cache node test/test-cache.mjs
  run 15 helper-session-review node test/test-session-review.mjs
  run 15 helper-latency node "$src/tools/latency.mjs" --selftest
  run 15 helper-scene-benchmark node "$src/tools/scene-benchmark.mjs" --selftest
  run 15 helper-reflection node "$src/tools/reflection.mjs" --selftest
}
suites() {
  for t in slides captions proof timeledger trends resources signals archive responses keys storage preferences sharing plan diagnostics news-queue attention reflection drawings hand-tools rehearsal wardrobe selection moods boredom conversation tools reliability cards notices chase chase-window quick incremental vocabulary speech-quality audio-recovery hearing \
           controls character nonverbal performance film sketchbook opening playback voice textwork pasteboard uk quit fixes wake timers builder parallel-builder features lines; do
    run 120 "app-$t" "$app" "--selftest-$t"
  done
  # Muted local playback, timed separately from model loading and drawing.
  run 30 app-idle-cost "$app" --selftest-idle-cost
  run 180 app-speech-delay "$app" --selftest-speech-delay
  run 120 app-typing-window "$app" --selftest-typing-window "$out/typing.png"
  run 120 app-hide "$app" --selftest-hide "$out/hide.png"
  run 120 app-settings "$app" --selftest-settings "$out/settings"
  run 30 app-usage-report "$app" --selftest-usage-report "$out/usage-report.png"
  run 60 app-board "$app" --selftest-board "$out/board.png"
  run 60 app-board-memory "$app" --selftest-board-memory
  run 60 app-sticker-carry "$app" --selftest-sticker-carry
  run 60 app-whiteboard "$app" --selftest-whiteboard

  cd "$src/bridge" || exit 1
  iteration
  run 30 helper-shared node test/test-shared.mjs
  run 30 helper-memory node test/test-memory.mjs
  run 30 helper-storage node test/test-storage.mjs
  run 15 helper-activity node test/test-activity.mjs
  run 120 helper-bridge node test/test-bridge.mjs
  run 60 helper-trouble node test/test-trouble.mjs
  run 120 helper-builder node test/test-builder.mjs
  run 15 helper-action node test/test-action.mjs
  run 30 helper-interaction node test/test-interaction.mjs
  run 45 inbox-rollback sh "$src/tools/inbox/rollback.sh" --selftest
  run 60 helper-player node test/test-player.mjs
  run 90 helper-share node test/test-share.mjs
  run 60 helper-writer node test/test-writer.mjs
  run 60 helper-features node test/test-features.mjs
  run 30 helper-research node test/test-research.mjs
  run 30 helper-tool-repair node test/test-tool-repair.mjs
  run 120 helper-tools-offline node test/test-tools.mjs offline
  run 120 helper-system node test/test-system.mjs
  run 120 helper-reliability-offline node test/test-reliability.mjs offline
  cd "$src/tts" || exit 1
  run 60 voice-ukrainian-text node test/test-ukrainian-text.mjs
  # onnxruntime crashes on a normal exit, so the test ends itself abruptly: its result is the "failures" line.
  run 120 voice-holos sh -c 'result=$(node test/test-holos.mjs ); printf "%s\n" "$result"; printf "%s\n" "$result" | grep -qx "{\"failures\":0}"'
  cd "$src/bridge" || exit 1

  if [ "$1" = "--cloud" ]; then
    run 600 cloud-tools node test/test-tools.mjs cloud
    run 300 cloud-reliability node test/test-reliability.mjs cloud
    run 300 cloud-engine node test/test-engine.mjs cloud
    run 180 cloud-memory node test/test-memory-cloud.mjs
    run 300 cloud-hooks node test/test-hooks.mjs
    run 300 cloud-blocks node test/test-blocks.mjs cloud
    run 300 cloud-writer node test/test-writer.mjs cloud
    run 600 cloud-around node test/test-around.mjs      # eight looks of a made-up afternoon: each a well-formed stage line, about 40,000 tokens
    run 400 cloud-look node test/test-look.mjs          # a look at a made-up picture; a planted instruction isn't followed
    run 600 cloud-looks node test/test-looks.mjs        # the looks set: learning from what the user does after its scenes (never fails)
    run 900 cloud-sets node test/test-sets.mjs all      # scored judgements plus required answers and completion checks
  fi
}

if [ "$1" = "--list" ]; then
  run() { shift; printf "%s\n" "$*"; }
  app=Buddy
  suites --cloud
  exit
fi

out=$(mktemp -d "${TMPDIR:-/tmp}/ca-check.XXXXXX")
failed=0 passed=0

run() {    # run <seconds> <name> <command...>
  limit=$1 name=$2; shift 2
  start=$(date +%s)
  if perl -e 'alarm shift; exec @ARGV or exit 127' "$limit" "$@" >"$out/$name.log" 2>&1; then
    case "$name" in
      cloud-looks|cloud-sets) echo "SCORES  $name  see $out/$name.log" ;;
      *) passed=$((passed + 1)); echo "PASS  $name ($(($(date +%s) - start)) s)" ;;
    esac
  else
    status=$?
    failed=$((failed + 1))
    case "$status" in
      127) result=BLOCKED ;;
      142) result=TIMEOUT ;;
      *)
        if grep -q '"code":"EPERM"' "$out/$name.log"; then
          result=BLOCKED
        elif [ "$status" -gt 128 ]; then
          result=ABORTED
        else
          result=FAIL
        fi
        ;;
    esac
    echo "$result  $name ($(($(date +%s) - start)) s, exit $status)  see $out/$name.log"
  fi
}

if [ "$1" = "--iteration" ]; then
  cd "$src/bridge" || exit 1
  unset CA_JEV_KEY
  export CA_USER_FOLDER="$out/user" CA_CLAUDE_SETTINGS="$out/user/claude-settings.json"
  mkdir -p "$CA_USER_FOLDER" || exit 1
  iteration
  echo "$passed passed, $failed failed (iteration only). Logs: $out"
  exit "$failed"
fi

# The version: VERSION well formed, the helper's package.json the same, and a changelog section for it.
version=$(tr -d ' \n' < "$src/VERSION" 2>/dev/null)
if printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' \
   && grep -q "\"version\": \"$version\"" "$src/bridge/package.json" \
   && grep -q "\"version\": \"$version\"" "$src/tts/package.json" \
   && grep -q "^## $version " "$src/CHANGELOG.md" && grep -q '^## Unreleased' "$src/CHANGELOG.md"; then
  passed=$((passed + 1)); echo "PASS  version ($version)"
else
  failed=$((failed + 1)); echo "FAIL  version: VERSION, bridge/package.json, tts/package.json and CHANGELOG.md must agree"
fi

run 30 inventory node "$src/tools/check-tests.mjs"

# The tests never read the user's own settings: they get a folder of their own.
export CA_USER_FOLDER="$out/user"
# The user's real Claude Code settings are never read by a test: this file is not there, so there are no rules of theirs.
export CA_CLAUDE_SETTINGS="$out/user/claude-settings.json"
mkdir -p "$CA_USER_FOLDER" "$out/notes"
# The test copy's own settings (build.sh gives it a bundle id of its own) start empty each run.
defaults delete "local.buddy.test${CA_TEST_SUFFIX:+.$CA_TEST_SUFFIX}" 2>/dev/null || true
# A pretend local model, so the engine switch can be tested; nothing listens at that address.
printf '{ "vault": "%s", "blockedInVault": ["Personal/Money/Accounts"], "local": { "configDir": "%s", "model": "test-model", "url": "http://127.0.0.1:9" } }\n' "$out/notes" "$out/local-config" > "$CA_USER_FOLDER/config.json"

echo "Building..."
if ! sh "$src/build.sh" "$out" >"$out/build.log" 2>&1 || [ ! -x "$out/Buddy.app/Contents/MacOS/Buddy" ]; then
  echo "FAIL  build  see $out/build.log"; exit 1
fi
app="$out/Buddy.app/Contents/MacOS/Buddy"

suites "$@"
if [ "$1" = "--cloud" ]; then
  node "$src/bridge/test/cloud-usage.mjs" "$out"/cloud-*.log || echo "Cloud usage report unavailable"
fi

echo "$passed passed, $failed failed. Logs: $out"
[ "$failed" -eq 0 ]
