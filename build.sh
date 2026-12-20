#!/bin/sh
# Builds Buddy.app next to this script (or in $1, for a test copy).
#
# The real build also installs a copy of the helpers (bridge/, assistant/, tts/) and runs from it, so
# an edit or a branch switch in this folder never changes the running assistant until the next build.
# Copies go to ~/Library/Application Support/Buddy/runtime/<time>/, files that didn't change
# shared with the previous copy; the three newest are kept, so an app still running from an older one keeps it.
# The voice models are not part of it: they are in the data folder (voices/, tts/models.mjs).
set -e
src=$(cd "$(dirname "$0")" && pwd)
name="Buddy" bundle="local.buddy" data="Buddy"
# The helpers' packages must be the ones their lock files name: npm ci (as setup.sh runs) puts them in
# step; a stale or hand-changed node_modules stops the build here instead of misbehaving later.
for part in bridge tts; do
  lock="$src/$part/package-lock.json" seen="$src/$part/node_modules/.package-lock.json"
  if [ ! -f "$seen" ]; then echo "$part/node_modules is missing: run  sh setup.sh  (or npm ci in $part)"; exit 1; fi
  if ! node -e 'const [a, b] = process.argv.slice(1).map(f => JSON.parse(require("fs").readFileSync(f, "utf8")).packages); for (const [k, v] of Object.entries(a)) if (k && b[k]?.version !== v.version && !v.optional) { console.error(k); process.exit(1) }' "$lock" "$seen"; then
    echo "$part/node_modules doesn't match its lock file: run  npm ci  in $part"; exit 1
  fi
done
if [ -n "$1" ]; then app="$1/Buddy.app"; else app="$src/$name.app"; fi     # a test copy keeps the plain name (check.sh)
# A test copy has a bundle id of its own, so its settings are never the user's (check.sh empties them first).
# CA_TEST_SUFFIX gives copies built side by side (a parallel mutation run) a settings store each.
if [ -n "$1" ]; then bundle="$bundle.test${CA_TEST_SUFFIX:+.$CA_TEST_SUFFIX}"; fi
support="$HOME/Library/Application Support"
bridgeDir="$src/bridge"; ttsDir="$src/tts"
# The version: VERSION, the commit count as the build number, and the commit (+ when there are
# changes not yet committed).
version=$(tr -d ' \n' < "$src/VERSION")
build=$(git -C "$src" rev-list --count HEAD 2>/dev/null || echo 0)
commit=$(git -C "$src" rev-parse --short HEAD 2>/dev/null || echo unknown)
[ -n "$(git -C "$src" status --porcelain 2>/dev/null)" ] && commit="$commit+"
# Compiled to a file of its own first: the app is written only once the compile and, on a real build, the
# helpers' copy have succeeded. A failed compile changes nothing.
bin=$(mktemp "${TMPDIR:-/tmp}/buddy-bin.XXXXXX")
[ -n "$bin" ] && [ -f "$bin" ] || exit 1
# Every Swift file under app/, in its area folder. The self-tests (app/Tests) are compiled only into a
# test copy ($1): the installed app carries none of them. The list is read line by line, so a folder
# with a space in its path builds too (in a subshell: "set --" would replace this script's $1).
if [ -n "$1" ]; then tests="-D SELFTEST"; else tests=""; fi
(
  set --
  while IFS= read -r f; do
    case "$f" in "$src/app/Tests/"*) [ -z "$tests" ] && continue ;; esac
    set -- "$@" "$f"
  done <<FILES
$(find "$src/app" -name '*.swift' | sort)
FILES
  swiftc -O -parse-as-library $tests -module-cache-path "${TMPDIR:-/tmp}/ca-module-cache" "$@" -o "$bin"
) || exit 1
if [ -z "$1" ]; then
  base="$support/${data:?}/runtime"
  new="$base/$(date +%Y%m%d-%H%M%S)"
  # A copy without SOURCE was never finished: it is removed and never used as the previous one.
  for d in "$base"/2*; do [ -d "$d" ] && [ ! -f "$d/SOURCE" ] && rm -rf "$d"; done
  prev=""; for d in "$base"/2*; do [ -f "$d/SOURCE" ] && prev="$d"; done
  mkdir -p "$new"
  for part in bridge assistant tts; do
    if [ -n "$prev" ]; then rsync -a --delete --exclude models --exclude '.*.tmp' --exclude /test --link-dest="$prev/$part" "$src/$part/" "$new/$part/"
    else rsync -a --delete --exclude models --exclude '.*.tmp' --exclude /test "$src/$part/" "$new/$part/"; fi
  done
  printf '%s\n' "$src" > "$new/SOURCE"          # the helper keeps this folder closed to the assistant too
  printf "%s %s\n" "$(tr -d " \n" < "$src/VERSION")" "$(git -C "$src" rev-parse --short HEAD 2>/dev/null)" > "$new/VERSION"
  ls -1d "$base"/2* | sort -r | tail -n +4 | while IFS= read -r old; do rm -rf "$old"; done
  bridgeDir="$new/bridge"; ttsDir="$new/tts"
  echo "Helpers installed in $new"
fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
mv "$bin" "$app/Contents/MacOS/Buddy"
cp "$src/bridge/storage.json" "$app/Contents/Resources/storage.json"
cp "$src/CHANGELOG.md" "$app/Contents/Resources/CHANGELOG.md"
# The shipped characters' idle and arrival films, so the mascot shows at the very first start (bridge/first-films.mjs).
rm -rf "${app:?}/Contents/Resources/films"
node "$src/bridge/first-films.mjs" "$app/Contents/Resources/films" >/dev/null || echo "Warning: the first films were not made; the mascot shows once the helper has drawn it."
cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$bundle</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CADataFolder</key><string>$data</string>
  <key>CFBundleExecutable</key><string>Buddy</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$build</string>
  <key>CACommit</key><string>$commit</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>To switch dark and light mode, and to show maps in one browser tab, when you ask.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>To tell you what is on your calendar and to add events you approve.</string>
  <key>NSRemindersFullAccessUsageDescription</key><string>To list your reminders and add the ones you approve.</string>
  <key>NSAudioCaptureUsageDescription</key><string>Only if you turn on "Hear what the Mac plays": the last 30 seconds of what the Mac plays stay in memory, and are written down on this Mac when you ask.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Only when your notes folder, or a file you ask about, is in Documents.</string>
  <key>NSDesktopFolderUsageDescription</key><string>Only when your notes folder, or a file you ask about, is on the Desktop.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>Only when your notes folder, or a file you ask about, is in Downloads.</string>
  <key>NSMicrophoneUsageDescription</key><string>Buddy listens after you call him, and all the time only if you turn on "always listen".</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Your speech is turned into text on this Mac.</string>
  <key>CABridgeDir</key><string>$bridgeDir</string>
  <key>CATTSDir</key><string>$ttsDir</string>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
EOF
# macOS ties permissions to the signature. Ad-hoc signing changes with every build, which silently drops
# them; a self-signed "Code Signing" certificate with this name (made once in Keychain Access) keeps them.
identity="Buddy Signing"
if security find-identity -p codesigning 2>/dev/null | grep -qF "\"$identity\""; then
  codesign --force --sign "$identity" "$app" >/dev/null
else
  codesign --force --sign - "$app" >/dev/null 2>&1
  echo "Signed ad hoc: macOS will ask for its permissions again (see docs/install.md)."
fi
echo "Built $app ($version, build $build, $commit)"
