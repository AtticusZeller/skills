## Background

<Goal and why now. For bugs: reproduction steps, observed vs expected behavior, and verified root cause with evidence. For algorithm/research work: link existing `docs/<topic>-spec.md` instead of duplicating specs.>

## Boundaries

- Owning module: `<path>` — <why this module owns the change>
- Preserve: <existing contracts and invariants>
- Out of scope: <explicit non-goals>

## Task: <observable goal>

**Change**

- [ ] <Concrete change and key design choice>

**Verification**

1. [ ] <Structural or boundary invariant check> (L1)
2. [ ] <Static check or automated test: exact behavior verified> (L2)
3. [ ] <Runtime smoke or repo verification command with pass criterion> (L3)
4. [ ] <Written rule or doc check, only if no tool can decide> (L4)
5. [ ] <Human-only check: exact command and pass criterion> (L5)

**Done**

- [ ] <Observable result someone else can verify — never "implemented" or "tests pass">

## Open questions

- <Only choices repo evidence cannot settle, with options. Delete when empty.>
