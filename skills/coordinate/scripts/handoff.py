#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import os
import re
import shlex
import subprocess
import sys
import tempfile
from pathlib import Path

from context import COORDINATE_ROOT, context_blocks, die, worker_sources

SHA40_RE = re.compile(r"^[0-9a-fA-F]{40}$")
ISSUE_REF_RE = re.compile(r"(?:#|/issues/)[1-9][0-9]*\b")
PR_REF_RE = re.compile(r"/pull/[0-9]+\b|(?<![\w./-])PR\s*#[0-9]+\b", re.IGNORECASE)
ISSUE_FREE_PR_RE = re.compile(
    r"[\w.-]+/[\w.-]+ \(PR #[1-9][0-9]*\)|https://github\.com/[\w.-]+/[\w.-]+/pull/[1-9][0-9]*/?",
    re.IGNORECASE,
)
EXECUTION_RE = re.compile(
    r"^(independent|rebase-carry-forward|not-applicable|blocked)(?:\s*\((.+)\))?$"
)
CRITERIA_STATUS_CHOICES = ("all-met", "unmet-fix", "unmet-needs-human")
RECOMMENDATION_CHOICES = ("OPEN-ISSUE", "NO-ISSUE", "NEED-DECISION")
DELIVERY_STATUS_CHOICES = ("READY-FOR-PR", "READY-FOR-REVERIFY", "BLOCKED")
VERDICT_CHOICES = ("PASS", "PASS+NOTES", "FAIL")
EXECUTION_CHOICES = ("independent", "rebase-carry-forward", "not-applicable (<reason>)", "blocked (<reason>)")
DEFAULT_PLAN_WORKTREE = "read-only (no implementation worktree yet)"
DEFAULT_VERIFY_RUN_CLUES = (
    "Verifier decides independently after auditing the issue, diff, and Owner artifacts."
)
DISPATCH_ROLES: dict[str, dict[str, tuple[str, ...]]] = {
    "issue-delivery": {
        "plan-issue": ("goal", "constraints"),
        "ship-issue": ("deltas",),
        "verify-pr": ("run", "audit"),
    },
    "issue-free": {role: ("goal", "constraints") for role in ("owner", "verifier", "verify-pr")},
    "refactoring": {
        "scout": ("contract",),
        "owner": ("contract",),
        "verifier": ("contract",),
    },
    "design-first": {
        "rfc-reviewer": (),
    },
}
DISPATCH_EXCLUSIVE_OPTIONS = sorted({opt for roles in DISPATCH_ROLES.values() for opts in roles.values() for opt in opts})
SCRIPT_PATH = Path(__file__).resolve()


def read_value(raw: str | None, field: str, required: bool = True, default: str = "") -> str:
    if raw is None:
        if required:
            die(f"missing required option: --{field}")
        return default
    if raw.startswith("@") and len(raw) > 1:
        path = Path(raw[1:])
        if not path.is_file():
            die(f"--{field}: file not found: {path}")
        value = path.read_text(encoding="utf-8").strip()
    else:
        value = raw.strip()
    if required and not value:
        die(f"--{field} must be non-empty")
    return value or default


def require_sha40(raw: str | None, field: str) -> str:
    value = read_value(raw, field, required=True)
    if not SHA40_RE.match(value):
        die(f"--{field} must be a 40-char hex SHA, got: {value!r}")
    return value.lower()


def validate_execution(raw: str, verdict: str, rebase_of: str | None) -> tuple[str, str | None]:
    match = EXECUTION_RE.match(raw)
    if not match:
        die(
            f"--execution must be independent, rebase-carry-forward, "
            f"not-applicable (<reason>), or blocked (<reason>); got: {raw!r}"
        )
    mode = match.group(1)
    reason = (match.group(2) or "").strip()
    if mode in ("not-applicable", "blocked") and not reason:
        die(f"--execution '{mode}' requires a non-empty reason in parentheses")
    if mode in ("independent", "rebase-carry-forward") and reason:
        die(f"--execution '{mode}' does not take a parenthetical reason")
    if mode == "blocked" and verdict in ("PASS", "PASS+NOTES"):
        die(f"cannot issue verdict {verdict!r} when --execution is 'blocked'")
    resolved_rebase: str | None = None
    if mode == "rebase-carry-forward":
        if not rebase_of:
            die("--execution 'rebase-carry-forward' requires --rebase-of <40-hex>")
        resolved_rebase = require_sha40(rebase_of, "rebase-of")
    elif rebase_of:
        resolved_rebase = require_sha40(rebase_of, "rebase-of")
    return raw, resolved_rebase


def format_field(label: str, value: str) -> str:
    if "\n" not in value:
        return f"- {label}: {value}"
    indented = "\n".join(f"  {line}" if line else "" for line in value.splitlines())
    return f"- {label}:\n{indented}"


def reply_template(playbook: str, role: str) -> str | None:
    if playbook == "issue-free" and role != "verify-pr":
        return None
    base = f"python3 {shlex.quote(str(SCRIPT_PATH))}"
    if role == "plan-issue":
        return (
            f"{base} plan-receipt --recommendation '{'|'.join(RECOMMENDATION_CHOICES)}' "
            "--facts '…' --unknowns '…' --options '…' --decisions '…'"
        )
    if role in ("ship-issue", "owner"):
        details = (
            "--summary 'change only' --runtime-evidence 'separate artifacts or none'"
            if role == "ship-issue" else "--structure '…' --pin '…' --legacy-deleted '…' --equivalence '…' --reader-load '…' --reverted '…'"
        )
        return (
            f"{base} delivery-receipt --playbook {playbook} --status '{'|'.join(DELIVERY_STATUS_CHOICES)}' "
            f"--branch '…' --head-sha '40-hex' --checks 'job, result, artifact' {details} --risks 'gaps only'"
        )
    if role in ("verify-pr", "verifier"):
        audit = (
            f"--criteria-status '{'|'.join(CRITERIA_STATUS_CHOICES)}' --layered-audit '…' --runs '…' --owner-artifacts '…'"
            if role == "verify-pr" else "--pin-audit '…' --legacy-audit '…' --reader-load-verdict '…'"
        )
        return (
            f"{base} verification-receipt --playbook {playbook} --verdict '{'|'.join(VERDICT_CHOICES)}' "
            f"--head-sha '40-hex' --patch-id '40-hex' --gates '…' --execution '{'|'.join(EXECUTION_CHOICES)}' "
            f"{audit} --visuals '…' --gaps '…' --findings '…' --decision '…'"
        )
    return None


