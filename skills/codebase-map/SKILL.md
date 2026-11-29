---
name: codebase-map
description: Generate a temporary visual map of a git repository under /tmp - overview diagram, entry-point table, annotated file trees, module interaction diagrams, and module inputs/outputs - pinned to one commit and never committed. Use when the user wants the whole map of a codebase to read or keep open (代码库地图, 梳理代码结构, 画模块关系, 入口在哪); for a single "how does X work" question use /how instead.
disable-model-invocation: true
---

# Codebase Map

A codebase map lets a reader build a mental model of a repository before deciding anything about it:
what runs where, which file does what, and how the pieces talk. Diagrams, annotated file trees, and
tables carry the content; prose explains only what a picture cannot, such as why a connection runs one
way or a constraint that is not visible in code.

The map is a snapshot of one commit. It is written to `/tmp/codebase-map/<repo>-<commit>.md`, names
that commit on its first lines, and is never written into the repository or kept in sync with the code.
When the code moves on, generate a new map. If the user wants to keep a copy, write it to a path outside
the repository that they choose.

Choose by the question:

- `/how` answers one question about how something works, in the conversation.
- `/why` answers why something is the way it is.
- This skill produces the complete map: every entry point, the file tree, and the interaction diagrams.

## Pin the Snapshot

Run from the repository; `<skill-dir>` is the directory that holds this file. The default revision is
`HEAD`; pass `--rev <ref>` to map a branch, tag, or commit.

```bash
<skill-dir>/scripts/codebase-map target --repo . [--rev <ref>]
```

It resolves the revision to its commit and writes that commit's blobs byte for byte to a source
directory, with no export or checkout attributes applied. It refuses an `--out-dir` inside the
repository (exit 2). It prints three lines: the map file, the exported source directory, and the
snapshot line. Write the map to the map file and put the snapshot line directly under the title,
unchanged. The script needs only `uv`.

Read code only from the exported source directory, never from the working tree: the checkout may be on
another branch or carry uncommitted changes, and the map must describe the commit its snapshot line
names. Submodules are not exported; map them as parts outside the repository. When two branches matter,
run `target --rev` for each, map the first, read the other from its own export, and compare them in the
branch comparison section.

## Read Before Writing

1. In the exported source directory, read the README, `AGENTS.md` or `CLAUDE.md`, and the
   repository's own docs, then the code:
   - each entry point's arguments, what it reads, what it writes, and where its artifacts go;
   - the config system: which config files exist, what resolves them, which entries share them;
   - processes that run elsewhere, such as workers, servers, devices, or other machines, and the
     protocol between them;
   - the actual imports, for every dependency arrow you will draw.
2. Treat the docs as claims to verify against code. Surface contradictions to the user instead of
   silently picking one side.
3. Find the parts that live outside the repository: submodules, forks cloned during setup, other
   repositories, services on other machines. When they are not available locally, describe them from
   the imports and calls the repository makes into them, and say so next to the snapshot line.

## Map Structure

Write in the language the user reads and keep identifiers, paths, and interface names unchanged. Use
this order. Drop a section that has nothing to show, and rename parts to fit the repository: a library
has public modules where a service has processes.

0. **Title and snapshot line** from `target`.
1. **Overview**: one mermaid `flowchart LR`. Use a `subgraph` per machine, process, or deployable,
   entry points as nodes, artifacts such as datasets, builds, or checkpoints as labels on thin arrows,
   and runtime connections as thick arrows (`<==>`). Follow it with a small table of connection types:
   how each is started, who drives each step, request → reply.
2. **Entry points**: one table, Purpose | Runs on | Command | Inputs | Outputs. Commands use
   placeholders such as `<config>`; define path placeholders once below the table. Note missing
   capabilities briefly, for example that no offline evaluation entry exists.
3. **File map**: annotated trees in `text` blocks, one per area, such as entries and configs, the core
   package, and each side that runs elsewhere. Give each file one line: its name, at least two spaces,
   then its responsibility in a few words. Put minor siblings on one shared line as `a.py · b.py`. Leave
   out tests, caches, generated files, function lists, and `__init__.py` files that define no public
   interface. `check` reads the names before the two-space gap as paths.
