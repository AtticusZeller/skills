#!/usr/bin/env node
// Reads manifests/skills.json for the install scripts and prints tab-separated rows.
// Empty fields print as "-" because bash `read` collapses consecutive tabs.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const manifestPath = process.env.SKILLS_MANIFEST || join(repoRoot, "manifests", "skills.json");
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
const skills = manifest.skills;
const managed = skills.filter((s) => s.source !== "external-managed");

function usage() {
  console.error(`Usage: skills-manifest.mjs <command> [args]

  installs global|skillset|bundle [group...]
                     <group>\\t<source>\\t<skill,skill> per install command
  resolve <skill...> <scope>\\t<group>\\t<source>\\t<skill,skill> for selected skills
  relocated          managed skills whose scope is not global
  allow-implicit     managed global skills whose installed manual-only flag is cleared
  skillsets          skillset group names
  members <group>    skills in one skillset or bundle
  bundles            <bundle>\\t<description>\\t<skill,skill>
  check [repo]       validate the manifest against skills/ in the repository`);
  process.exit(2);
}

function installs(scope, groups) {
  const rows = new Map();
  for (const s of managed) {
    if (s.scope !== scope) continue;
    if (groups.length && !groups.includes(s.group)) continue;
    const key = `${s.group ?? "-"}\t${s.source}`;
    rows.set(key, [...(rows.get(key) ?? []), s.name]);
  }
  for (const [key, names] of rows) console.log(`${key}\t${names.join(",")}`);
}

function resolveSkills(names) {
  if (!names.length) usage();
  const byName = new Map(skills.map((s) => [s.name, s]));
  const rows = new Map();
  const seen = new Set();
  for (const name of names) {
    if (seen.has(name)) continue;
    seen.add(name);
    const entry = byName.get(name);
    if (!entry) {
      console.error(`[FAIL] unknown skill in manifest: ${name}`);
      process.exit(1);
    }
    if (entry.source === "external-managed") {
      console.error(`[FAIL] ${name} is external-managed; use its own installer`);
      process.exit(1);
    }
    if (entry.scope === "bundle") {
      console.error(`[FAIL] ${name} has scope bundle (${entry.group}); use scripts/install-bundle.sh ${entry.group}`);
      process.exit(1);
    }
    const key = `${entry.scope}\t${entry.group ?? "-"}\t${entry.source}`;
    rows.set(key, [...(rows.get(key) ?? []), entry.name]);
  }
  for (const [key, groupNames] of rows) console.log(`${key}\t${groupNames.join(",")}`);
}

const DEFAULT_SKILL_WARN_LINES = 50;
const DEFAULT_SKILL_MAX_LINES = 79;
const LEGACY_SKILL_MAX_LINES = {
  "bootstrap-dev-machine": 85,
  "remote-machines": 95,
};
const BUILTIN_SLASH_COMMANDS = new Set([
  "goal",
  "compact",
  "schedule",
  "browser",
  "plan",
  "grill-me",
  "teamwork",
  "learn",
  "boost",
  "swarm",
  "artifact",
  "loop",
  "deslop",
  "no-comments",
  "plugin",
  "add-plugin",
  "memory",
]);
const POSIX_ROOT_DIRS = new Set([
  "bin",
  "boot",
  "dev",
  "etc",
  "home",
  "lib",
  "lib64",
  "media",
  "mnt",
  "opt",
  "private",
  "proc",
  "root",
  "run",
  "sbin",
  "srv",
  "sys",
  "tmp",
  "usr",
  "var",
]);

function countLines(text) {
  const normalized = text.replace(/\r\n/g, "\n");
  if (normalized.length === 0) return 0;
  const trimmed = normalized.endsWith("\n") ? normalized.slice(0, -1) : normalized;
  return trimmed.split("\n").length;
}

function findDanglingSlashRefs(text, validSkills) {
  const findings = [];
  const lines = text.replace(/\r\n/g, "\n").split("\n");
  let fenceChar = null;
  let fenceLen = 0;

  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const fence = line.match(/^[ \t]*(?:(?:[-+*]|\d+[.)])[ \t]+)?(`{3,}|~{3,})(.*)$/);
    if (fence) {
      const marker = fence[1];
      if (fenceChar === null) {
        fenceChar = marker[0];
        fenceLen = marker.length;
      } else if (marker[0] === fenceChar && marker.length >= fenceLen && !fence[2].trim()) {
        fenceChar = null;
        fenceLen = 0;
      }
      continue;
    }
    if (fenceChar !== null) continue;

    const cleaned = line
      .replace(/[a-z][a-z0-9+.-]*:\/\/\S+/gi, " ")
      .replace(/\]\([^)]*\)/g, "]");
    const pattern = /(^|[\s(`"'\[])\/([a-z][a-z0-9-]*[a-z0-9])(?![A-Za-z0-9_/-]|\.[A-Za-z0-9_-])/g;
    for (const match of cleaned.matchAll(pattern)) {
      const name = match[2];
      if (POSIX_ROOT_DIRS.has(name) || validSkills.has(name) || BUILTIN_SLASH_COMMANDS.has(name)) {
        continue;
      }
      findings.push({ line: i + 1, name });
    }
  }
  return findings;
}