def render_dispatch(args: argparse.Namespace) -> tuple[str, str, str, str | None]:
    playbook = args.playbook
    role = read_value(args.role, "role")
    if role not in DISPATCH_ROLES[playbook]:
        die(f"--role for {playbook} must be one of {sorted(DISPATCH_ROLES[playbook])}, got: {role!r}")
    allowed = DISPATCH_ROLES[playbook][role]
    invalid = [
        f"--{opt}"
        for opt in DISPATCH_EXCLUSIVE_OPTIONS
        if getattr(args, opt) is not None and opt not in allowed
    ]
    if invalid:
        usable = "/".join([*(f"--{opt}" for opt in allowed), "--overrides"])
        die(
            f"{', '.join(invalid)} not allowed for {playbook}/{role}; "
            f"use {usable} (and shared --evidence)"
        )

    target = read_value(args.target, "target")
    base = read_value(args.base, "base")
    if args.resume and (args.start or args.send):
        die("--resume is for rendering only; --send --to dispatch:<id> already resumes")
    continuing = args.resume or (args.send and args.to and args.to.startswith("dispatch:"))

    if role == "plan-issue":
        default = "unchanged (read-only)" if continuing else DEFAULT_PLAN_WORKTREE
        worktree = read_value(args.worktree, "worktree", required=False, default=default)
    else:
        worktree = read_value(args.worktree, "worktree")

    if playbook in ("issue-delivery", "issue-free") and re.search(r"(?:#|/issues/)0[0-9]*\b", target):
        die("invalid reference number. Use --playbook issue-free for work without a GitHub Issue")
    if playbook == "issue-free":
        if role == "verify-pr":
            if not ISSUE_FREE_PR_RE.fullmatch(target):
                die("issue-free/verify-pr requires 'org/repo (PR #14)' or a GitHub PR URL")
        elif ISSUE_REF_RE.search(target) or PR_REF_RE.search(target):
            die("issue-free owner/verifier takes a repository or revision. Use verify-pr for PR review")
    if playbook == "issue-delivery" and role in ("ship-issue", "verify-pr"):
        primary_target = PR_REF_RE.sub("", target.split("(", 1)[0])
        if not ISSUE_REF_RE.search(primary_target):
            die(
                f"--target for issue-delivery/{role} must include an issue reference "
                f"before any parenthetical PR suffix (e.g. owner/repo#123), got: {target!r}"
            )

    lines = [
        format_field("Playbook", playbook),
        format_field("Role", role),
        format_field("Target", target),
        format_field("Base / Worktree", f"{base} | {worktree}"),
    ]

    def field(option: str, label: str, *, required: bool = False) -> None:
        raw = getattr(args, option)
        if continuing and raw is None:
            return
        value = read_value(raw, option, required=required, default="None.")
        lines.append(format_field(label, value))

    if args.evidence is not None or role == "plan-issue":
        field("evidence", "Evidence")

    if playbook == "issue-free":
        field("goal", "Goal and acceptance", required=True)
        field("constraints", "Constraints")
        field("overrides", "Overrides")
    elif playbook == "design-first":
        playbook_path = COORDINATE_ROOT / "playbooks/design-first.md"
        lines.append(format_field("Review instructions", str(playbook_path)))
        if args.overrides:
            field("overrides", "Overrides")
    elif playbook == "refactoring":
        field("contract", "Pinned Contract & Target Shape", required=True)
        field("overrides", "Out of Scope / Overrides")
    elif role == "verify-pr":
        if not continuing or args.overrides or args.run or args.audit:
            extra = read_value(args.overrides, "overrides", required=False)
            lines.append(f"- Overrides: {extra}" if extra else "- Overrides:")
        if not continuing or args.run:
            run = read_value(args.run, "run", required=False, default=DEFAULT_VERIFY_RUN_CLUES)
            lines.append(f"  - Run Clues: {run}")
        if not continuing or args.audit:
            audit = read_value(args.audit, "audit", required=False, default="None.")
            lines.append(f"  - Audit: {audit}")
    else:
        if role == "plan-issue":
            field("goal", "Goal", required=True)
            field("constraints", "Constraints")
        else:
            field("deltas", "Scope Deltas")
        field("overrides", "Overrides")

    files = worker_sources(playbook, role)
    if not continuing or args.reply:
        kickoff = "Follow the worker contract and assigned role. Use attached skills only for applicable steps. Resolve links from each source."
        lines.extend("\n" + block for block in context_blocks(files, role))
        reply = reply_template(playbook, role)
        if reply:
            lines.append(format_field("Reply", reply))
    else:
        kickoff = "Continue within scope. Load missing or changed instructions before work: " + ", ".join(map(str, files))

    subject = args.subject or f"[dispatch] {playbook}/{role} {target}"
    return "\n".join([kickoff, *lines]) + "\n", subject, "dispatch", None


def render_plan_receipt(args: argparse.Namespace) -> tuple[str, str, str, str | None]:
    recommendation = args.recommendation
    facts = read_value(args.facts, "facts")
    unknowns = read_value(args.unknowns, "unknowns")
    options = read_value(args.options, "options")
    decisions = read_value(args.decisions, "decisions")
    need_issue_fields = recommendation == "OPEN-ISSUE"
    draft = read_value(args.draft, "draft", required=need_issue_fields, default="N/A")
    if need_issue_fields and args.acceptance is None and re.search(
        r"(?m)^## Verification[ \t]*\r?\n(?:[ \t]*\r?\n)*[ \t]*[^\s#]", draft
    ):
        acceptance = "See Issue Draft § Verification"
    else:
        acceptance = read_value(args.acceptance, "acceptance", required=need_issue_fields, default="N/A")

    lines = [
        format_field("Recommendation", recommendation),
        format_field("Verified Facts", facts),
        format_field("Unknowns / Gaps", unknowns),
        format_field("Options & Trade-offs", options),
        format_field("Acceptance Criteria", acceptance),
        format_field("Open Decisions", decisions),
        format_field("Issue Draft", draft),
    ]
    subject = args.subject or f"[plan:{recommendation}]"
    return "\n".join(lines) + "\n", subject, "worker_done", "succeeded"


