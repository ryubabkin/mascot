#!/bin/sh
# Sets the assistant up on a Mac: checks what it needs, installs the helpers' packages, fetches the
# language models, and builds the app. Safe to run again: what is already there is left alone.
#
#   sh setup.sh               the app with the English voice
#   sh setup.sh --ukrainian   also the Ukrainian voice (about 380 MB; BigScience Open RAIL-M licence)
#   sh setup.sh --holos       also the HolosTTS Ukrainian voices (about 310 MB, MIT; their stress data is
#                             built once with Python 3.10 or newer and a temporary install of about 1.3 GB, deleted after)
#   sh setup.sh --whisper     also Whisper, which understands English and Ukrainian whichever is chosen
#                             (Homebrew's whisper.cpp and a 570 MB model)
#   sh setup.sh --all         all three
#   sh setup.sh --local       also a local model through Ollama (installed and running): its first model
#                             goes into your settings as the local engine
#   sh setup.sh --check       only says what is there and what is missing; changes nothing
#   add --yes to skip the questions before each download
#
# Nothing here needs sudo. Your own choices (notes folder, folders read without asking) are made in the
# app: Settings → General and Privacy. They are kept in ~/Library/Application Support/Buddy/Configuration/config.json.
src=$(cd "$(dirname "$0")" && pwd)
uk=0 holos=0 whisper=0 check=0 yes=0 local=0
for a in "$@"; do case "$a" in
  --ukrainian) uk=1 ;; --holos) holos=1 ;; --whisper) whisper=1 ;; --all) uk=1; holos=1; whisper=1 ;; --check) check=1 ;; --yes) yes=1 ;; --local) local=1 ;;
  *) echo "Unknown option: $a"; exit 2 ;;
esac; done

data="$HOME/Library/Application Support/Buddy"
# Keep personal data outside the checkout and the versioned helper runtime.
if [ "$check" = 0 ]; then
  (umask 077; mkdir -p "$data") || exit 1
fi
profile="$data"; models="$data"
if [ -f "$data/.storage-v1" ]; then profile="$data/Configuration"; models="$data/Models"; fi
voices="$models/voices"
kokoro="$voices/onnx-community/Kokoro-82M-v1.0-ONNX/onnx/model_quantized.onnx"
supertonic="$voices/supertonic-3"
holosDir="$voices/holos"
whisperModel="$models/whisper/ggml-large-v3-turbo-q5_0.bin"
hf="https://huggingface.co"
missing=0

# The places the app itself looks (Setup.program, bridge/config.mjs findProgram); a program found only on this
# shell's PATH (nvm, fnm, volta, asdf) is written into your settings, so the app finds the same one.
usual() {   # the first of the app's usual places that has it
  for d in /opt/homebrew/bin /usr/local/bin "$HOME/.local/bin" "$HOME/.claude/local"; do [ -x "$d/$1" ] && { echo "$d/$1"; return 0; }; done; return 1
}
where() { usual "$1" || command -v "$1" 2>/dev/null; }
have() { [ -n "$(where "$1")" ]; }
major() { "$1" -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0; }
# Node: the app's usual one when it is new enough, else the one on this shell's PATH when that one is.
pickNode() {
  for n in "$(usual node)" "$(command -v node 2>/dev/null)"; do [ -n "$n" ] && [ "$(major "$n")" -ge 20 ] && { echo "$n"; return 0; }; done
  where node
}
# setting <key> <value> [<field>]: one plain value in your settings file (<field> puts it inside the object <key>;
# a value already there is kept), the rest kept. A file that isn't a JSON object stops the setup.
setting() {
  "$node" -e 'const fs = require("fs"), [f, k, v, field] = process.argv.slice(1); let c = {};
    try { c = JSON.parse(fs.readFileSync(f, "utf8")); } catch (e) { if (e.code !== "ENOENT") { console.log(`  cannot read ${f}: fix it, or set "${k}" there by hand`); process.exit(1); } }
    if (!c || typeof c !== "object" || Array.isArray(c)) { console.log(`  ${f} is not a settings object: fix it, or set "${k}" there by hand`); process.exit(1); }
    if (field) { const o = c[k] && typeof c[k] === "object" && !Array.isArray(c[k]) ? c[k] : {}; if (o[field] === undefined) o[field] = v; c[k] = o; } else c[k] = v;
    fs.mkdirSync(require("path").dirname(f), { recursive: true });
    fs.writeFileSync(f + ".tmp", JSON.stringify(c, null, 2) + "\n", { mode: 0o600 }); fs.renameSync(f + ".tmp", f);' "$profile/config.json" "$@"
}
ok()   { echo "  ok       $1"; }
need() { echo "  MISSING  $1"; missing=$((missing + 1)); }
opt()  { echo "  optional $1"; }
ask()  { [ "$yes" = 1 ] && return 0; printf '%s [y/N] ' "$1"; read -r reply; [ "$reply" = y ] || [ "$reply" = Y ]; }
askYes() { [ "$yes" = 1 ] && return 0; printf '%s [Y/n] ' "$1"; read -r reply || return 1; case "$reply" in [nN]*) return 1;; esac; }   # Enter means yes
fetch() {   # fetch <url> <file>: resumes a broken download; nothing is left behind if it fails
  mkdir -p "$(dirname "$2")"
  curl -fL --retry 3 -C - -o "$2.part" "$1" && mv "$2.part" "$2"
}

