#!/usr/bin/env python3
"""Lint an LLM wiki: python3 wiki_lint.py <project-folder> [--wiki wiki] [--all] [--json]

Errors (exit 1): missing index.md, broken links, wiki pages not in the index,
unresolvable sources. Warnings: ambiguous links (same note name twice), pages
without sources, pages older than their
sources, uncovered sources, malformed log lines.
"""
from __future__ import annotations

import argparse
import datetime
import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote

SKIP_DIRS = {".git", ".obsidian", ".trash", "node_modules", ".venv"}
ROOT_FILES = {"index.md", "log.md", "AGENTS.md", "CLAUDE.md"}
WIKILINK = re.compile(r"!?\[\[([^\]\n]+?)\]\]")
MDLINK = re.compile(r"!?\[[^\]\n]*\]\(([^)\n]+)\)")
FENCE = re.compile(r"```.*?```", re.S)
INLINE_CODE = re.compile(r"`[^`\n]*`")
LOG_LINE = re.compile(r"^## \[\d{4}-\d{2}-\d{2}\] [a-z]+ \| .+")
SCHEME = re.compile(r"^[a-z][a-z0-9+.-]*:", re.I)


def excluded(path: Path) -> bool:
    """A note marked `searchable: false` or `agent-access: none` stays out of the wiki."""
    m = re.match(r"^---\n(.*?)\n---", path.read_text(errors="replace"), re.S)
    block = m.group(1) if m else ""
    return bool(re.search(r"^(?:searchable|index):[ \t]*[\"']?false\b", block, re.M | re.I)
                or re.search(r"^agent-access:[ \t]*[\"']?(none|false)\b", block, re.M | re.I))


def vault_root(start: Path) -> Path:
    for p in [start, *start.parents]:
        if (p / ".obsidian").is_dir():
            return p
    return start


def walk(root: Path) -> list[Path]:
    out = []
    for p in root.rglob("*"):
        if p.is_file() and not SKIP_DIRS.intersection(p.relative_to(root).parts):
            out.append(p)
    return out


class Resolver:
    def __init__(self, vault: Path, files: list[Path]) -> None:
        self.vault = vault
        self.by_name: dict[str, list[Path]] = {}
        for f in files:
            self.by_name.setdefault(f.name.lower(), []).append(f)

    def wikilink(self, target: str, source: Path) -> Path | None:
        name = target.split("|", 1)[0].split("#", 1)[0].strip()
        if not name:
            return source
        if not Path(name).suffix or Path(name).suffix.lower() not in {".png", ".jpg", ".jpeg", ".gif", ".svg",
                                                                        ".pdf", ".excalidraw", ".canvas",
                                                                        ".base", ".webp", ".md"}:
            name = f"{name}.md"
        candidates = self.by_name.get(Path(name).name.lower(), [])
        if "/" in name:
            suffix = name.lower().lstrip("/")
            candidates = [c for c in candidates if c.relative_to(self.vault).as_posix().lower().endswith(suffix)]
        if not candidates:
            return None
        return min(candidates, key=lambda c: len(c.relative_to(self.vault).parts))

    def is_ambiguous(self, target: str) -> bool:
        name = target.split("|", 1)[0].split("#", 1)[0].strip()
        if not name or "/" in name:
            return False
        if not name.lower().endswith(".md") and "." not in Path(name).name:
            name = f"{name}.md"
        return len(self.by_name.get(Path(name).name.lower(), [])) > 1

    def mdlink(self, target: str, source: Path) -> Path | None | bool:
        target = target.strip().split(" \"", 1)[0].strip("<>")
        if not target or target.startswith("#") or SCHEME.match(target):
            return True
        path = unquote(target.split("#", 1)[0])
        if not path:
            return True
        for base in (source.parent, self.vault):
            candidate = (base / path.lstrip("/") if base == self.vault else base / path).resolve()
            if candidate.is_file():
                return candidate
        return self.wikilink(target=path, source=source)