def receipt_fields(args: argparse.Namespace, lines: list[str], fields: dict[str, str]) -> None:
    if args.since is not None:
        lines.append(format_field("Changes since", require_sha40(args.since, "since")))
    for option, label in fields.items():
        value = getattr(args, option)
        if value is not None or not args.since:
            lines.append(format_field(label, read_value(value, option.replace("_", "-"))))


def render_delivery_receipt(args: argparse.Namespace) -> tuple[str, str, str, str | None]:
    playbook = args.playbook
    status = args.status
    branch = read_value(args.branch, "branch")
    head_sha = require_sha40(args.head_sha, "head-sha")
    checks = read_value(args.checks, "checks")
    risks = read_value(args.risks, "risks")

    lines = [
        format_field("Status", status),
        format_field("Branch / Head SHA", f"{branch} (`{head_sha}`)"),
    ]
    if args.runtime_in_checks:
        if playbook != "issue-delivery":
            die("--runtime-in-checks requires issue-delivery")
        args.runtime_evidence = "See Checks Run"
    if playbook == "issue-delivery":
        lines.append(format_field("Summary of Changes", read_value(args.summary, "summary")))
        lines.append(format_field("Checks Run", checks))
        receipt_fields(args, lines, {"runtime_evidence": "Runtime Evidence"})
    else:
        lines.append(format_field("Structure Changed", read_value(args.structure, "structure")))
        receipt_fields(args, lines, {"pin": "Behavior Pin", "legacy_deleted": "Legacy APIs Deleted"})
        lines.append(format_field("Equivalence Proof", read_value(args.equivalence, "equivalence")))
        lines.append(format_field("Reader-Load Delta", read_value(args.reader_load, "reader-load")))
        lines.append(format_field("Checks Run", checks))
        lines.append(format_field("Reverted / Split Out", read_value(args.reverted, "reverted")))
    lines.append(format_field("Risks / Not Proven", risks))

    subject = args.subject or f"[delivery] {branch} {status}"
    outcome = "failed" if status == "BLOCKED" else "succeeded"
    return "\n".join(lines) + "\n", subject, "worker_done", outcome


def render_verification_receipt(args: argparse.Namespace) -> tuple[str, str, str, str | None]:
    playbook = args.playbook
    verdict = args.verdict
    head_sha = require_sha40(args.head_sha, "head-sha")
    patch_id = require_sha40(args.patch_id, "patch-id")
    gates = read_value(args.gates, "gates")
    execution_raw = read_value(args.execution, "execution")
    execution, rebase_of = validate_execution(execution_raw, verdict, args.rebase_of)
    gaps = read_value(args.gaps, "gaps")
    findings = read_value(args.findings, "findings")
    decision = read_value(args.decision, "decision")

    criteria_status = args.criteria_status
    if criteria_status is None:
        if playbook != "refactoring":
            die(f"missing required option: --criteria-status (required for {playbook})")
        criteria_status = "all-met"

    if criteria_status != "all-met" and verdict in ("PASS", "PASS+NOTES"):
        die(
            f"cannot issue verdict {verdict!r} when --criteria-status is {criteria_status!r}; "
            "use FAIL for fixable gaps or escalate via stop-the-line for contract changes"
        )

    sha_line = f"`{head_sha}` | `{patch_id}`"
    if rebase_of:
        sha_line += f" (rebase_of: `{rebase_of}`)"

    lines = [
        format_field("Verdict", f"[VERDICT: {verdict}]"),
        format_field("Head SHA / Patch ID", sha_line),
        format_field("Gates", gates),
        format_field("Execution", execution),
    ]
    if playbook != "refactoring":
        lines.append(format_field("Acceptance Criteria", criteria_status))
        receipt_fields(args, lines, {
            "layered_audit": "Layered Audit (Arch / Tests / Rules / Summary)",
            "owner_artifacts": "Audited Owner artifacts",
            "visuals": "Visuals",
        })
        lines.append(format_field("Independent runs", read_value(args.runs, "runs")))
    else:
        lines.append(format_field("Pin & Equivalence Audit", read_value(args.pin_audit, "pin-audit")))
        receipt_fields(args, lines, {"legacy_audit": "Legacy Cleanup & Scope Audit", "visuals": "Visuals"})
        lines.append(format_field("Reader-Load Verdict", read_value(args.reader_load_verdict, "reader-load-verdict")))

    lines.extend(
        [
            format_field("Not Covered (Gaps)", gaps),
            format_field("Findings", findings),
            format_field("Human Decision", decision),
        ]
    )

    subject = args.subject or f"[verdict:{verdict}] {head_sha[:7]}"
    outcome = "failed" if verdict == "FAIL" else "succeeded"
    return "\n".join(lines) + "\n", subject, "worker_done", outcome


def render_stop_the_line(args: argparse.Namespace) -> tuple[str, str, str, str | None]:
    blocked = read_value(args.blocked, "blocked")
    evidence = read_value(args.evidence, "evidence")
    options = read_value(args.options, "options")
    need = read_value(args.need, "need")
    lines = [
        "[STOP-THE-LINE]",
        format_field("Blocked", blocked),
        format_field("Evidence", evidence),
        format_field("Options", options),
        format_field("Need", need),
    ]
    short_blocked = blocked.splitlines()[0][:60]
    subject = args.subject or f"[STOP-THE-LINE] {short_blocked}"
    return "\n".join(lines) + "\n", subject, "escalation", None


