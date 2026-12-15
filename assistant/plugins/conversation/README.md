# The assistant's skills

Loaded by the conversation as a local plugin (`plugins` in `assistant/config/config.json`), so a new Mac needs nothing from `~/.claude`. Copied from a skill library; update them here.

| Skill | What | Origin |
|---|---|---|
| `obsidian-markdown`, `obsidian-bases`, `json-canvas`, `obsidian-cli` | Obsidian's formats and command line | Upstream named in each `UPSTREAM.md` (MIT, `LICENSE`), lightly edited |
| `llm-wiki` | Keeping an LLM wiki in a vault folder | The user's own |
| `hide-and-seek` | How to play hide and seek with the user, with `desktop` and `move` | Written for the assistant |

Everything else the assistant does is its own tools in `bridge/`. Claude Code's built-in skills, and the document skills synced from the claude.ai account, come with Claude Code; the coding ones are switched off for the assistant (`lean()` in `bridge/bridge.mjs`).
