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

## What prevents this class of mistake

| Mistake class | Evidence | Stopped at | Why a stronger layer cannot |
|---|---|---|---|
| <one recurring or plausible mistake> | <commit, revert, issue, review finding, or reproduction> | <L1–L5 and the mechanism> | <for L2–L5: what rules out each stronger layer; "—" for L1> |

## Approach and evidence

<The options considered, the evidence for the choice, which module owns the change, and the
provenance of anything ported from elsewhere.>

## Open questions

- <Only what the repository cannot answer, each with its options. Delete the section when empty.>

## Task: <observable goal>

**Change**

- [ ] <what gets implemented or modified, and why this way rather than the obvious alternative>

**Verification**

1. [ ] <a check the implementer can actually run> (L2)
2. [ ] <a check only the human can run: the command and the pass criterion> (L5)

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

Headings may be translated with the rest of the issue; in a Chinese issue the prevention section
is `## 这类错误由什么来防止`.

## Layers

Every row of the prevention table and every `Verification` item names one layer. L1 is the
highest and strongest layer, L5 the weakest; the stronger the layer, the less anyone has to
remember.

| Layer | Stops a mistake by | Typical evidence |
|---|---|---|
| L1 architecture | making it impossible: the code path does not exist, one owner holds the data, the interface cannot express the wrong call | the structure itself; a dependency contract that encodes it |
| L2 types, lint, tests | a check that fails before merge: type checker, linter or banned-API rule, import contract, unit or integration test | the failing check on a reintroduced mistake, then passing |
| L3 runtime | running the system: smoke run, `verify-<repo>` skill, startup validation, assertion in the running process | the run's output and pass criterion |
| L4 rules, docs | a written rule an agent or person must follow | the rule's text and where it lives |
| L5 human | a person judging or observing what no tool reaches: real hardware, credentials, taste | the human's posted result |

## What prevents this class of mistake

This section is the output of the coordinator's architecture check, and the issue is not ready
while it is missing or empty.

- List the mistake classes this change is about: for a bug, the class the bug belongs to; for a
  feature, the ways it is most likely to break. Prefer classes that already happened — find them
  in git history, reverts, earlier issues and review findings — and cite them. A plausible class
  without history needs a reproduction or a concrete failure scenario instead.
- For each class, try the layers from L1 down and stop at the first one that works. The `Why a
  stronger layer cannot` column records what ruled out each stronger layer; "too much work" is a
  reason the human has to accept, not one to assume.
- Use L4 only for judgment calls that nothing can check. A rule written where a check could exist
  is a check not yet built.
- Each row is implemented by a `Change` item and proven by a `Verification` item tagged with the
  same layer.

The workspace block is read and written by `scripts/start-task.sh`. Fill `base`, and `branch` when
the name matters; leave `start` empty to branch from the current base, or pin a commit when the
task must start from a known state. The script fills the rest after it creates the worktree, and
the block then tells every later role where the work lives. Keep the HTML comment markers exactly
as shown; the heading above them may be in any language.

## A worked task

From a serving integration, showing the level of detail that survives review. The prevention table
comes first; each row reappears as a `Change` item and a `Verification` item with the same layer:

```markdown
## 这类错误由什么来防止

| 错误类别 | 证据 | 由哪一层拦住 | 为什么更高的层做不到 |
|---|---|---|---|
| 服务路径沿用训练期的缓存 transform | 复现：未预先缓存的 prompt 在 transform 阶段抛 `FileNotFoundError`，episode 中途中断 | L1：serving 数据配置由派生得到，链中没有 `LoadCachedTextEmbedding`，服务路径不再查缓存 | — |
| 带 dropout 噪声的编码被记忆化并一直复用 | 复现：构造后不调 `eval()`，同一 prompt 两次编码结果不同 | L2：测试断言构建返回时模型处于 eval 模式 | L1：训练需要 dropout，`encode_prompt` 又在模型自己的 `eval()` 之外调用，结构上排除不了 train 模式 |
| 每次 chunk 推理都重跑文本编码 | 复现：直接传 `prompt` 时每个 chunk 调用一次 T5 | L2：测试统计 `encode_prompt` 的调用次数 | L1：policy 必须接受任意 prompt；类型表达不了"同一输入只算一次" |
| 换 prompt 后的首次编码阻塞控制回路 | 失败场景：episode 中途换 prompt，首次 `encode_prompt` 在控制回路内同步执行；耗时超过一个控制周期时机械臂停顿，控制频率日志出现超时 | L5：人在真机上中途换 prompt，观察控制不停顿、日志无超时 | L1：首次编码必须在新 prompt 到达后执行，结构上去不掉；L2：耗时取决于真机 GPU 和负载，假 model 的单测测不出；L3：agent 接触不到真机和机体侧进程，smoke 走不到这条路径；L4：没有一条照做就能避免超时的规则 |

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

1. [ ] 打印派生后的 serving 数据配置，链中没有 `LoadCachedTextEmbedding`（L1）
2. [ ] 用假 model 走完整构建路径，在项目环境运行：未缓存的 prompt 不抛错，eval 模式和调用次数的断言通过（L2）
3. [ ] 真机上 episode 中途连续发送两个不同 prompt，控制不停顿，控制频率日志无超时（L5）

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
- **The prevention section is missing or empty.** The issue is not ready. Every row needs evidence,
  a layer with its mechanism, and — below L1 — the reason each stronger layer cannot work. A row at
  L4 needs to say why no check can decide it.
- **A row without a matching check.** Every prevention row has a `Change` item that builds the
  mechanism and a `Verification` item tagged with the same layer. A row whose only verification
  sits at a weaker layer than the row names has not been designed yet.
- **An untagged `Verification` item.** Each item ends with its layer, `(L1)` to `(L5)`. An item
  the implementer cannot run is `(L5)` and gives the command and the pass criterion rather than
  leaving an untested claim.
- **No owner for the change.** If `Approach and evidence` does not say which module is responsible,
  the fix is likely to land wherever the symptom showed up.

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
