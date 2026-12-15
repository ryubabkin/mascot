---
name: llm-wiki
description: "Set up and maintain an LLM wiki (Karpathy pattern) in a folder: sources stay untouched; the agent keeps index.md, log.md and linked synthesis pages. Use to set up a wiki, ingest a source, answer from it, or lint it."
---

# LLM wiki

A project folder becomes a knowledge base with three layers:

| Layer | What | Who writes it |
|---|---|---|
| **Sources** | Everything already in the folder: notes, docs, exports, sub-wikis | The user. The agent never edits, moves or deletes them |
| **Wiki** | `wiki/`: synthesis pages (components, topics, decisions, people, glossary), every claim linked to its sources | The agent |
| **Schema** | `AGENTS.md` at the project root: scope, page types, conventions, workflows | Agent drafts, user owns |

Plus two files at the project root, both maintained by the agent:
- `index.md`: the entry point, one line per wiki page. Read it first.
- `log.md`: append-only history. One line per operation, `## [YYYY-MM-DD] <op> | <what>`, where `<op>` is `setup`, `compile`, `ingest`, `query`, `lint` or `fix`.

Every operation starts by reading `AGENTS.md` and `index.md`, never by scanning the whole folder.

## Setup (new wiki, or converting an existing folder)

1. **Survey, don't read everything.** List the files with sizes and word counts. Read any existing instruction files, indexes and hub notes (`_index.md`, `README`, `ENTRYPOINT.md`, MOCs) first: they are compressed context.
2. **Respect what exists.**
   - A subfolder with its own schema or index is a **sub-wiki**. Treat it as one source: read its index, cite its pages, and never edit it from the parent wiki.
   - Keep the folder's existing conventions (highlighting, diagram format, placement rules) and copy them into the schema.
3. **Propose before writing.** Show the user the scope, the page list (name + one line each) and anything you'd exclude, and wait for a yes. At setup, only `AGENTS.md`, `index.md`, `log.md` and `wiki/` are created. Nothing else in the folder changes.
4. **Write the schema** from `schema-template.md` (next to this file), filled in for this project.
5. **Compile the pages** (see **Page rules**).
   - Go in dependency order: overview first, then components and topics, then cross-cutting pages (glossary, decisions, open questions).
   - For a large corpus, split the work into batches of related pages. Each batch gets the page list, so links between pages line up. If your environment can run parallel helpers, give each one a batch.
6. **Write `index.md` and a `log.md` entry, then lint.**

## Ingest (a new or changed source)

1. Read the source.
2. Find the wiki pages it touches: typically 3–15. Use `index.md` and a search for its key terms.
3. Update those pages. Add a new page only for a topic that recurs or matters on its own.
4. **Contradictions:** never silently overwrite. Keep the old claim, mark it `==superseded by [[source]] (YYYY-MM-DD)==` and state the new one with its source.
5. Update `index.md` if pages were added, then append to `log.md`.

## Query

1. Answer from `index.md` and the wiki pages.
2. Open sources only to verify or fill a gap, and cite what you used.
3. If the answer is reusable (a comparison, a decision summary), offer to file it as a wiki page. A good answer should not be lost in chat.

## Lint

- Run `python3 wiki_lint.py <project-folder>` (the script sits next to this file; Python 3 standard library only).
  - It reports broken links, pages missing from the index, pages without sources, pages older than their sources, and uncovered sources.
  - `--json` gives machine-readable output.
- Then check by reading what a script can't:
  - claims that contradict each other across pages;
  - terms used on several pages but missing from the glossary.
- **Report the findings; don't fix many pages without a yes.** Log the lint run.

## Page rules

- **Frontmatter:**

  ```yaml
  ---
  type: wiki
  sources: ["[[Source note A]]", "[[Source note B]]"]
  updated: 2026-09-29
  ---
  ```

  - `sources` lists every note the page draws on.
  - `updated` is the date of the last compile or ingest.
- **Links:** use `[[wikilinks]]` to sources and to other wiki pages. Link claims inline where it matters, not only in the frontmatter.
- **Names:** readable titles (`Guardrails.md`, `Session Management.md`), unique within the project.
- **Style:** short, factual, current state first. Say what is decided vs proposed vs open, and distinguish policy or target state from what is built.
- **Scope:** sources are files inside the project folder only. Never pull in notes from outside it (other projects, clients or private notes), even if they are relevant.
