---
name: codebase-map
description: Generate a temporary visual map of a git repository under /tmp - overview diagram, entry-point table, annotated file trees, module interaction diagrams, and module inputs/outputs - pinned to one commit and never committed. Use when the user wants the whole map of a codebase to read or keep open (代码库地图, 梳理代码结构, 画模块关系, 入口在哪); for a single "how does X work" question use /how instead.
disable-model-invocation: true
---

# Codebase Map

Generate a temporary visual map of a git repository under `/tmp`, pinned to one commit and never
committed; regenerate when the code moves on.

- `/how`: how one subsystem or path works, answered in chat.
- `/why`: design rationale from commits and PRs.
- `/codebase-map`: full repository map (entry points, file trees, module interactions).

## 1. Pin the Snapshot

```bash
<skill-dir>/scripts/codebase-map target --repo . [--rev <ref>]
```

Run from the repo (`<skill-dir>` holds this file). `target` exports that commit's blobs (default
`HEAD`), initializes the map from `assets/map.template.md` when absent without overwriting an
existing file, and prints the map path, exported source dir, and snapshot line. Read only from
the exported source dir, never the working tree; treat unexported submodules as external parts.
For two branches, run `target --rev` for each, map the first, and read the second from its export.

## 2. Inspect and Fill the Template

In the exported source dir, verify repo docs against code and surface contradictions instead of
picking one side silently. Inspect entry points, configs, separate processes and wire protocols,
and real imports behind every arrow. Infer unavailable external parts (submodules, external repos,
remote services) from imports and calls, and note that next to the snapshot line.

Fill the generated skeleton in the user's language (keep identifiers, paths, and interface names
unchanged). Drop empty optional sections, adapt headings to the repo, and show current structure
only (no plans, proposals, run results, or history).

- Diagrams show relationships (max 25 flowchart edges; keep `~`, backticks, `*`, and raw `<`/`>`
  other than `<br/>` out of labels); paths and details go in tables.
- Use `text` fences only for file trees (`name`, >=2 spaces, role) and unlabeled fences for short notes.

## 3. Verify and Hand Over

1. Validate the map and export Mermaid blocks (same `--rev` values as `target`, mapped rev first):

   ```bash
   <skill-dir>/scripts/codebase-map check <map file> --repo . [--rev <rev>]... \
       --mermaid-json /tmp/codebase-map/mermaid.json
   ```

   Fix hard failures (repo boundary, snapshot commit, Mermaid syntax/edge limits) and real path
   misses; ignore expected noise (placeholders, branch/repo/protocol names, untracked envs,
   external checkouts, output dirs).
2. Run `render-html` and inspect every diagram per [references/render-check.md](references/render-check.md);
   simplify defective diagrams, or tell the user if no browser was available. Confirm `git status --short`
   is clean, then hand over the map path, snapshot line, and anything unverified.
