# Writing the Issue

A plan agreed quickly and vaguely produces more total work than one argued over for an hour,
because every ambiguity resurfaces later as a mid-implementation stop, a review finding, or a
rewrite.

The issue is not an explainer for someone who has not seen the code. It is where two people who
have both read it converge: before anything is edited, the human is clear on what the change is
really doing and the implementer is clear on exactly what to build. Responsibility divides there
too — the human owns intent, scope and acceptance; the implementer owns how it gets done.

Pitch it the way you would brief someone senior: not so coarse that they cannot judge it, not so
fine that the point is buried. Name a file, interface or field when the judgement turns on it; an
identifier that only proves you read the source is noise, and a page of them hides the two that
matter.

## Layout

Write in the language the human reads; keep identifiers, commands and paths as they are. The
section order is fixed so any agent finds the same thing in the same place. Keep paragraphs short
and put each decision in its own bullet so the human can answer item by item.

```markdown
## Background

<What is being built or fixed, and why now. For a bug: the reproduction, the observed and expected
behaviour, and the root cause with its evidence.>

## Boundaries

- <A contract that must be preserved, an environment split, a capability explicitly out of scope —
  each with the evidence that established it.>

## Approach and evidence

<The options considered, the evidence for the choice, which module owns the change, and which
layer (structure, types, lint, test) stops this class of error from returning. The provenance of
anything ported from elsewhere.>

## Open questions

- <Only what the repository cannot answer, each with its options. Delete the section when empty.>

## Task: <observable goal>

**Change**

- [ ] <what gets implemented or modified, and why this way rather than the obvious alternative>

**Verification**

1. [ ] <a check the implementer can actually run>
2. [ ] <human> <a check only the human can run: the command and the pass criterion>

**Done**

- [ ] <an observable result someone else could confirm>

## Workspace

<!-- workspace -->
- base: `main`
- start:
- branch:
- worktree:
<!-- /workspace -->
```

Several tasks are several `## Task:` sections. `Task = Change + Observable Evidence`: "implemented"
or "tests pass" are circular and cannot serve as `Done`; name the thing you would look at to
believe it.

The workspace block is read and written by `scripts/start-task.sh`. Fill `base`, and `branch` when
the name matters; leave `start` empty to branch from the current base, or pin a commit when the
task must start from a known state. The script fills the rest after it creates the worktree, and
the block then tells every later role where the work lives. Keep the HTML comment markers exactly
as shown; the heading above them may be in any language.

## A worked task

From a serving integration, showing the level of detail that survives review:

```markdown
## Task: 服务端接受任意 prompt 而不依赖预计算缓存

训练配置是 `load_text_encoder: false` + `use_text_embed_cache: true`，靠预计算脚本编码数据集里的
task；而服务时 prompt 由机体侧实时传入，`LoadCachedTextEmbedding` 查不到缓存会抛
`FileNotFoundError`，足以在 episode 中途打断控制。

**Change**

- [ ] 派生 serving 版模型配置加载文本编码器；YAML 不改，`load_text_encoder` 是构造参数而非架构开关
- [ ] 派生 serving 版数据配置使链中不含 `LoadCachedTextEmbedding`。**只做上一条的话请求仍会在
      transform 阶段抛错，编码器根本没机会被调用**
- [ ] policy 自己 `encode_prompt` 并按 prompt 记忆化，再传 `context`/`context_mask`；直接传
      `prompt` 会让每次 chunk 推理重跑一遍 T5
- [ ] 构造后立即 `eval()`。这是记忆化的前置条件而非优化：文本编码器含 dropout，而模型内部那句
      `eval()` 管不到在其之外调用的 `encode_prompt`，否则首次编码会带噪声被缓存并一直复用

**Verification**

1. [ ] 用假 model 走完整构建路径，在项目环境运行
2. [ ] <human> 真机上连续发送两个不同 prompt，控制不中断

**Done**

- [ ] 未预先缓存的 prompt 不再触发 `FileNotFoundError`
- [ ] prompt 不变时 `encode_prompt` 只被调用一次，换 prompt 后增加到两次
- [ ] 断言构建返回时模型已处于 eval 模式，锁住上述 dropout 前置条件
```

Note what the items carry beyond the action: why this way, what breaks if a step is skipped, and a
`Done` condition that fails loudly if the mechanism silently regresses.

## Is the issue ready

Run this before asking the human to confirm. Each sign below cost a mid-implementation stop when it
was missed:

- **A contract is named but never defined.** "对齐相机布局" without stating the layout means the
  first person to implement it has to invent one. If the value cannot be found in the code, that is
  a question for the human, not an assumption to make later.
- **A decision is deferred without being named.** "相机通道数在实现时一并定下" defers without
  saying who decides or on what evidence. Either settle it now or list it under `Open questions`
  with the options.
- **Imprecise verbs.** "自行组装 transform 链" hid the fact that a one-line config derivation would
  do. Vague verbs conceal how much work is involved and let two people read the same item
  differently.
- **`Done` restates `Change`.** If the acceptance condition is the change tense-shifted, nothing has
  been specified — ask what observation would distinguish a correct implementation from a plausible
  broken one.
- **Verification the implementer cannot run.** Fine to include, but mark it `<human>` with the
  command and pass criterion rather than leaving it as an untested claim.
- **No owner for the change.** If `Approach and evidence` does not say which module is responsible
  and which layer will stop the error from coming back, the fix is likely to land wherever the
  symptom showed up.

Prefer resolving these by reading the code. Ask the human only for what the repository cannot
answer.

## Staying inside the issue

**Working ahead of confirmation.** Drafting code "while we discuss" quietly turns an open question
into a fait accompli — the human is now reviewing an implementation rather than deciding a
direction. If code exists before confirmation, say so on the issue and treat it as a draft the
human may discard.

**Ticking without verifying.** Marking an item complete because the work feels done hides items
that were never finished. Re-read each item against the code before its box goes from `[ ]` to
`[x]`; an item whose evidence cannot be produced is not done.

**Answering a question the human did not ask.** When they ask how a conflict is resolved, resolve
that conflict — expanding into adjacent design spends the issue's budget on something nobody agreed
to. Propose the adjacent work as a separate issue instead.

## Corrections

When the issue turns out to be wrong, the finding goes into a comment first: what was assumed, what
the code or a run showed, the options, and which items it blocks. The body is edited only after the
human confirms, and the edit should match the confirmed comment. The comment thread keeps the
overturned conclusion and why; the body keeps only the current plan.