def resolve_orca_cli() -> str:
    if os.environ.get("ORCA_CLI_COMMAND"):
        return os.environ["ORCA_CLI_COMMAND"]
    if os.environ.get("ORCA_DEV_REPO_ROOT"):
        return "orca-dev"
    if sys.platform.startswith("linux") and not (
        os.environ.get("ORCA_TERMINAL_HANDLE") or os.environ.get("ORCA_PANE_KEY")
    ):
        return "orca-ide"
    return "orca"


def add_common_output_args(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--subject", help="Override canonical Orca --subject")
    parser.add_argument("--out", help="Write rendered Markdown body to this file")
    parser.add_argument(
        "--json", action="store_true",
        help="Render JSON or return a compact transport receipt. For raw Orca output use '-- --json --full' instead.",
    )
    parser.add_argument("--send", action="store_true", help="Send via Orca orchestration send")
    parser.add_argument("--dry-run", action="store_true", help="With --start or --send, print command only")
    parser.add_argument("--to", help="With --send, Orca recipient (e.g. dispatch:<id>)")
    parser.add_argument("--task-id", help="With --send, Orca --task-id")
    parser.add_argument("--dispatch-id", help="With --send, Orca --dispatch-id")
    parser.add_argument("--run-id", help="With --send, Orca --run")
    parser.add_argument("--interrupt", action="store_true", help="With --send, pass --interrupt")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="handoff.py",
        description=(
            "Validate, render, and optionally send or start structured coordinate handoffs. "
            "Body fields such as --evidence accept @path to embed file contents. "
            "Pass extra Orca flags after '--' when using --start or --send."
        ),
    )
    sub = parser.add_subparsers(dest="command", required=True)

    roles = "\n".join(
        f"  {playbook}: {', '.join(sorted(names))}" for playbook, names in DISPATCH_ROLES.items()
    )
    p_disp = sub.add_parser(
        "dispatch",
        help="Render Coordinator -> Worker Dispatch Brief",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        description=f"Playbooks and roles:\n{roles}",
        epilog=(
            "Continue: --send --to dispatch:<id> (omit unchanged optional brief fields)\n"
            "Start locally: --start [--agent <id>] [--model <id>] [--effort <level>]\n"
            "Use an installed Orca ID (e.g. antigravity for AgY, pi or codex). Flags after --\n"
            "go to Orca; --worktree before -- only describes the checkout in the brief.\n"
            "Use --evidence @file to embed selected facts. Without --start/--send, render only."
        ),
    )
    p_disp.add_argument("--playbook", required=True, choices=DISPATCH_ROLES)
    p_disp.add_argument("--role", required=True)
    p_disp.add_argument("--agent", action="append", help="Installed Orca agent ID for --start (default: runtime selection)")
    p_disp.add_argument("--model", action="append", help="Model ID for --start (default: chosen agent's default)")
    p_disp.add_argument("--effort", action="append", help="Reasoning level for --start (default: high where supported)")
    p_disp.add_argument(
        "--target", required=True, help="For verify-pr: 'org/repo#12, #13 (PR #14)' or issue-free 'org/repo (PR #14)'"
    )
    p_disp.add_argument("--base", required=True)
    p_disp.add_argument("--worktree", help="Required except for issue-delivery/plan-issue")
    p_disp.add_argument("--goal", help="For read-only investigation use issue-delivery/plan-issue. Required on plan-issue or issue-free kickoff")
    p_disp.add_argument("--constraints", help="Constraints, non-goals, and auth scope for plan-issue or issue-free")
    p_disp.add_argument(
        "--evidence", help="Selected checks only: scope, inputs, revision, environment, executor, state, artifact"
    )
    p_disp.add_argument("--deltas", help="Scope changes since the plan receipt for ship-issue resume")
    p_disp.add_argument("--run", help="Optional verification clues for issue-delivery/verify-pr")
    p_disp.add_argument("--audit", help="Owner runtime head_sha and artifact paths for issue-delivery/verify-pr")
    p_disp.add_argument("--contract", help="Required on refactoring kickoff; omit if unchanged on continuation")
    p_disp.add_argument("--overrides", help="Extra constraints or out-of-scope notes")
    p_disp.add_argument("--resume", action="store_true", help="Render a continuation without Orca")
    p_disp.add_argument("--reply", action="store_true", help="Reattach required instructions and the reply template on role change or context loss")
    p_disp.add_argument("--start", action="store_true", help="Start worker via Orca orchestration worker-start")
    add_common_output_args(p_disp)

    p_plan = sub.add_parser("plan-receipt", help="Render Owner -> Coordinator Pre-Issue Plan Receipt")
    p_plan.add_argument("--recommendation", required=True, choices=list(RECOMMENDATION_CHOICES))
    p_plan.add_argument("--facts", required=True)
    p_plan.add_argument("--unknowns", required=True)
    p_plan.add_argument("--options", required=True)
    p_plan.add_argument("--decisions", required=True)
    p_plan.add_argument("--acceptance", help="For OPEN-ISSUE, defaults to the draft’s populated ## Verification section")
    p_plan.add_argument("--draft", help="Required when --recommendation is OPEN-ISSUE")
    add_common_output_args(p_plan)

    p_deliv = sub.add_parser("delivery-receipt", help="Render Owner -> Coordinator Receipt")
    p_deliv.add_argument("--playbook", required=True, choices=["issue-delivery", "refactoring"])
    p_deliv.add_argument("--status", required=True, choices=DELIVERY_STATUS_CHOICES)
    p_deliv.add_argument("--branch", required=True)
    p_deliv.add_argument("--head-sha", required=True)
    p_deliv.add_argument("--checks", required=True)
    p_deliv.add_argument("--risks", required=True)
    p_deliv.add_argument("--summary", help="Required for issue-delivery")
    runtime = p_deliv.add_mutually_exclusive_group()
    runtime.add_argument("--runtime-evidence", help="Runtime artifacts or explicit absence for issue-delivery")
    runtime.add_argument("--runtime-in-checks", action="store_true", help="Cite this receipt's Checks Run as runtime evidence")
    p_deliv.add_argument("--structure", help="Required for refactoring")
    p_deliv.add_argument("--pin", help="Required on full receipts for refactoring")
    p_deliv.add_argument("--legacy-deleted", help="Required on full receipts for refactoring")
    p_deliv.add_argument("--equivalence", help="Required for refactoring")
    p_deliv.add_argument("--reader-load", help="Required for refactoring")
    p_deliv.add_argument("--reverted", help="Required for refactoring")
    p_deliv.add_argument("--since", metavar="SHA", help="Prior receipt head. Omit unchanged runtime evidence or refactoring pin and cleanup")
    add_common_output_args(p_deliv)

    p_ver = sub.add_parser(
        "verification-receipt", help="Render Verifier -> Coordinator Verification Receipt"
    )
    p_ver.add_argument("--playbook", required=True, choices=["issue-delivery", "issue-free", "refactoring"])
    p_ver.add_argument("--verdict", required=True, choices=VERDICT_CHOICES)
    p_ver.add_argument("--head-sha", required=True)
    p_ver.add_argument("--patch-id", required=True)
    p_ver.add_argument("--rebase-of", help="Required when --execution is rebase-carry-forward")
    p_ver.add_argument("--gates", required=True)
    p_ver.add_argument("--execution", required=True, help=" | ".join(EXECUTION_CHOICES))
    p_ver.add_argument(
        "--criteria-status",
        choices=list(CRITERIA_STATUS_CHOICES),
        help="Required for issue-delivery and issue-free PRs; blocks PASS/PASS+NOTES when unmet",
    )
    p_ver.add_argument("--visuals", help="Required on full receipts")
    p_ver.add_argument("--gaps", required=True)
    p_ver.add_argument("--findings", required=True)
    p_ver.add_argument("--decision", required=True)
    p_ver.add_argument("--layered-audit", help="Required on full receipts for issue-delivery and issue-free PRs")
    p_ver.add_argument("--runs", help="Required for issue-delivery and issue-free PRs")
    p_ver.add_argument("--owner-artifacts", help="Required on full receipts for issue-delivery and issue-free PRs")
    p_ver.add_argument("--pin-audit", help="Required for refactoring")
    p_ver.add_argument("--legacy-audit", help="Required on full receipts for refactoring")
    p_ver.add_argument("--reader-load-verdict", help="Required for refactoring")
    p_ver.add_argument("--since", metavar="SHA", help="Prior receipt head. Omit unchanged visuals, layered audit, Owner artifacts or legacy audit")
    add_common_output_args(p_ver)

    p_stop = sub.add_parser("stop-the-line", help="Render Worker -> Coordinator [STOP-THE-LINE]")
    p_stop.add_argument("--blocked", required=True)
    p_stop.add_argument("--evidence", required=True)
    p_stop.add_argument("--options", required=True)
    p_stop.add_argument("--need", required=True)
    add_common_output_args(p_stop)

    p_relay = sub.add_parser("check-relay", help="Validate a Human Decision Relay Markdown file")
    p_relay.add_argument("--local", action="store_true", help="Allow local-only delivery relays without a [VERDICT: ...] header")
    p_relay.add_argument("file", help="Path to the rendered decision relay Markdown file")

    return parser