def strip_code(text: str) -> str:
    return INLINE_CODE.sub("", FENCE.sub("", text))


def frontmatter(text: str) -> dict[str, str]:
    if not text.startswith("---\n"):
        return {}
    end = text.find("\n---", 4)
    if end < 0:
        return {}
    fields: dict[str, str] = {}
    key = None
    for line in text[4:end].splitlines():
        m = re.match(r"^([A-Za-z0-9_-]+):\s*(.*)$", line)
        if m:
            key = m.group(1)
            fields[key] = m.group(2)
        elif key and line.startswith((" ", "\t", "-")):
            fields[key] += "\n" + line
    return fields


def links_in(
    text: str,
    source: Path,
    resolver: Resolver
) -> tuple[set[Path], list[str], list[str]]:
    found: set[Path] = set()
    broken: list[str] = []
    ambiguous: list[str] = []
    body = strip_code(text)
    for m in WIKILINK.finditer(body):
        hit = resolver.wikilink(target=m.group(1), source=source)
        if hit is None:
            broken.append(f"[[{m.group(1)}]]")
        else:
            found.add(hit.resolve())
            if resolver.is_ambiguous(target=m.group(1)):
                ambiguous.append(f"[[{m.group(1)}]]")
    for m in MDLINK.finditer(body):
        hit = resolver.mdlink(target=m.group(1), source=source)
        if hit is None:
            broken.append(f"({m.group(1)})")
        elif isinstance(hit, Path):
            found.add(hit.resolve())
    return found, broken, ambiguous


def parse_date(value: str) -> datetime.date | None:
    m = re.search(r"\d{4}-\d{2}-\d{2}", value or "")
    return datetime.date.fromisoformat(m.group(0)) if m else None


def lint(
    project: Path,
    wiki_dir: str,
    check_all: bool
) -> dict:
    project = project.resolve()
    vault = vault_root(start=project)
    vault_files = walk(root=vault)
    resolver = Resolver(vault=vault, files=vault_files)
    project_files = [f.resolve() for f in vault_files if project in f.resolve().parents]
    wiki_root = (project / wiki_dir).resolve()
    wiki_pages = [f for f in project_files if wiki_root in f.parents and f.suffix == ".md"]
    index = project / "index.md"
    report: dict = {"project": str(project), "errors": {}, "warnings": {}, "stats": {}}
    errors, warnings = report["errors"], report["warnings"]

    if not index.is_file():
        errors["missing"] = ["index.md"]
    if not (project / "AGENTS.md").is_file():
        warnings["missing"] = ["AGENTS.md (schema)"]

    checked = wiki_pages + [p for p in (index,) if p.is_file()]
    if check_all:
        checked = [f for f in project_files if f.suffix == ".md"]
    broken: dict[str, list[str]] = {}
    ambiguous: dict[str, list[str]] = {}
    for page in checked:
        _, bad, unclear = links_in(
            text=page.read_text(errors="replace"),
            source=page,
            resolver=resolver
        )
        if bad:
            broken[str(page.relative_to(project))] = sorted(set(bad))
        if unclear:
            ambiguous[str(page.relative_to(project))] = sorted(set(unclear))
    if broken:
        errors["broken_links"] = broken
    if ambiguous:
        warnings["ambiguous_links"] = ambiguous

    if index.is_file():
        in_index, _, _ = links_in(
            text=index.read_text(errors="replace"),
            source=index,
            resolver=resolver
        )
        orphans = [str(p.relative_to(project)) for p in wiki_pages if p not in in_index]
        if orphans:
            errors["not_in_index"] = sorted(orphans)

    cited: set[Path] = set()
    unsourced, stale, bad_sources = [], {}, {}
    for page in wiki_pages:
        text = page.read_text(errors="replace")
        fm = frontmatter(text=text)
        linked, _, _ = links_in(
            text=text,
            source=page,
            resolver=resolver
        )
        cited |= linked
        sources_field = fm.get("sources", "")
        targets = WIKILINK.findall(sources_field)
        if not targets:
            unsourced.append(str(page.relative_to(project)))
            continue
        updated = parse_date(value=fm.get("updated", ""))
        newer = []
        for t in targets:
            hit = resolver.wikilink(target=t, source=page)
            if hit is None:
                bad_sources.setdefault(str(page.relative_to(project)), []).append(f"[[{t}]]")
                continue
            cited.add(hit.resolve())
            if updated and datetime.date.fromtimestamp(hit.stat().st_mtime) > updated:
                newer.append(hit.name)
        if newer:
            stale[str(page.relative_to(project))] = sorted(newer)
    if bad_sources:
        errors["unresolved_sources"] = bad_sources
    if unsourced:
        warnings["no_sources"] = sorted(unsourced)
    if stale:
        warnings["older_than_sources"] = stale

    sources = [f for f in project_files
               if f.suffix == ".md" and wiki_root not in f.parents
               and not (f.parent == project and f.name in ROOT_FILES)
               and not excluded(f)]
    uncovered = sorted(str(f.relative_to(project)) for f in sources if f not in cited)
    if uncovered:
        by_folder: dict[str, int] = {}
        for u in uncovered:
            top = u.split("/", 1)[0] if "/" in u else "."
            by_folder[top] = by_folder.get(top, 0) + 1
        warnings["uncovered_sources"] = {"by_folder": by_folder, "files": uncovered}

    log = project / "log.md"
    if log.is_file():
        bad_log = [line for line in log.read_text(errors="replace").splitlines()
                   if line.startswith("## ") and not LOG_LINE.match(line)]
        if bad_log:
            warnings["log_format"] = bad_log

    report["stats"] = {"wiki_pages": len(wiki_pages), "sources": len(sources),
                       "sources_cited": len(sources) - len(uncovered)}
    return report


