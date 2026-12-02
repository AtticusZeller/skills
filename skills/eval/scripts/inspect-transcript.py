#!/usr/bin/env -S uv run --script --quiet
# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""Audit an agent execution transcript across Antigravity, Claude Code, Codex, and Pi."""

from __future__ import annotations

import argparse
import json
import re
import shlex
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

READ_TOOLS = {"read_file", "view_file", "read", "Read", "open_file", "fs_read"}
CMD_TOOLS = {
    "run_command",
    "Bash",
    "bash",
    "shell_command",
    "exec_command",
    "shell",
    "local_shell",
    "exec",
}
SHELL_WRAPPERS = {"bash", "sh", "zsh", "dash"}
SIMPLE_READ_CMDS = {"cat", "nl", "bat", "less", "more"}
HEAD_TAIL_CMDS = {"head", "tail"}
NONZERO_EXIT_RE = re.compile(
    r"(?:Command exited with code|Process exited with code|Exited with code|Exit code:)\s+([1-9]\d*)"
)
EXEC_CMD_RE = re.compile(r'\b(?:cmd|command)\s*:\s*"((?:\\.|[^"\\])*)"')
SHELL_SPLIT_RE = re.compile(r"\s*(?:&&|\|\||;|\||\n)\s*")


@dataclass
class AuditReport:
    harness: str = "unknown"
    steps: int = 0
    turns: int = 0
    tool_calls: int = 0
    files_read: list[str] = field(default_factory=list)
    commands_run: list[str] = field(default_factory=list)
    tool_errors: list[str] = field(default_factory=list)
    parse_errors: int = 0
    _seen_files: set[str] = field(default_factory=set, repr=False)

    def add_file_read(self, raw_path: str) -> None:
        cleaned = raw_path.strip()
        if not cleaned or cleaned in {"-", "/dev/null"}:
            return
        if cleaned not in self._seen_files:
            self._seen_files.add(cleaned)
            self.files_read.append(cleaned)

    def add_command(self, raw_cmd: str) -> None:
        cleaned = raw_cmd.strip()
        if not cleaned:
            return
        self.commands_run.append(cleaned)
        for path in extract_files_from_command(cleaned):
            self.add_file_read(path)

    def add_error(self, message: str) -> None:
        cleaned = " ".join(message.strip().split())
        if cleaned:
            self.tool_errors.append(cleaned[:240])


def unquote_json_str(value: Any) -> str:
    if not isinstance(value, str):
        return ""
    stripped = value.strip()
    if len(stripped) >= 2 and stripped[0] == '"' and stripped[-1] == '"':
        try:
            decoded = json.loads(stripped)
            if isinstance(decoded, str):
                return decoded
        except json.JSONDecodeError:
            pass
    return value


def parse_args_dict(raw: Any) -> dict[str, Any]:
    if isinstance(raw, dict):
        return raw
    if isinstance(raw, str):
        try:
            parsed = json.loads(raw)
            if isinstance(parsed, dict):
                return parsed
        except json.JSONDecodeError:
            return {}
    return {}


def normalize_command_value(value: Any) -> str:
    if isinstance(value, str):
        return unquote_json_str(value)
    if isinstance(value, list) and all(isinstance(x, str) for x in value):
        if len(value) >= 3 and Path(value[0]).name in SHELL_WRAPPERS and value[1] in {"-c", "-lc"}:
            return value[2]
        return shlex.join(value)
    return ""


def _strip_redirections(tokens: list[str]) -> list[str]:
    result: list[str] = []
    skip_next = False
    for token in tokens:
        if skip_next:
            skip_next = False
            continue
        if token in {">", ">>", "1>", "1>>", "2>", "2>>", "&>", "<"}:
            skip_next = True
            continue
        if re.match(r"^(?:[0-9&])?[<>]", token):
            continue
        result.append(token)
    return result


