#!/usr/bin/env python3
import argparse
import json
import re
import tempfile
from pathlib import Path

ROLES = ("architecture", "correctness", "contract")
CONCLUSIONS = ("confirmed", "disproved", "out-of-scope", "unresolved")
REVIEW = ("role", "coverage", "evidence", "findings", "gaps")
CHALLENGE = ("finding_id", "finding", "conclusion", "evidence")


def finding_id(value: str) -> str:
    if not re.fullmatch(r"[1-9][0-9]*", value):
        raise argparse.ArgumentTypeError("expected a positive finding number")
    return value


def validate(report, fields):
    if not isinstance(report, dict) or report.keys() != {"head_sha", *fields}:
        raise ValueError("invalid receipt fields")
    for field, value in report.items():
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"{field} must be non-empty text")
    if "conclusion" in report and report["conclusion"] not in CONCLUSIONS:
        raise ValueError("invalid challenge conclusion")


def collect(args):
    reports = {}
    errors = []
    if args.roles:
        fields, key = REVIEW, "role"
        targets = {role: role for role in args.roles}
    else:
        fields, key = CHALLENGE, "finding_id"
        targets = {f"challenge-{i}": i for i in args.finding_ids}
    for name, expected in targets.items():
        try:
            report = json.loads((args.dir / f"{name}.json").read_text(encoding="utf-8"))
            validate(report, fields)
            if report["head_sha"] != args.head_sha or report[key] != expected:
                raise ValueError(f"wrong head SHA or {key}")
            reports[name] = report
        except (OSError, ValueError) as error:
            errors.append(f"{name}: {error}")
    if errors:
        raise ValueError("\n".join(errors))
    print(json.dumps(reports, ensure_ascii=False))


def save(args):
    fields = REVIEW if args.command == "review" else CHALLENGE
    report = {field: getattr(args, field) for field in ("head_sha", *fields)}
    validate(report, fields)
    name = args.role if args.command == "review" else f"challenge-{args.finding_id}"
    with tempfile.TemporaryDirectory(dir=args.dir) as staging:
        path = Path(staging) / f"{name}.json"
        path.write_text(json.dumps(report, ensure_ascii=False), encoding="utf-8")
        path.replace(args.dir / path.name)
    print("Review receipt saved.")


def main():
    parser = argparse.ArgumentParser(
        description="Exchange review receipts in a private, per-head temporary directory."
    )
    commands = parser.add_subparsers(dest="command", required=True)
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--head-sha", required=True)
    commands.add_parser("init", parents=[common], help="Print a new review directory")
    shared = argparse.ArgumentParser(add_help=False, parents=[common])
    shared.add_argument("--dir", required=True, type=Path)
    for name, fields in [("review", REVIEW), ("challenge", CHALLENGE)]:
        command = commands.add_parser(
            name, parents=[shared], help=f"Save one {name} receipt"
        )
        for field in fields:
            choices = {"role": ROLES, "conclusion": CONCLUSIONS}.get(field)
            command.add_argument(
                "--" + field.replace("_", "-"),
                required=True,
                choices=choices,
                type=finding_id if field == "finding_id" else str,
            )
    read = commands.add_parser(
        "collect",
        parents=[shared],
        help="Print the requested receipts together as JSON",
    )
    group = read.add_mutually_exclusive_group(required=True)
    group.add_argument("--roles", nargs="+", choices=ROLES, default=[])
    group.add_argument("--finding-ids", nargs="+", type=finding_id, default=[])
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9a-fA-F]{40}", args.head_sha):
        parser.error("--head-sha must be a full 40-digit hex SHA")
    try:
        if args.command == "init":
            directory = Path(tempfile.mkdtemp(prefix="verify-pr-")).resolve()
            (directory / "head_sha").write_text(args.head_sha, encoding="ascii")
            print(directory)
            return
        if (args.dir / "head_sha").read_text(encoding="ascii") != args.head_sha:
            parser.error("review directory belongs to another head SHA")
        if args.command == "collect":
            collect(args)
        else:
            save(args)
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
