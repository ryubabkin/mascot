# Schema template (`AGENTS.md` at the project root)

`AGENTS.md` is read by most coding agents. Claude Code reads only
`CLAUDE.md` (or `.claude/CLAUDE.md`), so give it a way in:

- **Best:** a symlink `.claude/CLAUDE.md` → `../AGENTS.md`. It works from any
  subfolder, and in a synced notes vault the hidden folder stays per machine.
- **Fallback:** a one-line `CLAUDE.md` containing `@AGENTS.md`. It only works
  when the agent is started in this folder: from a subfolder, Claude Code skips
  a parent's imports.

If a real `CLAUDE.md` already exists there, move its content into `AGENTS.md`.

Fill in the `<…>` parts and delete what doesn't apply.

````markdown
# <Project> — LLM wiki

<One paragraph: what the project is, who the wiki is for, what questions it should answer.>

## Always start here

Read `index.md` first. Search for specific terms instead of reading whole
folders. `log.md` is the history (append-only).

## Layers

- **Sources (read-only):** everything in this folder except `wiki/`,
  `index.md`, `log.md` and this file. Never edit, move or delete them.
  - <Folder A/>: <what it holds>
  - <Folder B/>: <what it holds>
- **Sub-wikis:** <folder> has its own schema (<its instruction file>) and
  index (<its index file>). Cite it; never edit it from here.
- **Excluded:** <folders or notes that are out of scope, and why>
- **Wiki (agent-maintained):** `wiki/`.

## Page types

| Type | Folder | One page per |
|---|---|---|
| overview | `wiki/` | the project (one page) |
| component | `wiki/components/` | <system part / module / service> |
| topic | `wiki/topics/` | <cross-cutting subject> |
| initiative | `wiki/initiatives/` | <use case / sub-project> |
| decision | `wiki/Decisions.md` | one table row per decision |
| glossary | `wiki/Glossary.md` | one row per term |

Frontmatter: `type: wiki`, `sources: ["[[…]]"]`, `updated: YYYY-MM-DD`.

## Workflows

- **Ingest** a new or changed source: update the pages it touches, then
  `index.md`, then `log.md`. Mark contradicted claims
  `==superseded by [[source]] (date)==` instead of deleting them.
- **Query:** answer from the wiki and cite pages. Offer to file reusable
  answers as pages.
- **Lint:** run the wiki lint and report the findings. Don't bulk-fix without
  a yes.

## Conventions

- <Project-specific rules, e.g. "diagrams in Mermaid", "highlight changes with ==…==">
- Never ingest anything from outside this folder.
````
