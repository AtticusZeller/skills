---
name: remote-machines
description: Registry and operating rules for remote machines reached over SSH (training servers, inference servers, robot clients, lab and personal hosts). Use whenever a task involves SSH, a remote machine or server, running/monitoring jobs remotely, syncing code to a remote host, checking remote GPUs/disks, or names any alias registered under ~/.config/remote-machines/machines/ or defined in ~/.ssh/config.
---

# Remote Machines

Each remote machine is an object: static facts live in a YAML registry, dynamic state is probed
on demand, and frequent or risky operations go through `scripts/remote`. Nothing is installed on
the remote side; everything runs locally over SSH.

- Registry: `~/.config/remote-machines/machines/<alias>.yaml` (override with
  `REMOTE_MACHINES_DIR`). Schema, inheritance, and static-only rules:
  [references/schema.md](references/schema.md).
- `~/.ssh/config` stays the source of truth for addresses, users, ports, keys, and jumps. Never
  copy those into YAML. Naming, connection reuse, and hang recovery:
  [references/ssh-config.md](references/ssh-config.md).
- `scripts/remote` needs only `uv` locally (PyYAML is resolved by `uv run --script`).

## Workflow

When adding a machine, name its `Host` alias as the Naming section of
[references/ssh-config.md](references/ssh-config.md) says, then configure public-key login with
`ssh-copy-id`. If the user has already installed the key, do not repeat it. Never store passwords
in SSH configuration or the registry.

1. **Read the registry first.** Read `<alias>.yaml` (plus `_defaults.yaml` and `extends`) before
   opening any SSH session. Do not explore the host to rediscover what the registry already says.
2. **Probe for live state.** `scripts/remote probe <alias> [gpu|disk|jobs|git|load]` gives free
   GPUs, disk use of registered paths, tmux jobs (yours vs others), repo status, and load in one
   read-only SSH round trip.
3. **Operate through `scripts/remote`.** Prefer `run`, `job`, and `git` over hand-built SSH
   strings; use bare `ssh -T -o BatchMode=yes -o ConnectTimeout=15 <alias> '<cmd>'` for the long
   tail. Search remote code with `ssh <alias> rg ...` when the registry says `rg` exists.
4. **Keep the registry current.** When you find new static facts (an env, path, tool, or rule),
   edit `<alias>.yaml` (or `_<group>.yaml`) and tell the user what changed. Follow the static-only
   boundary in [references/schema.md](references/schema.md).
5. **`risk: high` machines** (robot clients): ask the user before any state-changing action —
   motion commands, starting or restarting services, config edits, anything in `confirm_ops`.
   Read-only inspection needs no confirmation.
6. **Shared machines** (`shared: true`): install nothing, change no global config, never touch
   other people's processes, sessions, or files, and follow `shared_rules`.

## Commands

| Command | Use |
| --- | --- |
| `scripts/remote run <alias> [--repo R [--task T]] [--env E]... -- <cmd>` | Foreground command. `--repo` cds into R; with `--task T` into your copy `<work_root>/R/T`. `--env` repeats and activates in order. |
| `scripts/remote job start <alias> <name> [--repo R [--task T]] [--env E]... -- <cmd>` | Background tmux job `<name>` with `remain-on-exit`, output tee'd to `<dirs.logs>/<name>.log`, tagged `@owner`. Requires `tmux`. |
| `scripts/remote job logs\|ls\|stop ...` | `logs <alias> <name> [-n N] [--follow]`, `ls <alias> [--all]`, `stop <alias> <name> [--rm-log]`. `ls` and `stop` act on your own (`@owner`) sessions only. |
| `scripts/remote git clone <alias> --repo R --task T` | Own work copy via `git clone --shared` (borrows the shared repo's objects read-only); origin is repointed to the shared repo's upstream URL. |
| `scripts/remote git push <alias> --repo R [--task T] [--branch B] [--checkout]` | Ship local commits (not uncommitted edits) to `refs/remotes/laptop/B` in your copy; `--checkout` fast-forwards B there. |
| `scripts/remote probe <alias> [sections...]` | Live state, read-only. |
| `scripts/remote bootstrap [alias...] [--force]` | Draft registry YAML from ssh config plus one read-only probe; never overwrites. |

Every subcommand accepts `--dry-run` (either before or after the subcommand) to print the exact
SSH command. Job and task names are plain names (letters, digits, `.`, `_`, `-`); the job name is
the tmux session name, so use the task name.

## Code on shared machines

Shared checkouts (`repos.<name>.shared: true`) belong to other people's work: run from them, but
never edit, switch branches, pull, push, or write configs in them. To run another branch or your
own change, use your own copy at `<work_root>/<repo>/<task>`. `work_root` defaults to
`~/worktrees/<owner>`, so copies of people sharing one account do not collide; the registry
overrides it where the home filesystem is small, and an override must also be a directory only
you use. Name the task after the branch, with `/` replaced by `-` (`feat/x` becomes `feat-x`).

1. Commit locally (no need to push to GitHub yet).
2. `scripts/remote git clone <alias> --repo R --task T` once. It copies with `git clone --shared`;
   do not use `git worktree add` in the shared repo, which writes into its `.git`.
3. `scripts/remote git push <alias> --repo R --task T --checkout`, then run with
   `scripts/remote run` or `scripts/remote job start` using `--repo R --task T`.
4. Push to GitHub only after the change has been verified on the machine.

Shared envs often install the shared checkout as an editable package, and then its code loads
silently instead of yours. List the repo's source dirs in `repos.<name>.pythonpath` (for example
`[src]`); `run` and `job start` with `--task` then put them, inside your copy, first on
`PYTHONPATH`. When a repo has no `pythonpath` yet, find its source dirs, add them to the registry,
and tell the user. Before trusting a result, check that `<package>.__file__` points into your copy.
Commit on a shared host with `git -c user.name=... -c user.email=...`; never change its git config.

If `--checkout` refuses because you rewrote local history, the old commits are still on the
remote branch; ask the user before resetting that branch to `laptop/B`. Edit non-git files
locally and `rsync` them; avoid heredoc/`sed` rewrites of large remote files.

## Remote hygiene

- On `history_off: true` machines, `scripts/remote` disables shell history automatically; add
  `unset HISTFILE; set +o history` yourself in any interactive or tmux shell you open there.
- Do not leave probe scripts, command transcripts, or ad-hoc logs on remote machines. Job logs
  under `dirs.logs` are task output; remove them with `scripts/remote job stop --rm-log` when
  they are not needed. Never touch SSH or platform audit logs.
- Unreachable host: check `network`/`reach` in its YAML (Wi-Fi, campus network, jump host) before
  retrying, and do not retry more than once.