function check(root) {
  const errors = [];
  const warnings = [];
  const seen = new Set();
  const groupsOf = { skillset: manifest.skillsets ?? {}, bundle: manifest.bundles ?? {} };
  for (const s of skills) {
    if (seen.has(s.name)) errors.push(`duplicate skill: ${s.name}`);
    seen.add(s.name);
    if (s.allow_implicit !== undefined) {
      if (typeof s.allow_implicit !== "boolean") {
        errors.push(`${s.name}: allow_implicit must be a boolean`);
      } else if (s.allow_implicit && (s.source === "personal" || s.source === "external-managed" || s.scope !== "global")) {
        errors.push(`${s.name}: allow_implicit is only supported for third-party global skills`);
      }
    }
    if (s.source === "external-managed") {
      if (s.scope || s.group) errors.push(`${s.name}: external-managed skills take no scope or group`);
      continue;
    }
    if (!["global", "skillset", "bundle"].includes(s.scope)) {
      errors.push(`${s.name}: scope must be global, skillset or bundle`);
    } else if (s.scope === "global") {
      if (s.group) errors.push(`${s.name}: global skills take no group`);
    } else if (!groupsOf[s.scope][s.group]) {
      errors.push(`${s.name}: ${s.scope} group '${s.group}' is not defined`);
    }
  }

  const lenses = "skills/verify-pr/references/review-lenses.md";
  function checkFrontmatter(file, text, roles = []) {
    const content = text.replace(/\r\n?/g, "\n");
    if (!content.startsWith("---\n")) return "";
    const match = content.match(/^---\n([\s\S]*?)\n---\n/);
    if (!match) {
      errors.push(`${file}: unterminated frontmatter`);
      return "";
    }
    const header = match[1];
    let inMetadata = false;
    let inBlockScalar = false;
    let previousKey;
    for (const line of header.split("\n")) {
      if (!line.trim() || line.trimStart().startsWith("#")) continue;
      if (!line.startsWith(" ")) {
        inMetadata = line.trimEnd() === "metadata:";
        inBlockScalar = /^[^:]+:\s*[>|][+\d-]*\s*(?:#.*)?$/.test(line);
      } else if (inBlockScalar) continue;
      if (previousKey && /^  \s/.test(line)) errors.push(`${file}: invalid ${previousKey}: expected a single line`);
      previousKey = undefined;
      const keyPattern = inMetadata ? /^\s*requires(?:-|\s*:|$)/ : /^\s*requires(?:-[^:\s]*)?\s*:/;
      if (!keyPattern.test(line)) continue;
      const declaration = line.match(/^  (requires(?:-([a-z0-9-]+))?):(.*)$/);
      if (!inMetadata || !declaration) {
        errors.push(`${file}: invalid requires declaration: ${line.trim()}`);
        continue;
      }
      const [, key, role, value] = declaration;
      previousKey = key;
      if (roles === null) {
        errors.push(`${file}: ${key} on an unattached playbook`);
      } else if (role && !roles.includes(role)) {
        errors.push(`${file}: invalid ${key} for this source`);
      } else if (role && file === lenses) {
        const title = role[0].toUpperCase() + role.slice(1);
        const body = content.slice(match[0].length).replace(/^\n+/, "");
        const section = body.split("\n## ").slice(1).findLast((s) => s.startsWith(`${title}\n`));
        if (!section?.slice(title.length).trim()) errors.push(`${file}: ${key} needs a nonempty ## ${title} section`);
      }
      for (const name of value.trim().split(/\s+/)) {
        if (!/^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/.test(name)) errors.push(`${file}: invalid ${key} value: ${value.trim()}`);
        else if (!seen.has(name)) errors.push(`${file}: ${key} references unknown skill: ${name}`);
      }
    }
    return header;
  }

  const personalDir = join(root, "skills");
  const dirs = readdirSync(personalDir).filter((d) => statSync(join(personalDir, d)).isDirectory());
  for (const name of Object.keys(LEGACY_SKILL_MAX_LINES)) {
    if (!dirs.includes(name)) errors.push(`orphan legacy ratchet: ${name} has no skill directory under skills/`);
  }
  for (const d of dirs) {
    const entry = skills.find((s) => s.name === d);
    if (!entry) errors.push(`skills/${d} is not listed in ${manifestPath}`);
    else if (entry.source !== "personal") errors.push(`skills/${d} is listed with source ${entry.source}`);
  }
  for (const s of skills.filter((s) => s.source === "personal")) {
    const dir = join(personalDir, s.name);
    const skillFile = join(dir, "SKILL.md");
    const relSkillFile = `skills/${s.name}/SKILL.md`;
    if (!existsSync(skillFile)) {
      errors.push(`${s.name}: personal skill has no ${relSkillFile}`);
      continue;
    }
    for (const entry of readdirSync(dir)) {
      if (/^readme(\..+)?$/i.test(entry)) {
        errors.push(`skills/${s.name}/${entry}: do not add README files inside skill folders; use root README.md`);
      }
    }
    const content = readFileSync(skillFile, "utf8");
    const legacyCeiling = LEGACY_SKILL_MAX_LINES[s.name];
    const maxLines = legacyCeiling ?? DEFAULT_SKILL_MAX_LINES;
    const lineCount = countLines(content);
    if (lineCount > maxLines) {
      if (legacyCeiling !== undefined) {
        errors.push(`${relSkillFile}: ${lineCount} lines exceeds legacy ratchet ceiling of ${legacyCeiling}`);
      } else {
        errors.push(`${relSkillFile}: ${lineCount} lines must be strictly under 80 (max ${DEFAULT_SKILL_MAX_LINES})`);
      }
    } else if (lineCount > DEFAULT_SKILL_WARN_LINES) {
      const limitLabel = legacyCeiling !== undefined ? `ratchet ceiling ${legacyCeiling}` : "hard limit < 80";
      warnings.push(`${relSkillFile}: ${lineCount} lines exceeds target of ${DEFAULT_SKILL_WARN_LINES} (${limitLabel})`);
    }
    for (const ref of findDanglingSlashRefs(content, seen)) {
      errors.push(`${relSkillFile}:${ref.line}: dangling slash-skill reference '/${ref.name}'`);
    }
    const header = checkFrontmatter(relSkillFile, content);
    // Manual-only needs both switches: Claude Code and Pi read the frontmatter, Codex reads openai.yaml.
    const claudeManual = /^disable-model-invocation:\s*true\s*$/m.test(header);
    const yaml = join(dir, "agents", "openai.yaml");
    const codexManual = existsSync(yaml) && /^\s+allow_implicit_invocation:\s*false\s*$/m.test(readFileSync(yaml, "utf8"));
    if (claudeManual !== codexManual) {
      errors.push(`${s.name}: disable-model-invocation (${claudeManual}) and allow_implicit_invocation: false (${codexManual}) disagree`);
    }
  }

  const worker = "skills/coordinate/references/worker.md";
  if (existsSync(join(root, worker))) checkFrontmatter(worker, readFileSync(join(root, worker), "utf8"));

  const playbooks = join(personalDir, "coordinate/playbooks");
  const files = existsSync(playbooks) ? readdirSync(playbooks).filter((file) => file.endsWith(".md")) : [];
  const lensFile = join(root, lenses);
  if (files.length || existsSync(lensFile)) {
    const scripts = "skills/coordinate/scripts";
    const local = join(root, scripts);
    const roleQuery = `
import context, json
from pathlib import Path

root = Path.cwd().parents[2]
sources = {}
for playbook, roles in context.DISPATCH_ROLES.items():
    for role in roles:
        for source in context.worker_sources(playbook, role):
            sources.setdefault(source.relative_to(root).as_posix(), []).append(role)
print(json.dumps([sources, context.REVIEW_ROLES]))
`;
    const [sources, review] = JSON.parse(execFileSync("python3", ["-B", "-c", roleQuery], {
      cwd: existsSync(join(local, "context.py")) ? local : join(repoRoot, scripts),
      encoding: "utf8",
    }));
    for (const file of files) {
      const path = `skills/coordinate/playbooks/${file}`;
      checkFrontmatter(path, readFileSync(join(root, path), "utf8"), sources[path] ?? null);
    }
    if (existsSync(lensFile)) checkFrontmatter(lenses, readFileSync(lensFile, "utf8"), review);
  }

  for (const w of warnings) console.warn(`[WARN] ${w}`);
  for (const e of errors) console.error(`[FAIL] ${e}`);
  if (errors.length) process.exit(1);
  console.log(`[PASS] ${manifestPath}: ${skills.length} skills`);
}

const [command, ...args] = process.argv.slice(2);
switch (command) {
  case "installs":
    if (!["global", "skillset", "bundle"].includes(args[0])) usage();
    installs(args[0], args.slice(1));
    break;
  case "resolve":
    resolveSkills(args);
    break;
  case "relocated":
    for (const s of managed) if (s.scope !== "global") console.log(s.name);
    break;
  case "allow-implicit":
    for (const s of managed) if (s.scope === "global" && s.allow_implicit === true) console.log(s.name);
    break;
  case "skillsets":
    for (const name of Object.keys(manifest.skillsets ?? {})) console.log(name);
    break;
  case "members":
    if (!args[0]) usage();
    for (const s of managed) if (s.group === args[0]) console.log(s.name);
    break;
  case "bundles":
    for (const [name, b] of Object.entries(manifest.bundles ?? {})) {
      const names = managed.filter((s) => s.scope === "bundle" && s.group === name).map((s) => s.name);
      console.log(`${name}\t${b.description}\t${names.join(",")}`);
    }
    break;
  case "check":
    check(resolve(args[0] ?? repoRoot));
    break;
  default:
    usage();
}
