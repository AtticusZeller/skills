#!/usr/bin/env node
// Reads manifests/skills.json for the install scripts and prints tab-separated rows.
// Empty fields print as "-" because bash `read` collapses consecutive tabs.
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
  relocated          managed skills whose scope is not global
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

function frontmatter(file) {
  const match = readFileSync(file, "utf8").match(/^---\n([\s\S]*?)\n---/);
  return match ? match[1] : "";
}

function check(root) {
  const errors = [];
  const seen = new Set();
  const groupsOf = { skillset: manifest.skillsets ?? {}, bundle: manifest.bundles ?? {} };
  for (const s of skills) {
    if (seen.has(s.name)) errors.push(`duplicate skill: ${s.name}`);
    seen.add(s.name);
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

  const personalDir = join(root, "skills");
  const dirs = readdirSync(personalDir).filter((d) => statSync(join(personalDir, d)).isDirectory());
  for (const d of dirs) {
    const entry = skills.find((s) => s.name === d);
    if (!entry) errors.push(`skills/${d} is not listed in ${manifestPath}`);
    else if (entry.source !== "personal") errors.push(`skills/${d} is listed with source ${entry.source}`);
  }
  for (const s of skills.filter((s) => s.source === "personal")) {
    const dir = join(personalDir, s.name);
    if (!existsSync(join(dir, "SKILL.md"))) {
      errors.push(`${s.name}: personal skill has no skills/${s.name}/SKILL.md`);
      continue;
    }
    // Manual-only needs both switches: Claude Code and Pi read the frontmatter, Codex reads openai.yaml.
    const claudeManual = /^disable-model-invocation:\s*true\s*$/m.test(frontmatter(join(dir, "SKILL.md")));
    const yaml = join(dir, "agents", "openai.yaml");
    const codexManual = existsSync(yaml) && /^\s+allow_implicit_invocation:\s*false\s*$/m.test(readFileSync(yaml, "utf8"));
    if (claudeManual !== codexManual) {
      errors.push(`${s.name}: disable-model-invocation (${claudeManual}) and allow_implicit_invocation: false (${codexManual}) disagree`);
    }
  }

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
  case "relocated":
    for (const s of managed) if (s.scope !== "global") console.log(s.name);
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
