---
name: obsidian-cli
description: "Drive the running Obsidian app with the obsidian CLI: link-safe move and rename, backlinks, orphans, unresolved links, Bases queries, daily notes, plugin and theme development. Use when an operation needs Obsidian's link index."
---

# Obsidian CLI

Use the `obsidian` CLI to interact with a running Obsidian instance. Requires Obsidian to be open.

## In the user's vault

These rules come first; the rest of this skill is upstream reference.

- Target it explicitly: `obsidian vault=<name> <command>`. `<name>` is the vault folder's own name: the last part of the notes folder's path.
- **Search, daily notes and moves go through the assistant's own tools**, not this CLI: `search_notes`, `take_note` and `move_note`. The CLI's `search`, `read`, `files` and `daily:*` see the whole vault and ignore its access rules (closed folders, `agent-access`, `searchable`).
- Links, orphans, unresolved links and Bases: `obsidian_links`. Use the CLI itself only for what no tool of yours does: `property:read`, `history:read`.
- If "This setup" says Obsidian's command-line tool is not found, none of this applies.
- Never run `eval`, `dev:*`, `plugin:*`, `theme:*`, `snippet:*`, `delete`, `history:restore` or `sync:restore` unless the user asks for that exact thing.
- If Obsidian isn't running, say so; don't launch it without asking.

## Command reference

Run `obsidian help` to see all available commands. This is always up to date. Full docs: https://help.obsidian.md/cli

## Syntax

**Parameters** take a value with `=`. Quote values with spaces:

```bash
obsidian vault=<name> rename file="My Note" name="New Title"
```

**Flags** are boolean switches with no value:

```bash
obsidian vault=<name> orphans total
```

## File targeting

Many commands accept `file` or `path` to target a file. Without either, the active file is used.

- `file=<name>` — resolves like a wikilink (name only, no path or extension needed)
- `path=<path>` — exact path from vault root, e.g. `folder/note.md`

## Common patterns

```bash
obsidian vault=<name> move file="My Note" to="Research/"
obsidian vault=<name> rename file="My Note" name="Better Title"
obsidian vault=<name> backlinks file="My Note"
obsidian vault=<name> unresolved
obsidian vault=<name> orphans total
obsidian vault=<name> base:query file="Projects" view="Open"
obsidian vault=<name> property:read name="status" file="My Note"
```

Use `silent` to prevent files from opening and `total` on list commands to get a count. Check exact parameters with `obsidian help <command>`.

## Plugin and theme development

Only when the user asks for it: read [references/PLUGIN_DEV.md](references/PLUGIN_DEV.md).
