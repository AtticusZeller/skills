# Issue Contract

An issue is where the human and the Owner converge before any file is edited: the human owns
intent, scope, and acceptance; the Owner owns implementation within those bounds. Write for a
senior engineer who has read the code — name a file, interface, or field only when a decision turns
on it.

## Layout

Write in the language the human reads; keep code, identifiers, paths, and commands intact. Keep
section order fixed so any agent finds the same field in the same place. Keep paragraphs short and
put each decision in its own bullet.

```markdown
## Background

<What is being built or fixed and why now.
For a bug (principle-fix-root-causes): reproduction steps, observed vs expected behavior, and root
cause with evidence.
For algorithm or research work: link docs/<topic>-spec.md instead of duplicating the spec.>

## Boundaries

- <Module that owns the change, with evidence.>
- <Contracts to preserve, environment splits, and explicit non-goals.>

## Task: <observable goal>

**Change**

- [ ] <Concrete change and why this approach over the obvious alternative>

**Verification**

1. [ ] <Check the Owner and Verifier can run> (L2)
2. [ ] <Runtime smoke or verify-<repo> check with pass criterion> (L3)
3. [ ] <Check only the human can run: exact command and pass criterion> (L5)

**Done**

- [ ] <Observable result someone else can confirm — never "implemented" or "tests pass">

## Open questions

- <Only what the repository cannot answer, each with options. Delete when empty.>
```

Multiple tasks use multiple `## Task:` sections.

Deliberately omitted from the issue body:

- **No workspace block.** `ship-issue` derives branch `issue-<N>` and worktree
  `~/worktrees/<repo>/issue-<N>` deterministically without editing the issue body.
- **No mandatory prevention table.** Turning repeated agent mistakes into repository checks belongs
  to `/correct`.

## Verification Layers (L1-L5)

Every `Verification` item ends with one layer tag from `(L1)` to `(L5)`. Stronger layers require
less memory and fewer manual checks.

| Layer | Stops a failure by | Typical evidence |
|---|---|---|
| L1 | Architecture: wrong code path cannot be expressed, single owner holds state | Structure, schema, or dependency boundary inspection |
| L2 | Static and automated checks: types, lint, banned-API rules, unit/integration tests | Command and observed pass/fail output |
| L3 | Runtime execution: smoke run, `verify-<repo>`, startup validation, process assertions | Real run output and pass criterion |
| L4 | Written rule or doc (only for judgment calls no tool can decide) | Exact rule text and file location |
| L5 | Human judgment or unreachable environment (real hardware, credentials, taste) | Exact command, pass criterion, and human-posted result |

## Issue Comment Markers

`scripts/issue-status.sh` inspects non-minimized issue comments in chronological order and reads the
first non-empty line of each comment. Use these exact markers:

- `[READY-FOR-CONFIRM]` — Coordinator drafted or updated the issue after a stop-the-line and
  requests human confirmation.
- `[CONFIRMED]` — Human explicitly confirmed the issue (either posted directly by the human, or
  posted by Coordinator quoting the human's confirmation and date).
- `[STOP-THE-LINE]` — Owner or Verifier hit a broken assumption, undefined contract, or wrong plan.
  Include what was assumed, observed evidence, options, and blocked items.

Quoted lines such as `> [CONFIRMED]` do not trigger state transitions because only the first
non-empty line is matched. After a `[STOP-THE-LINE]`, the issue stays blocked on `coordinator` until
a later `[READY-FOR-CONFIRM]` (moving to `human-confirm`) or `[CONFIRMED]` (unblocking `owner`) is
posted.

## Worked Task Example

```markdown
## Task: Serve arbitrary prompts without relying on precomputed embedding cache

Training sets `load_text_encoder: false` and `use_text_embed_cache: true`, relying on offline
dataset preprocessing. At serving time, robot clients pass live prompts, so
`LoadCachedTextEmbedding` raises `FileNotFoundError` and aborts the episode.

**Change**

- [ ] Derive a serving model config that enables `load_text_encoder` without modifying training YAML
- [ ] Derive a serving data config that omits `LoadCachedTextEmbedding` so live requests reach the
      encoder instead of failing in the transform chain
- [ ] Memoize `encode_prompt` per prompt inside the serving policy and pass `context` /
      `context_mask` to avoid re-running T5 on every action chunk
- [ ] Call `eval()` immediately after constructing the text encoder; otherwise dropout noise is
      cached on first prompt encoding and reused indefinitely

**Verification**

1. [ ] Inspect derived serving data config: `LoadCachedTextEmbedding` is absent from the transform
       chain (L1)
2. [ ] Run unit tests with a fake model covering full serving construction: uncached prompt succeeds,
       model is in eval mode, and `encode_prompt` call count stays 1 on repeat prompt and increments
       to 2 on prompt change (L2)
3. [ ] Run `verify-<repo>` serving smoke check with two live prompts and confirm zero errors (L3)
4. [ ] On real hardware, switch prompts mid-episode and observe smooth motion with zero control-loop
       timeout logs (L5)

**Done**

- [ ] Live prompts without precomputed cache files no longer raise `FileNotFoundError`
- [ ] Repeated prompts invoke `encode_prompt` once; switching prompts invokes it once more
- [ ] Test fails if the text encoder is left in training mode after construction
```

## Readiness Checklist

Run this before asking the human to confirm:

- [ ] Every named contract, interface, or layout is explicitly defined rather than left to guess.
- [ ] No decision is silently deferred ("decide during implementation"); either settle it from the
      code or put it under `## Open questions` with options.
- [ ] For a bug, `## Background` includes reproduction steps and a verified root cause with evidence.
- [ ] For algorithm or research work, `## Background` links `docs/<topic>-spec.md` instead of
      duplicating formulas or method specs.
- [ ] `## Boundaries` names the module that owns the change and what stays out of scope.
- [ ] Every `Verification` item has an `(L1)`–`(L5)` tag; every `(L5)` item names the exact command
      and pass criterion.
- [ ] Every `Done` item states an observable result rather than restating `Change` in past tense.