def check_relay(path_str: str, *, local_only: bool = False) -> int:
    if not path_str.strip():
        die("relay file path cannot be empty")
    path = Path(path_str)
    if not path.is_file():
        die(f"relay file not found: {path}")
    lines = path.read_text(encoding="utf-8").splitlines()
    errors: list[str] = []
    non_empty = [l.strip() for l in lines if l.strip()]
    if not non_empty:
        errors.append("relay file is empty")
    elif not local_only and not any(re.search(r"\[VERDICT:\s*(?:PASS\+NOTES|PASS|FAIL)\]", l) for l in non_empty[:3]):
        errors.append(
            "missing [VERDICT: PASS|PASS+NOTES|FAIL] in header (first 3 non-empty lines); "
            "pass --local for local-only delivery without a verdict"
        )
    in_fence = False
    fence_char = ""
    fence_len = 0
    in_mermaid = False
    mermaid_start = 0
    mermaid_lines: list[str] = []
    mermaid_blocks: list[tuple[int, list[str]]] = []
    bullet_count = 0
    cjk_re = re.compile(r"[\u4e00-\u9fff]")
    link_re = re.compile(r"\[([^\]]+)\]\([^)]+\)")
    inline_code_re = re.compile(r"(`+)(?!`)(.+?)(?<!`)\1(?!`)")
    verify_label = re.compile(r"^(?:verification|验证|独立验证|实测|怎么试的|怎么测的|测试)\b", re.IGNORECASE)
    noise_rules = [
        (re.compile(r"(?i)(?<![A-Za-z0-9])\d[\d,]*\s*(?:bytes?(?![A-Za-z0-9])|字节)"), "raw byte count"),
        (
            re.compile(
                r"(?i)(?<![A-Za-z0-9])\d+\s+(?:(?:unit|integration|regression|e2e|smoke)\s+)?"
                r"(?:tests?|test\s+cases?|cases?|specs?|checks?|assertions?)\s+passed(?![A-Za-z0-9])"
            ),
            "raw test pass count",
        ),
        (
            re.compile(
                r"(?i)(?<!HTTP\s)(?<!status\s)(?<!code\s)(?<!error\s)(?<![A-Za-z0-9])\d+\s+passed"
                r"(?![A-Za-z0-9]|\s+(?:through|to|into|as|down|back|along|by|over|on|from|out|up|off|around|the|an?|its|their|our|this|that)\b|\s+in\s+(?!\d))"
            ),
            "raw test pass count",
        ),
        (
            re.compile(
                r"(?<![A-Za-z0-9])\d+\s*(?:个|条|项|组)?\s*"
                r"(?:(?:单元|集成|回归|端到端)?测试(?:用例)?|用例|单测)\s*(?:全部|均|都)?\s*通过"
            ),
            "raw test pass count",
        ),
        (re.compile(r"(?i)(?<![A-Za-z0-9])exit(?:\s+code)?\s*[=:]?\s*0(?![A-Za-z0-9])"), "raw exit 0 status"),
    ]
    html_layout_re = re.compile(
        r"(?i)</?(?:p|br|ul|ol|li|strong|em|b|i|div|span|table|tr|td|th|h[1-6]|details|summary)(?:\s[^>]*)?/?>"
    )
    bullet_start_re = re.compile(r"^\s*-\s+")
    block_break_re = re.compile(
        r"^(?:#{1,6}\s+|\s*(?:---+|\*\*\*+|___+)\s*$|\s*>|\s*\||\s*(?:[-*+]|\d+\.)\s+|\*\*[^*]+\*\*\s*[:：])"
    )
    mermaid_skip_kw = {"subgraph", "end", "direction", "style", "classdef", "class", "click", "linkstyle"}
    mermaid_shapes = (
        ("[[", "]]"), ("([", "])"), ("[(", ")]"), ("[/", "/]"), ("[\\", "\\]"),
        ("(((", ")))"), ("((", "))"), ("{{", "}}"), ("[", "]"), ("(", ")"), ("{", "}"),
    )

    def has_unquoted_mermaid_node(line: str) -> bool:
        s = line.split("%%", 1)[0].strip()
        if not s:
            return False
        if s.split(None, 1)[0].lower() in ("classdef", "style", "linkstyle", "click", "direction", "class", "end"):
            return False
        i, n = 0, len(s)
        while i < n:
            ch = s[i]
            if ch == '"':
                i += 1
                while i < n:
                    if s[i] == "\\" and i + 1 < n:
                        i += 2
                        continue
                    if s[i] == '"':
                        i += 1
                        break
                    i += 1
                continue
            if ch.isalnum() or ch in "_-":
                start = i
                while i < n and (s[i].isalnum() or s[i] in "_-"):
                    i += 1
                if s[start:i].lower() in mermaid_skip_kw:
                    continue
                matched = next(((op, cl) for op, cl in mermaid_shapes if s.startswith(op, i)), None)
                if not matched:
                    continue
                op, cl = matched
                i += len(op)
                while i < n and s[i].isspace():
                    i += 1
                if i >= n or s[i] != '"':
                    return True
                i += 1
                closed_quote = False
                while i < n:
                    if s[i] == "\\" and i + 1 < n:
                        i += 2
                        continue
                    if s[i] == '"':
                        i += 1
                        closed_quote = True
                        break
                    i += 1
                if not closed_quote:
                    return True
                while i < n and s[i].isspace():
                    i += 1
                if not s.startswith(cl, i):
                    return True
                i += len(cl)
                continue
            i += 1
        return False

    def join_wrapped(chunks: list[str]) -> str:
        out = chunks[0]
        for nxt in chunks[1:]:
            part = nxt.strip()
            if out and part and cjk_re.search(out[-1]) and cjk_re.search(part[0]):
                out += part
            elif part:
                out += " " + part
        return out

    def check_noise(lineno: int, text: str) -> None:
        plain = re.sub(r"[`*_]", "", text)
        for pat, desc in noise_rules:
            if pat.search(plain):
                errors.append(f"line {lineno}: forbidden {desc}")
        if html_layout_re.search(inline_code_re.sub(" ", text)):
            errors.append(f"line {lineno}: forbidden raw HTML layout tag")

    active_bullet_line: int | None = None
    active_bullet_chunks: list[str] = []

    def flush_bullet() -> None:
        nonlocal active_bullet_line, active_bullet_chunks
        if active_bullet_line is None:
            return
        lineno = active_bullet_line
        joined = join_wrapped(active_bullet_chunks)
        active_bullet_line = None
        active_bullet_chunks = []
        check_noise(lineno, joined)
        body = re.sub(r"^\s*-\s+", "", joined)
        is_verify = False
        m = re.match(r"^\*\*([^*]{1,30}?)\s*[:：]\*\*\s*(.+)$", body) or re.match(
            r"^\*\*([^*]{1,30}?)\*\*\s*[:：]\s*(.+)$", body
        )
        if m:
            is_verify = bool(verify_label.search(m.group(1).strip()))
            body = m.group(2)
        else:
            m2 = re.match(r"^([A-Za-z\u4e00-\u9fff][A-Za-z0-9\u4e00-\u9fff /_-]{0,20})\s*[:：]\s*(.+)$", body)
            if m2 and verify_label.search(m2.group(1).strip()):
                is_verify = True
                body = m2.group(2)
        body = re.sub(r"[`*_]", "", link_re.sub(r"\1", body)).strip()
        if not body:
            return
        if cjk_re.search(body):
            limit = 75 if is_verify else 80
            if len(body) > limit:
                kind = "verification" if is_verify else "summary"
                errors.append(f"line {lineno}: {kind} bullet too long ({len(body)} > {limit} chars)")
        else:
            words = len(body.split())
            limit = 35 if is_verify else 40
            if words > limit:
                kind = "verification" if is_verify else "summary"
                errors.append(f"line {lineno}: {kind} bullet too long ({words} > {limit} words)")

    for lineno, raw in enumerate(lines, start=1):
        fm = re.match(r"^[ \t]*(`{3,}|~{3,})(.*)$", raw)
        if fm:
            flush_bullet()
            marker, info = fm.group(1), fm.group(2).strip().lower()
            if not in_fence:
                in_fence, fence_char, fence_len = True, marker[0], len(marker)
                if info == "mermaid":
                    in_mermaid, mermaid_start, mermaid_lines = True, lineno, []
            elif marker[0] == fence_char and len(marker) >= fence_len and not info:
                if in_mermaid:
                    mermaid_blocks.append((mermaid_start, mermaid_lines))
                    in_mermaid = False
                in_fence = False
            continue
        if in_fence:
            if in_mermaid:
                mermaid_lines.append(raw)
            continue
        if not raw.strip():
            flush_bullet()
            continue
        if bullet_start_re.match(raw):
            flush_bullet()
            bullet_count += 1
            active_bullet_line = lineno
            active_bullet_chunks = [raw.rstrip()]
            continue
        if active_bullet_line is not None:
            if block_break_re.match(raw):
                flush_bullet()
            else:
                active_bullet_chunks.append(raw.strip())
                continue
        check_noise(lineno, raw)
    flush_bullet()

    if in_fence:
        errors.append("unterminated fenced code block")
    if bullet_count == 0:
        errors.append("relay must contain at least one topic or summary bullet")
    if len(mermaid_blocks) > 1:
        errors.append(f"at most one mermaid diagram allowed (found {len(mermaid_blocks)})")
    mtype_re = re.compile(
        r"^(?:flowchart|graph|sequenceDiagram|stateDiagram-v2|stateDiagram|classDiagram|erDiagram|xychart-beta)(?:\s|$)"
    )
    mermaid_html_re = re.compile(r"(?i)</?(?:p|br|ul|ol|li|strong|em|b|i|div|span|table|tr|td|th|h[1-6])\b")
    for start_line, mlines in mermaid_blocks:
        m_non_empty = [l.strip() for l in mlines if l.strip()]
        if not m_non_empty:
            errors.append(f"line {start_line}: empty mermaid block")
            continue
        if not mtype_re.match(m_non_empty[0]):
            errors.append(f"line {start_line}: unsupported mermaid diagram type: {m_non_empty[0]!r}")
        is_graph = m_non_empty[0].split()[0] in ("flowchart", "graph")
        for offset, mraw in enumerate(mlines, start=1):
            if mermaid_html_re.search(mraw):
                errors.append(f"line {start_line + offset}: HTML tag inside mermaid block")
            if is_graph and has_unquoted_mermaid_node(mraw):
                errors.append(f"line {start_line + offset}: quote mermaid node labels")
    if errors:
        for err in errors:
            print(f"[FAIL] {err}", file=sys.stderr)
        return 1
    print(f"[OK] decision relay check passed: {path}")
    return 0

