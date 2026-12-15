# Security

Buddy runs Claude on your Mac with access to your files, apps and notes, so its borders matter: what it may touch without a click, what always asks, and what stays closed. They are described in [docs/privacy.md](docs/privacy.md), and the code that sets them is [bridge/policy.mjs](bridge/policy.mjs).

## Reporting a problem

Please report a way around these borders privately, through GitHub's **Report a vulnerability** button on the repository's Security tab, not in a public issue. Say what you did, what it reached, and the version (Settings → Advanced → Health).

Worth reporting, for example:

- the assistant reading, changing or sending something without the click the docs promise;
- a file, folder or app the docs call closed that it can still reach;
- something spoken being written to disk, or anything leaving the Mac that [docs/privacy.md](docs/privacy.md#what-leaves-the-mac) doesn't name;
- a character folder that runs code outside its drawing sandbox when added.

## Supported versions

Only the latest release gets fixes.