def extract_files_from_command(cmd: str) -> list[str]:
    paths: list[str] = []
    for segment in SHELL_SPLIT_RE.split(cmd):
        segment = segment.strip()
        if not segment:
            continue
        try:
            tokens = shlex.split(segment)
        except ValueError:
            tokens = segment.split()
        tokens = _strip_redirections(tokens)
        while tokens and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", tokens[0]):
            tokens.pop(0)
        if not tokens:
            continue
        prog = Path(tokens[0]).name
        args = tokens[1:]
        if prog in SIMPLE_READ_CMDS:
            paths.extend(a for a in args if not a.startswith("-"))
        elif prog in HEAD_TAIL_CMDS:
            skip = False
            for a in args:
                if skip:
                    skip = False
                    continue
                if a in {"-n", "-c", "--lines", "--bytes"}:
                    skip = True
                    continue
                if a.startswith("-"):
                    continue
                paths.append(a)
        elif prog == "sed":
            if any(a.startswith(("-i", "--in-place")) for a in args):
                continue
            has_script_flag = False
            positionals: list[str] = []
            skip = False
            for a in args:
                if skip:
                    skip = False
                    continue
                if a in {"-e", "-f"}:
                    has_script_flag = True
                    skip = True
                    continue
                if a.startswith("-"):
                    continue
                positionals.append(a)
            paths.extend(positionals if has_script_flag else positionals[1:])
        elif prog == "awk":
            has_prog_flag = False
            positionals = []
            skip = False
            for a in args:
                if skip:
                    skip = False
                    continue
                if a in {"-F", "-v"}:
                    skip = True
                    continue
                if a == "-f":
                    has_prog_flag = True
                    skip = True
                    continue
                if a.startswith("-"):
                    continue
                positionals.append(a)
            paths.extend(positionals if has_prog_flag else positionals[1:])
    return paths


def detect_harness(records: list[dict[str, Any]]) -> str:
    for rec in records:
        rec_type = rec.get("type")
        if "step_index" in rec and rec_type in {
            "PLANNER_RESPONSE",
            "USER_INPUT",
            "GENERIC",
            "SYSTEM_MESSAGE",
        }:
            return "antigravity"
        if rec_type in {"session_meta", "response_item", "turn_context", "event_msg"}:
            return "codex"
        if rec_type == "function_call" and "call_id" in rec:
            return "codex"
        if rec_type == "session" and "cwd" in rec:
            return "pi"
        if rec_type == "message" and isinstance(rec.get("message"), dict):
            role = rec["message"].get("role")
            if role in {"user", "assistant", "toolResult"}:
                return "pi"
        if rec_type in {"assistant", "user"} and isinstance(rec.get("message"), dict):
            return "claude-code"
    return "unknown"


def extract_tool_action(name: str, args: dict[str, Any], report: AuditReport) -> None:
    if name in READ_TOOLS:
        for key in ("Path", "path", "file_path", "AbsolutePath"):
            if key in args:
                report.add_file_read(unquote_json_str(args[key]))
                return
    elif name in CMD_TOOLS:
        for key in ("CommandLine", "command", "cmd", "script"):
            if key in args:
                cmd = normalize_command_value(args[key])
                if cmd:
                    report.add_command(cmd)
                return


def parse_antigravity(records: list[dict[str, Any]], report: AuditReport) -> None:
    for rec in records:
        rec_type = rec.get("type")
        if rec_type == "PLANNER_RESPONSE":
            report.turns += 1
            for tc in rec.get("tool_calls") or []:
                if not isinstance(tc, dict):
                    continue
                report.tool_calls += 1
                name = str(tc.get("name") or "")
                args = parse_args_dict(tc.get("args"))
                extract_tool_action(name, args, report)
        status = rec.get("status")
        content = str(rec.get("content") or "")
        if status == "ERROR":
            first_line = next((ln for ln in content.splitlines() if ln.strip()), "tool error")
            report.add_error(f"step {rec.get('step_index', '?')}: {first_line}")
        elif rec_type == "GENERIC":
            match = NONZERO_EXIT_RE.search(content)
            if match:
                report.add_error(
                    f"step {rec.get('step_index', '?')}: command exited with code {match.group(1)}"
                )


def _flatten_content_text(content: Any) -> str:
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts: list[str] = []
        for item in content:
            if isinstance(item, dict) and isinstance(item.get("text"), str):
                parts.append(item["text"])
            elif isinstance(item, str):
                parts.append(item)
        return "\n".join(parts)
    return ""


