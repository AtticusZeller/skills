## Goal

- **Feature**: <What to accomplish and why now; link the upstream design RFC issue or `docs/<topic>-spec.md` instead of restating it.>
- **Bug**: <Reproduction steps, observed vs expected behavior, and verified root cause with evidence.>

## Boundaries

```text
<repo>/
├── <owning-module>/        # modify: <interface or behavior change>
│   └── <file-or-submodule> # add|edit: <role>
└── <other-module>/         # untouched / preserve: <boundary>
```

- Preserve: <existing contracts, invariants, submodule split, and config-injection boundaries>
- Out of scope: <explicit non-goals>

## Verification

- <Runtime scenario(s), expected metrics or visual evidence, and pass criteria; or `N/A — <reason>`>

## Task: <feature slice or bug fix goal>

- [ ] <Concrete implementation item> (`<module/file>`)

## Open questions

- <Only choices repo evidence cannot settle, with options. Delete when empty.>
