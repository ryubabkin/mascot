#!/bin/sh
set -eu
umask 077
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Queue.swift also contains the running app. Compile just its wire types.
{
    echo 'import Foundation'
    sed -n '/^enum NewsOutcome:/p; /^struct Fact:/,/^}/p' "$root/app/Conversation/Queue.swift"
} > "$tmp/Fact.swift"
swiftc "$root/app/Core/Language.swift" "$root/app/Mac/Watch.swift" "$root/app/Mac/Connectors.swift" \
    "$root/app/Mac/Follows.swift" "$tmp/Fact.swift" "$root/tools/inbox/Rollback.swift" -o "$tmp/rollback"
"$tmp/rollback" "$@"