def delivery_status(proc: subprocess.CompletedProcess, args: argparse.Namespace) -> dict:
    unknown = {"delivery": "unknown"}
    try:
        response = json.loads(proc.stdout)
    except (ValueError, RecursionError):
        return unknown
    if not isinstance(response, dict):
        return unknown
    if proc.returncode:
        error = response.get("error")
        if response.get("ok") is not False or not isinstance(error, dict):
            return unknown
        code = error.get("code")
        if error.get("message"):
            print(error["message"], file=sys.stderr)
        data = error.get("data")
        rejected = code in ("dispatch_inactive", "consumer_fenced", "no_active_sender_terminal", "runtime_access_denied")
        return {
            "delivery": "failed" if rejected else "unknown", "error": code,
            "request_id": data.get("orchestrationRequestId") if isinstance(data, dict) else None,
        }
    result = response.get("result")
    if response.get("ok") is not True or not isinstance(result, dict):
        return unknown
    keys = {"messageId": "message_id", "dispatchId": "dispatch_id", "taskId": "task_id",
            "runId": "run_id", "delivery": "continuation", "followUpOf": "follow_up_of"}
    ids = {label: result[k] for k, label in keys.items()
           if isinstance(result.get(k), str) and result[k].strip()}
    if "dispatch_id" in ids and args.send:
        if (ids.get("continuation") not in ("follow_up", "reopened", "started_fresh")
                or not ids.get("run_id") or (args.run_id and ids["run_id"] != args.run_id)
                or args.to != "dispatch:" + ids.get("follow_up_of", "")):
            return unknown
    elif ("message_id" if args.send else "dispatch_id") not in ids:
        return unknown
    warnings = response.get("warnings") or result.get("warnings")
    if warnings:
        ids["warnings"] = warnings
    return {"delivery": "accepted", **ids}