def parse_claude_code(records: list[dict[str, Any]], report: AuditReport) -> None:
    call_names: dict[str, str] = {}
    for rec in records:
        rec_type = rec.get("type")
        message = rec.get("message")
        if not isinstance(message, dict):
            continue
        content = message.get("content")
        if rec_type == "assistant":
            report.turns += 1
            if isinstance(content, list):
                for block in content:
                    if not isinstance(block, dict) or block.get("type") != "tool_use":
                        continue
                    report.tool_calls += 1
                    name = str(block.get("name") or "")
                    call_id = block.get("id")
                    if isinstance(call_id, str):
                        call_names[call_id] = name
                    extract_tool_action(name, parse_args_dict(block.get("input")), report)
        elif rec_type == "user" and isinstance(content, list):
            for block in content:
                if not isinstance(block, dict) or block.get("type") != "tool_result":
                    continue
                if block.get("is_error") is True:
                    tool_name = call_names.get(str(block.get("tool_use_id") or ""), "tool")
                    text = _flatten_content_text(block.get("content"))
                    first_line = next((ln for ln in text.splitlines() if ln.strip()), "error")
                    report.add_error(f"{tool_name}: {first_line}")


def _extract_codex_exec_commands(raw_input: str) -> list[str]:
    cmds: list[str] = []
    for match in EXEC_CMD_RE.finditer(raw_input):
        literal = f'"{match.group(1)}"'
        try:
            cmds.append(json.loads(literal))
        except json.JSONDecodeError:
            cmds.append(match.group(1))
    return cmds


def _check_codex_output_error(tool_name: str, output: Any, report: AuditReport) -> None:
    text = _flatten_content_text(output)
    if isinstance(output, str):
        try:
            parsed = json.loads(output)
            if isinstance(parsed, dict):
                meta = parsed.get("metadata")
                if isinstance(meta, dict):
                    exit_code = meta.get("exit_code")
                    if isinstance(exit_code, int) and exit_code != 0:
                        report.add_error(f"{tool_name}: exited with code {exit_code}")
                        return
                if parsed.get("is_error") is True:
                    report.add_error(f"{tool_name}: tool error")
                    return
                if isinstance(parsed.get("output"), str):
                    text = parsed["output"]
        except json.JSONDecodeError:
            pass
    match = NONZERO_EXIT_RE.search(text)
    if match:
        report.add_error(f"{tool_name}: exited with code {match.group(1)}")


def parse_codex(records: list[dict[str, Any]], report: AuditReport) -> None:
    call_names: dict[str, str] = {}
    in_tool_batch = False
    for rec in records:
        rec_type = rec.get("type")
        payload = rec.get("payload") if rec_type == "response_item" else rec
        if not isinstance(payload, dict):
            continue
        ptype = payload.get("type")
        if ptype == "message" and payload.get("role") == "assistant":
            report.turns += 1
            in_tool_batch = False
        elif ptype == "function_call":
            if not in_tool_batch:
                report.turns += 1
                in_tool_batch = True
            report.tool_calls += 1
            name = str(payload.get("name") or "")
            call_id = payload.get("call_id")
            if isinstance(call_id, str):
                call_names[call_id] = name
            extract_tool_action(name, parse_args_dict(payload.get("arguments")), report)
        elif ptype == "custom_tool_call":
            if not in_tool_batch:
                report.turns += 1
                in_tool_batch = True
            report.tool_calls += 1
            name = str(payload.get("name") or "")
            call_id = payload.get("call_id")
            if isinstance(call_id, str):
                call_names[call_id] = name
            raw_input = str(payload.get("input") or "")
            if name == "exec":
                extracted = _extract_codex_exec_commands(raw_input)
                if extracted:
                    for cmd in extracted:
                        report.add_command(cmd)
                elif raw_input.strip():
                    report.add_command(raw_input)
        elif ptype in {"function_call_output", "custom_tool_call_output"}:
            in_tool_batch = False
            tool_name = call_names.get(str(payload.get("call_id") or ""), "tool")
            _check_codex_output_error(tool_name, payload.get("output"), report)
        else:
            in_tool_batch = False