echo "Checking this Mac:"
major=$(sw_vers -productVersion | cut -d. -f1)
if [ "$major" -ge 26 ]; then ok "macOS $(sw_vers -productVersion)"; else need "macOS 26 or newer (this is $(sw_vers -productVersion))"; fi
# xcode-select -p first: on a Mac without the tools, xcrun itself would open Apple's installer.
if xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1; then ok "Apple's Command Line Tools (swiftc)"; else need "Apple's Command Line Tools: run  xcode-select --install"; fi
node=$(pickNode); claude=$(where claude)
if [ -z "$node" ]; then need "Node 20 or newer: https://nodejs.org or  brew install node"
elif [ "$(major "$node")" -lt 20 ]; then need "Node 20 or newer (this is $("$node" -v))"
elif ! [ -x "$(dirname "$node")/npm" ]; then need "npm, which comes with Node (none beside $node)"
else ok "Node $("$node" -v)"; PATH="$(dirname "$node"):$PATH"; export PATH; fi     # npm and the build use this Node too
if [ -z "$claude" ]; then need "Claude Code: https://claude.com/claude-code , then run  claude  once to sign in"
elif "$claude" auth status 2>/dev/null | grep -q '"loggedIn": *true'; then ok "Claude Code, signed in"
else need "Claude Code isn't signed in: run  claude  once and sign in"; fi
if [ -d "$src/bridge/node_modules" ] && [ -d "$src/tts/node_modules" ]; then ok "helper packages"; else echo "  to do    helper packages (npm ci)"; fi
if [ -f "$kokoro" ]; then ok "English voice (Kokoro)"; else echo "  to do    English voice (Kokoro, about 90 MB)"; fi
if [ -f "$supertonic/onnx/vocoder.onnx" ] && [ -f "$supertonic/voice_styles/F2.json" ]; then ok "Ukrainian voice (Supertonic)"; else opt "Ukrainian voice: sh setup.sh --ukrainian  (select an installed voice or Ukrainian replies stay silent)"; fi
if [ -f "$holosDir/decoder.onnx" ] && [ -f "$voices/stress/stress-common.json" ]; then ok "Ukrainian voices (HolosTTS)"; else opt "Ukrainian voices (HolosTTS): sh setup.sh --holos"; fi
if have whisper-server && [ -f "$whisperModel" ]; then ok "Whisper"; else opt "Whisper: sh setup.sh --whisper  (without it Apple's dictation is used, one language at a time)"; fi
if security find-identity -p codesigning 2>/dev/null | grep -qF '"Buddy Signing"'; then ok "signing certificate (permissions survive rebuilds)"
else opt "signing certificate: without it macOS asks for the permissions again after each build (docs/install.md)"; fi
if [ -f "$profile/config.json" ]; then ok "your settings ($profile/config.json)"; else opt "your settings: chosen in the app on first launch (Settings → General)"; fi
echo "  note     Ukrainian dictation: macOS offers its download the first time Ukrainian is chosen"

if [ "$local" = 1 ]; then
  if ! have ollama; then need "Ollama, for --local: https://ollama.com"
  elif ! curl -fs -m 3 http://127.0.0.1:11434/api/tags >/dev/null; then need "Ollama running, for --local: start the Ollama app"
  else ok "Ollama"; fi
fi

if [ "$check" = 1 ]; then [ "$missing" = 0 ] && echo "Everything required is here." || echo "$missing required thing(s) missing."; exit $([ "$missing" = 0 ] && echo 0 || echo 1); fi
if [ "$missing" != 0 ]; then echo; echo "Install what is marked MISSING, then run this again."; exit 1; fi
set -e

# The app looks for Node and Claude Code only in the usual places: one found elsewhere is named in your settings.
# Voice models from before they moved to the data folder (tts/models in this folder): moved once.
if [ -d "$src/tts/models" ] && [ ! -L "$src/tts/models" ] && [ ! -e "$voices" ]; then
  mkdir -p "$data" && mv "$src/tts/models" "$voices" && echo "  voice models moved to $voices"
fi
for p in node claude; do
  eval "at=\$$p"; if [ -n "$at" ] && [ "$at" != "$(usual "$p")" ]; then setting "$p" "$at" || exit 1; echo "  $p: $at (named in your settings, as the app would find another)"; fi