def catalog(orca: str, command: str, flags: list[str], field: str) -> list[dict]:
    try:
        proc = subprocess.run([orca, "agent", command, *flags, "--json"], check=False, capture_output=True, text=True)
    except OSError as err:
        die(f"cannot query Orca agent {command}: {err}")
    if proc.returncode:
        die(f"Orca agent {command} failed: {proc.stderr.strip() or proc.stdout.strip()}")
    try:
        data = json.loads(proc.stdout)
        entries = data["result"][field] if data["ok"] is True else None
        if not isinstance(entries, list) or not all(
            isinstance(row, dict) and isinstance(row.get("id"), str) and row["id"] for row in entries
        ):
            raise ValueError
    except (ValueError, KeyError, TypeError):
        die(f"invalid Orca agent {command} catalog")
    return entries


def select_entry(entries: list[dict], requested: str | None, flag: str, default_key: str) -> dict:
    if requested is None:
        matches = [row for row in entries if row.get(default_key) is True]
    else:
        matches = [row for row in entries if row["id"] == requested]
    if len(matches) != 1:
        choices = ", ".join(row["id"] for row in entries)
        die(f"cannot resolve --{flag} {requested or '(default)'}. Available: {choices or 'none'}")
    return matches[0]


def start_flags(orca: str, args: argparse.Namespace, extra: list[str]) -> list[str]:
    native = argparse.ArgumentParser(prog="handoff.py dispatch --start --", add_help=False, allow_abbrev=False)
    for name in ("agent", "model", "effort", "environment", "worktree", "terminal", "on", "spec", "spec-file", "task"):
        native.add_argument(f"--{name}", action="append")
    options, rest = native.parse_known_args(extra)
    values = {}
    for key, raw in vars(options).items():
        supplied = list(raw or [])
        if key in ("agent", "model", "effort"):
            supplied.extend(getattr(args, key) or [])
        if len(supplied) > 1 or (supplied and not supplied[0].strip()):
            die(f"specify --{key.replace('_', '-')} once with a non-empty value")
        values[key] = supplied[0] if supplied else None
    if values["task"] or values["spec"] or values["spec_file"]:
        die("handoff.py supplies the worker spec")
    agent, model, effort = (values[k] for k in ("agent", "model", "effort"))
    if values["terminal"]:
        if agent or model or effort:
            die("--terminal cannot be combined with --agent, --model or --effort")
        return extra
    if values["on"]:
        if args.agent or args.model or args.effort or not agent or (effort and not model):
            die("for --on pass the target's --agent and any --model/--effort after --")
        return extra
    placement = ["--environment", values["environment"] or "local"]
    checkout = values["worktree"] or "current"
    target = [*placement, "--worktree", checkout]
    lookup = placement if checkout in ("new-child", "new-top-level") else target
    installed = catalog(orca, "installed", lookup, "agents")
    agent_id = select_entry(installed, agent, "agent", "default")["id"]
    models = catalog(orca, "models", [*lookup, "--agent", agent_id], "models")
    if not models and model is None and effort is None:
        return [*target, "--agent", agent_id, *rest]
    choice = select_entry(models, model, "model", "isDefault")
    levels = choice.get("efforts", [])
    if not isinstance(levels, list) or not all(isinstance(item, dict) and isinstance(item.get("value"), str) for item in levels):
        die("invalid Orca effort catalog")
    supported = [item["value"] for item in levels]
    if effort and effort not in supported:
        die(f"unsupported --effort {effort} for {choice['id']}. Available: {', '.join(supported) or 'none'}")
    if effort is None and "high" in supported:
        effort = "high"
    flags = [*target, "--agent", agent_id]
    if model or effort:
        flags.extend(["--model", choice["id"]])
    if effort:
        flags.extend(["--effort", effort])
    return [*flags, *rest]