4. **Module interactions**: one diagram per flow, then input/output tables.
   - Build, training, or data pipeline: a `flowchart` from inputs and config to the produced artifact.
   - Each runtime loop, such as a request path, a job loop, or a device loop: a `sequenceDiagram` with
     a `box` per machine or process, `actor` for humans, and messages that name the data being moved.
   - Layering: a `flowchart TB` with one subgraph per layer, arrows meaning "imports", built from the
     real imports.
   - Input/output tables, Module | Inputs | Outputs, for the modules that appear in the diagrams.
   - A protocol table, Request | Sender provides | Reply, wherever processes talk over a wire protocol.
   Short shared conventions, such as a data layout or a transform chain, may sit in a small fenced
   block without a language tag beside the diagram that uses them; `text` blocks are for file trees.
5. **Branch comparison**: only when two branches matter, as Content | branch A | branch B.
6. **Known couplings**: optional, as Interface | Current assumption | Location, for interfaces that
   still carry one implementation's or one deployment's assumptions. State facts; leave decisions to
   the user.

Keep out plans, proposals, method rules, run results, and change history; the map shows structure only.

## Mermaid Conventions

These keep diagrams rendering the same in GitHub, Obsidian, and IDE previews.

- Quote every label: `A["text"]` for nodes, `-- "text" -->` for edges. Use `<br/>` for line breaks.
- Do not put `<` or `>` inside labels. Write `YAML under configs` rather than a placeholder path.
- Keep raw paths and characters Mermaid may read as Markdown (`~`, `*`, `_`, backticks) out of labels.
  Name the node in words, such as `global skills`, and give the path in the table under the diagram.
- Keep edge labels to a few words; long ones are clipped. Move detail to the table under the diagram.
- Draw artifacts as edge labels rather than nodes, and merge small modules into one node (`a · b`).
  Keep a graph under roughly 25 edges, and name what was omitted in one line below it.
- Edge direction decides placement: in `flowchart LR` the source sits left of the target. Write
  `A <==> B` with `A` on the side you want it, and order machines the way they are wired. A `subgraph`
  id can be an edge endpoint, which replaces one edge per member with a single edge.
- Use dashed arrows (`-.->`) for the exceptions a reader should notice, such as reverse dependencies,
  and say what the dashes mean above the diagram.
- In a `sequenceDiagram`, wrap each machine's participants in `box <machine>` ... `end`, and use
  `loop` and `opt` for repetition and conditions.

## Verify Before Handing Over

1. Check the map and extract its diagrams:

   ```bash
   <skill-dir>/scripts/codebase-map check <map file> --repo . [--rev <rev>]... \
       --mermaid-json /tmp/codebase-map/mermaid.json
   ```

   Pass the same `--rev` values given to `target`, the mapped one first. It fails when the map lies
   inside the repository or when its snapshot line does not name the commit of the first `--rev`
   (default `HEAD`). It then lists file-tree entries and backtick paths that match no file or directory
   tracked at any given revision; a relative path passes when some tracked path ends with it. Fix real
   misses. Expected noise: placeholders, branch, repository, and protocol names, untracked
   environments, external checkouts, and output directories. Treat its warnings as defects: a `~` in a
   diagram, or no diagram found.
2. Render every diagram and look at it, following
   [references/render-check.md](references/render-check.md). A diagram is not finished while it has
   tangled crossing edges, clipped edge labels, or a node or edge label whose rendered text differs from
   the source: simplify it and render again. If no browser is available, tell the user the diagrams
   were not render-checked.
3. Read the map as its reader would. Each of these should be answerable from a diagram or table
   without reading paragraphs: which modules exist, which file does what, what each is responsible
   for, how to start each part, and how the parts interact.
4. Confirm `git status --short` in the repository shows nothing the map run created.

Hand over the map's path and the snapshot line, and name anything not verified.