done
if [ "$local" = 1 ]; then
  model=$(curl -fs -m 3 http://127.0.0.1:11434/api/tags | "$node" -e 'let s = ""; process.stdin.on("data", d => s += d).on("end", () => console.log(JSON.parse(s).models?.[0]?.name ?? ""))')
  if [ -n "$model" ]; then { setting local "http://127.0.0.1:11434" url && setting local "$model" model; } || exit 1; echo "  local model: set under \"local\" in your settings (a model already named there is kept; $model is Ollama's first)"
  else echo "  Ollama has no model yet:  ollama pull <model> , then run this again with --local"; fi
fi

echo; echo "Helper packages..."
(cd "$src/bridge" && npm ci --omit=optional --ignore-scripts --no-audit --no-fund)
(cd "$src/tts" && npm ci --ignore-scripts --no-audit --no-fund)

if [ ! -f "$kokoro" ]; then
  echo; echo "English voice: Kokoro (about 90 MB, from Hugging Face, Apache 2.0 licence)."
  check_dir="${TMPDIR:-/tmp}/ca-voice-check"
  if askYes "Download it?"; then
    if (cd "$src/tts" && node samples.mjs "$check_dir" af_heart >/dev/null); then echo "  done"; else echo "  failed: run  sh setup.sh  again (the download resumes)"; fi
    rm -rf "${check_dir:?}"
  else echo "  skipped: the app will have no English voice of its own"; fi
fi

if [ "$uk" = 1 ] && [ ! -f "$supertonic/onnx/vocoder.onnx" ]; then
  echo; echo "Ukrainian voice: Supertonic 3 (about 380 MB, from Hugging Face)."
  echo "Its licence is BigScience Open RAIL-M, which restricts some uses: read $hf/Supertone/supertonic-3 first."
  if ask "Download it, accepting that licence?"; then
    got=""
    for f in LICENSE config.json onnx/tts.json onnx/unicode_indexer.json onnx/duration_predictor.onnx onnx/text_encoder.onnx onnx/vector_estimator.onnx onnx/vocoder.onnx \
             voice_styles/F1.json voice_styles/F2.json voice_styles/F3.json voice_styles/F4.json voice_styles/F5.json voice_styles/M1.json voice_styles/M2.json voice_styles/M3.json voice_styles/M4.json voice_styles/M5.json; do
      [ -f "$supertonic/$f" ] || fetch "$hf/Supertone/supertonic-3/resolve/main/$f" "$supertonic/$f" || { got=no; break; }
    done
    [ "$got" = no ] && echo "  failed: run this again (downloads resume)" || echo "  done"
  fi
fi

if [ "$holos" = 1 ] && { [ ! -f "$holosDir/decoder.onnx" ] || [ ! -f "$voices/stress/stress-common.json" ]; }; then
  echo; echo "Ukrainian voices: HolosTTS, the compact model (about 310 MB, from Hugging Face, MIT licence)."
  echo "Its preset voices were made from recordings used without their owners' consent: for your own use only."
  if ask "Download it?"; then
    got=""
    for f in holos_onnx.json voices.npz encoder.onnx prosody.onnx decoder.onnx; do
      [ -f "$holosDir/$f" ] || fetch "$hf/patriotyk/HolosTTS/resolve/main/onnx-int8/$f" "$holosDir/$f" || { got=no; break; }
    done
    [ "$got" = no ] && echo "  failed: run this again (downloads resume)"
    echo "  Its stress data is built once from ukrainian-word-stress (MIT), with Python 3.10 or newer and a temporary install of its packages (about 1.3 GB, deleted after)."
    # A failure here doesn't stop setup: the app is still built, and Ukrainian falls back to the other voices.
    if [ -f "$voices/stress/stress-common.json" ] || ask "Build it now? (needs Python 3.10 or newer)"; then
      if [ -f "$voices/stress/stress-common.json" ] || sh "$src/tts/tools/holos-stress.sh"; then echo "  done"
      else echo "  failed (it needs Python 3.10 or newer: python.org or  brew install python, and the network): run this again with --holos"; fi
    fi
  fi
fi

if [ "$whisper" = 1 ]; then
  echo; echo "Whisper: whisper.cpp from Homebrew and its large-v3-turbo model (570 MB, MIT licence)."
  if ! have whisper-server; then
    if have brew; then ask "Install whisper.cpp with Homebrew?" && brew install whisper.cpp
    else echo "  Homebrew isn't installed (https://brew.sh): install it, then run this again with --whisper"; fi
  fi
  if have whisper-server && [ ! -f "$whisperModel" ] && ask "Download the Whisper model?"; then fetch "$hf/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin" "$whisperModel" && echo "  done"; fi
fi

echo; echo "Building the app..."
sh "$src/build.sh"
echo
app=$(sed -n 's/^name="\([^"]*\)".*/\1/p' "$src/build.sh" | head -1)
echo "Ready. Start it with:  open \"$src/${app:-Buddy}.app\""
echo "On first launch it says where it keeps notes and opens Settings at Setup; what macOS must still allow is"
echo "listed at the top. Call it by holding Fn (or the key you choose)."