def main(argv: list[str]) -> int:
    if "--" in argv:
        idx = argv.index("--")
        parsed_argv, extra_orca = argv[:idx], argv[idx + 1 :]
    else:
        parsed_argv, extra_orca = argv, []

    args = build_parser().parse_args(parsed_argv)
    if args.command == "check-relay":
        if extra_orca:
            die("check-relay does not accept Orca passthrough flags")
        return check_relay(args.file, local_only=args.local)
    start_worker = bool(getattr(args, "start", False))
    if start_worker and args.send:
        die("--start and --send are mutually exclusive")
    if args.command == "dispatch" and not start_worker and any(x is not None for x in (args.agent, args.model, args.effort)):
        die("--agent, --model and --effort require --start")
    orca_mode = start_worker or args.send
    if extra_orca and not orca_mode:
        die("extra Orca flags after '--' require --start or --send")
    if args.json and "--full" in extra_orca:
        die("--json conflicts with Orca --full. For raw output use '-- --json --full' instead.")
    if args.dry_run and not orca_mode:
        die("--dry-run requires --start or --send")
    if (args.to or args.task_id or args.dispatch_id or args.run_id or args.interrupt) and not args.send:
        die("--to/--task-id/--dispatch-id/--run-id/--interrupt require --send")

    renderers = {
        "dispatch": render_dispatch,
        "plan-receipt": render_plan_receipt,
        "delivery-receipt": render_delivery_receipt,
        "verification-receipt": render_verification_receipt,
        "stop-the-line": render_stop_the_line,
    }
    body, subject, orca_type, outcome = renderers[args.command](args)

    if orca_mode:
        orca_cli = resolve_orca_cli()
        if start_worker:
            extra_orca = start_flags(orca_cli, args, extra_orca)

    out_path: Path | None = None
    if args.out and not (orca_mode and args.dry_run):
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(body, encoding="utf-8")

    if orca_mode:
        if args.dry_run:
            file_arg = args.out or ("<temp-spec-file>" if start_worker else "<temp-body-file>")
        else:
            if out_path is None:
                prefix = "coordinate-spec-" if start_worker else "coordinate-handoff-"
                fd, tmp_name = tempfile.mkstemp(prefix=prefix, suffix=".md")
                os.close(fd)
                out_path = Path(tmp_name)
                out_path.write_text(body, encoding="utf-8")
            file_arg = str(out_path)

        if start_worker:
            cmd = [orca_cli, "orchestration", "worker-start", "--spec-file", file_arg, *extra_orca]
        else:
            cmd = [
                orca_cli,
                "orchestration",
                "send",
                "--subject",
                subject,
                "--type",
                orca_type,
                "--body-file",
                file_arg,
            ]
            if outcome:
                cmd.extend(["--outcome", outcome])
            if args.to:
                cmd.extend(["--to", args.to])
            if args.task_id:
                cmd.extend(["--task-id", args.task_id])
            if args.dispatch_id:
                cmd.extend(["--dispatch-id", args.dispatch_id])
            if args.run_id:
                cmd.extend(["--run", args.run_id])
            if args.interrupt:
                cmd.append("--interrupt")
            cmd.extend(extra_orca)

        if args.json and "--json" not in extra_orca:
            cmd.append("--json")
        if args.dry_run:
            print(" ".join(shlex.quote(part) for part in cmd))
            return 0

        try:
            proc = subprocess.run(cmd, stdout=subprocess.PIPE if args.json else None, check=False)
        except OSError as exc:
            if args.json:
                print(json.dumps({"delivery": "failed", "exit_code": 127, "body_file": file_arg, "error": str(exc)}))
            die(f"{exc}; file preserved at {file_arg}", 127)
        if args.json:
            status = delivery_status(proc, args)
            print(json.dumps(dict(status, exit_code=proc.returncode, body_file=file_arg), ensure_ascii=False))
            return proc.returncode or int(status["delivery"] != "accepted")
        if proc.returncode != 0:
            action = "worker-start" if start_worker else "send"
            print(
                f"[ERROR] Orca {action} failed (rc={proc.returncode}); file preserved at {out_path}",
                file=sys.stderr,
            )
        return proc.returncode

    if args.json:
        print(
            json.dumps(
                {
                    "subject": subject,
                    "type": orca_type,
                    "outcome": outcome,
                    "body_file": str(out_path) if out_path else None,
                    "body": body,
                },
                ensure_ascii=False,
            )
        )
    elif out_path is not None:
        print(f"subject={subject}")
        print(f"type={orca_type}")
        if outcome:
            print(f"outcome={outcome}")
        print(f"body_file={out_path}")
    else:
        sys.stdout.write(body)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
