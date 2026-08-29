# LLM Wiki — Karpathy's Knowledge Base Pattern

> Agent skill: how to build and maintain a persistent, compounding knowledge base for this
> project. Adapted from [Andrej Karpathy's LLM Wiki pattern](https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f).

**Core idea:** Unlike traditional RAG (which rediscovers knowledge from scratch per query),
a wiki compiles knowledge *once* and keeps it current. Cross-references are already there,
contradictions are already flagged, and synthesis reflects everything ingested.

**Division of labor:** The human curates sources and directs analysis. The agent summarizes,
cross-references, files, and maintains consistency.

---

## When This Applies

- Creating / building / starting a wiki or knowledge base
- Ingesting a source (URL, PDF, pasted text) into the wiki
- Answering a question where an existing wiki is present
- Linting / auditing / health-checking the wiki
- Any "research" or "notes" context

## Location

Set the wiki root via `WIKI_PATH` (defaults to `~/wiki` if unset):

```bash
WIKI="${WIKI_PATH:-$HOME/wiki}"
```

The wiki is just a directory of markdown files — open it in Obsidian, VS Code, or any editor.
No database, no special tooling.

## Architecture: Three Layers

```
wiki/
├── SCHEMA.md           # Conventions, structure rules, domain config
├── index.md            # Sectioned content catalog with one-line summaries
├── log.md              # Chronological action log (append-only, rotated yearly)
├── raw/                # Layer 1: Immutable source material
│   ├── articles/       # web articles, clippings
│   ├── papers/         # PDFs, arxiv papers
│   ├── transcripts/    # meeting notes, interviews
│   └── assets/         # images, diagrams referenced by sources
├── entities/           # Layer 2: people, orgs, products, models
├── concepts/           # Layer 2: topic pages
├── comparisons/        # Layer 2: side-by-side analyses
└── queries/            # Layer 2: filed query results worth keeping
```

- **Layer 1 — Raw sources:** immutable. Read, never modify.
- **Layer 2 — The wiki:** agent-owned md files, created/updated/cross-referenced by the agent.
- **Layer 3 — The Schema:** `SCHEMA.md` defines structure, conventions, and tag taxonomy.

## Session Start (CRITICAL)

Before any operation, **orient yourself**:

1. Read `SCHEMA.md` (domain + conventions + tag taxonomy)
2. Read `index.md` (what pages exist)
3. Scan the last 20–30 lines of `log.md` (recent activity)

This prevents duplicate pages, missed cross-references, and schema violations.

## Core Operations

### 1. Ingest
1. **Capture the raw source** → save to `raw/` (URL via web_extract → `raw/articles/`, PDF → `raw/papers/`). Add a raw frontmatter block with `source_url`, `ingested`, and `sha256` of the body (enables drift detection on re-ingest).
2. **Check what exists** — search `index.md` first; don't create duplicates.
3. **Write/update pages** — create only if threshold met (2+ source mentions, or central to one source). Add new info to existing pages. Cross-reference with `[[wikilinks]]` (min 2 outbound links/page). Only taxonomy tags.
4. **Update navigation** — add new pages to `index.md` alphabetically, bump the page-count header, append a `## [YYYY-MM-DD] ingest | Title` entry to `log.md`.
5. **Report** — list every file created/updated.

### 2. Query
1. Read `index.md` for relevant pages (for 100+ page wikis, also `search_files`).
2. Read the pages, synthesize an answer, cite the wiki pages you drew from.
3. **File valuable answers back** — substantial comparisons/deep-dives become `queries/` or `comparisons/` pages (only the painful-to-re-derive ones).
4. Log the query.

### 3. Lint (health-check)
Programmatically scan for:
- **Orphan pages** (no inbound wikilinks)
- **Broken wikilinks** (targets that don't exist)
- **Index completeness** (every page listed in index.md)
- **Frontmatter validity** (required fields, tags in taxonomy)
- **Stale content** (updated date >90 days behind sources)
- **Contradictions** (conflicting claims; surface `contested: true`)
- **Quality signals** (`confidence: low`, single-source pages)
- **Source drift** (sha256 mismatch in `raw/`)
- **Page size** (>200 lines → split candidate)
- **Tag audit**; **log rotation** (>500 entries)

Report findings grouped by severity, then append a lint log entry.

## Page Convention (SCHEMA.md)

- **File names:** lowercase, hyphenated, no spaces (e.g. `transformer-architecture.md`)
- **Frontmatter** on every page:
  ```yaml
  ---
  title: Page Title
  created: YYYY-MM-DD
  updated: YYYY-MM-DD
  type: entity | concept | comparison | query | summary
  tags: [from taxonomy]
  sources: [raw/articles/source-name.md]
  confidence: high | medium | low   # optional, for weak/fast-moving claims
  contested: true                   # optional, unresolved contradictions
  contradictions: [other-page-slug] # optional, conflicting pages
  ---
  ```
- **Taxonomy:** define 10–20 top-level tags in SCHEMA.md; every tag used must appear there.
- **Thresholds:** create a page at 2+ mentions or when central to one source; add to existing for passing mentions; split >200 lines; archive when fully superseded (`_archive/`).
- **Provenance:** on 3+ source pages, append `^[raw/articles/source.md]` at paragraph ends to trace claims.

## Pitfalls

- **Never modify `raw/`** — immutable. Corrections go in wiki pages.
- **Always orient first** (SCHEMA + index + log) — fixes duplicates & missed links.
- **Always update `index.md` and `log.md`** — they're the navigational backbone.
- **Don't create pages for passing mentions**; **don't create pages without 2+ cross-links**.
- **Frontmatter is required**; **tags must come from the taxonomy**.
- **Handle contradictions explicitly** — don't silently overwrite; note both claims with dates.
- **Ask before mass-updating** (10+ existing pages) — confirm scope first.
- **Rotate the log** at 500 entries → `log-YYYY.md`.

---

*This is the `llm-wiki` Hermes skill reproduced as repo documentation. For the runnable agent
skill, see the Hermes skill library (`skill_view name='llm-wiki'`).*