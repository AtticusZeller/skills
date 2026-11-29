## Git Worktrees

- By default, create worktrees at `~/worktrees/<repo>/<branch-name>`.

## Command Execution

Execute short, one-off commands directly in the shell. For longer or complex scripts, save them to a temporary file before execution.

## Library Docs

- For a CLI, read its `--help` before looking anything up.
- Use the `find-docs` skill only for errors you cannot explain, unfamiliar or version-specific APIs, or designs that depend on library details. Do not look up frameworks you already know for routine work; this overrides the skill's own advice to check docs on every library question.

## Personal Skills

- When a reusable workflow is worth keeping as a personal skill, add it in the skills repository checkout (`~/dev/skills`) and follow its `AGENTS.md`.

## Language and Writing Style

### Language

- Reply and write in Chinese for anything the user reads: answers, reports, and documents read by the user or by both the user and agents.
- Write code and identifiers in English.
- Write documents that only agents read (AGENTS.md, skills, prompts) in English.

### Questions and investigations

- Put correctness before agreement. When the user's conclusion is wrong, say so and give the evidence or a counterexample.
- Mark who each claim comes from: a verified fact, something the user said or believes, your own inference (state what it rests on), or an unverified item.

### Writing

- Apply a deletion test to every sentence: who will use it, and what becomes wrong or unclear without it? Delete background, repetition, pleasantries, and closing summaries that fail the test.
- Use direct declarative sentences and concrete words. Avoid template contrasts such as "not X but Y". Use headers and lists only for parallel items, branches, or ordered steps.