def print_report(report: dict, limit: int) -> None:
    s = report["stats"]
    print(f"{report['project']}: {s['wiki_pages']} wiki pages, {s['sources_cited']}/{s['sources']} sources cited")
    for level in ("errors", "warnings"):
        for key, value in report[level].items():
            print(f"\n{level[:-1].upper()} {key}")
            if isinstance(value, dict) and "by_folder" in value:
                for folder, n in sorted(value["by_folder"].items()):
                    print(f"  {n:4d}  {folder}/")
                continue
            items = value.items() if isinstance(value, dict) else [(v, None) for v in value]
            for n, (k, v) in enumerate(items):
                if n == limit:
                    print(f"  … {len(value) - limit} more")
                    break
                print(f"  {k}" + (f": {', '.join(v)}" if v else ""))
    if not report["errors"] and not report["warnings"]:
        print("clean")


def main() -> int:
    ap = argparse.ArgumentParser(description="Lint an LLM wiki")
    ap.add_argument("project", type=Path)
    ap.add_argument(
        "--wiki",
        default="wiki",
        help="wiki folder inside the project (default: wiki)"
    )
    ap.add_argument(
        "--all",
        action="store_true",
        help="also check links in every source note"
    )
    ap.add_argument("--json", action="store_true")
    ap.add_argument(
        "--limit",
        type=int,
        default=25,
        help="max items per section in text output"
    )
    args = ap.parse_args()
    if not args.project.is_dir():
        print(f"not a folder: {args.project}", file=sys.stderr)
        return 2
    report = lint(
        project=args.project,
        wiki_dir=args.wiki,
        check_all=args.all
    )
    if args.json:
        print(json.dumps(
            obj=report,
            indent=1,
            ensure_ascii=False
        ))
    else:
        print_report(report=report, limit=args.limit)
    return 1 if report["errors"] else 0


if __name__ == "__main__":
    sys.exit(main())
