---
name: codebase-map
description: Generate a temporary visual map of a git repository under /tmp - overview diagram, entry-point table, annotated file trees, module interaction diagrams, and module inputs/outputs - pinned to one commit and never committed. Use when the user wants the whole map of a codebase to read or keep open (代码库地图, 梳理代码结构, 画模块关系, 入口在哪); for a single "how does X work" question use /how instead.
disable-model-invocation: true
---

# Codebase Map

Generate a one-off visual map of a git repository under `/tmp`: diagrams, annotated file trees, and
tables carry the structure; prose only explains what a picture cannot (such as why a connection is
one-way or an out-of-code constraint). Pin the map to one commit and never commit it; regenerate when
the code moves on.

Choose by the question:

- `/how`: how one subsystem or path works, answered in chat.
- `/why`: design rationale from commits and PRs.
- `/codebase-map`: the full repository map — entry points, file trees, and module interactions.

## 1. Pin the Snapshot

Run from the repository (`<skill-dir>` holds this file):

```bash
<skill-dir>/scripts/codebase-map target --repo . [--rev <ref>]
```

It prints the map path, an exported source directory for that commit (default `HEAD`), and the
snapshot line. Write the map to that path and place the snapshot line verbatim directly under the
title. Read code only from the exported source directory, never the working tree. Submodules are not
exported; treat them as external parts. When two branches matter, run `target --rev` for each, map
the first, and read the second from its own export.

## 2. Inspect Before Writing

In the exported source directory, read repo docs first and treat them as claims to verify against
code; surface contradictions instead of silently picking one side. Inspect:

- Entry points: arguments, inputs, outputs, and artifact locations.
- Config resolution and shared configs across entry points.
- Remote or separate processes (workers, servers, devices) and their wire protocols.
- Real imports backing every dependency arrow you draw.

For parts outside the repository unavailable locally (submodules, external repos, remote services),
describe them from the repository's imports and calls and note that next to the snapshot line.

## 3. Map Structure

Write in the language the user reads, keeping identifiers, paths, and interface names unchanged. Drop
empty sections and adapt names to the repository (public modules for a library, processes for a
service). Show structure only — omit plans, proposals, run results, and change history.

0. **Title and snapshot line** from `target`.
1. **Overview**: one `flowchart LR` (`subgraph` per machine/process/deployable, entry points as
   nodes, artifacts on thin arrows, runtime links as `<==>`) plus a compact connection table (how
   started, who drives, request → reply).
2. **Entry points**: `Purpose | Runs on | Command | Inputs | Outputs`, defining path placeholders
   once below; note notable gaps (for example, no offline eval entry).
3. **File map**: annotated `text` trees per area, one line per file (`name`, at least two spaces,
   brief role; group minor siblings as `a.py · b.py`; omit tests, caches, generated files, and empty
   `__init__.py`). `check` parses names before the two-space gap as paths.
4. **Module interactions**: one diagram per flow (`flowchart` for pipelines, `sequenceDiagram` with
   `box`/`actor` for runtime loops, `flowchart TB` built from real imports for layering), followed by
   `Module | Inputs | Outputs` and (where applicable) wire-protocol `Request | Sender provides | Reply`
   tables. Put short shared conventions in unlabeled fences; reserve `text` fences for file trees.
5. **Branch comparison** (only when two branches matter): `Content | branch A | branch B`.
6. **Known couplings** (optional): `Interface | Current assumption | Location` — state facts only.

**Diagram layout**: quote labels in plain words rather than raw paths and keep edge labels to a few
words (move paths and detail to the table below); put artifacts on edges, merge minor siblings
(`a · b`), and note omissions in one line below. In `flowchart LR`, order edges left-to-right to
match wiring, use subgraph IDs as endpoints to cut edge crossings, and reserve dashed arrows (`-.->`)
for exceptions explained above the diagram. In `sequenceDiagram`, group participants per machine or
process in `box ... end` and use `loop` / `opt` for repetition and branches.

## 4. Verify and Hand Over

1. Validate the map and export its diagrams (pass the same `--rev` values given to `target`, mapped
   revision first):

   ```bash
   <skill-dir>/scripts/codebase-map check <map file> --repo . [--rev <rev>]... \
       --mermaid-json /tmp/codebase-map/mermaid.json
   ```

   `codebase-map check` enforces snapshot, repository-boundary, path-audit, and Mermaid syntax/edge
   limits. Fix all hard failures and real path misses (ignore expected noise: placeholders, branch,
   repo, or protocol names, untracked envs, external checkouts, and output dirs).
2. Render-check every diagram via [references/render-check.md](references/render-check.md). Simplify
   and re-render any diagram with tangled crossings, clipped labels, or misrendered text; if no
   browser is available, tell the user render-check was skipped.
3. Read the map as its reader: modules, file roles, start commands, and interactions should be
   answerable from diagrams and tables without reading prose. Confirm `git status --short` is clean,
   then hand over the map path, snapshot line, and anything not verified.