def parse_pi(records: list[dict[str, Any]], report: AuditReport) -> None:
    for rec in records:
        if rec.get("type") != "message":
            continue
        message = rec.get("message")
        if not isinstance(message, dict):
            continue
        role = message.get("role")
        if role == "assistant":
            report.turns += 1
            content = message.get("content")
            if isinstance(content, list):
                for block in content:
                    if not isinstance(block, dict):
                        continue
                    if block.get("type") not in {"toolCall", "tool_call", "tool_use"}:
                        continue
                    report.tool_calls += 1
                    name = str(block.get("name") or "")
                    args = parse_args_dict(block.get("arguments") or block.get("input"))
                    extract_tool_action(name, args, report)
        elif role == "toolResult" and message.get("isError") is True:
            tool_name = str(message.get("toolName") or "tool")
            text = _flatten_content_text(message.get("content"))
            first_line = next((ln for ln in text.splitlines() if ln.strip()), "error")
            report.add_error(f"{tool_name}: {first_line}")


def inspect_transcript(path: Path) -> AuditReport:
    report = AuditReport()
    records: list[dict[str, Any]] = []
    with path.open("r", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            stripped = line.strip()
            if not stripped:
                continue
            try:
                parsed = json.loads(stripped)
            except json.JSONDecodeError:
                report.parse_errors += 1
                continue
            if isinstance(parsed, dict):
                records.append(parsed)
    report.steps = len(records)
    report.harness = detect_harness(records)
    if report.harness == "antigravity":
        parse_antigravity(records, report)
    elif report.harness == "claude-code":
        parse_claude_code(records, report)
    elif report.harness == "codex":
        parse_codex(records, report)
    elif report.harness == "pi":
        parse_pi(records, report)
    return report


def match_skill_read(files_read: list[str], skill: str) -> str | None:
    suffix = f"/{skill}/SKILL.md"
    bare = f"{skill}/SKILL.md"
    for raw in files_read:
        norm = raw.replace("\\", "/")
        if norm == bare or norm.endswith(suffix):
            return raw
    return None


def format_report(report: AuditReport, skill: str | None) -> str:
    lines = [
        f"harness: {report.harness}",
        f"steps: {report.steps}",
        f"turns: {report.turns}",
        f"tool_calls: {report.tool_calls}",
    ]
    if skill:
        matched = match_skill_read(report.files_read, skill)
        if matched:
            lines.append(f"skill_read ({skill}): yes ({matched})")
        else:
            lines.append(f"skill_read ({skill}): no")
    else:
        skill_docs = [
            f
            for f in report.files_read
            if f.replace("\\", "/") == "SKILL.md" or f.replace("\\", "/").endswith("/SKILL.md")
        ]
        if skill_docs:
            lines.append(f"skills_read ({len(skill_docs)}):")
            lines.extend(f"  - {doc}" for doc in skill_docs)
        else:
            lines.append("skills_read (0): none")

    if report.files_read:
        lines.append(f"files_read ({len(report.files_read)}):")
        lines.extend(f"  - {p}" for p in report.files_read)
    else:
        lines.append("files_read (0): none")

    if report.commands_run:
        lines.append(f"commands_run ({len(report.commands_run)}):")
        for cmd in report.commands_run:
            single_line = cmd.replace("\n", "\\n")
            lines.append(f"  - {single_line}")
    else:
        lines.append("commands_run (0): none")

    if report.tool_errors:
        lines.append(f"tool_errors ({len(report.tool_errors)}):")
        lines.extend(f"  - {err}" for err in report.tool_errors)
    else:
        lines.append("tool_errors (0): none")

    if report.parse_errors:
        lines.append(f"parse_errors: {report.parse_errors}")

    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Audit an Antigravity, Claude Code, Codex, or Pi JSONL transcript."
    )
    parser.add_argument("--transcript", required=True, help="Path to transcript JSONL file")
    parser.add_argument("--skill", help="Skill name to verify whether <skill>/SKILL.md was read")
    args = parser.parse_args(argv)

    transcript_path = Path(args.transcript)
    if not transcript_path.is_file():
        print(f"Error: transcript file not found: {transcript_path}", file=sys.stderr)
        return 2

    report = inspect_transcript(transcript_path)
    print(format_report(report, args.skill))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
