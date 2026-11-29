# Interest Profile

This file is the owner's profile. Another owner or bot replaces it with their own and keeps
the same four tiers, because `SKILL.md` maps tiers to actions.

## Tiers

| Tier | Topics | Action | Report |
|---|---|---|---|
| **P0** | Pi (pi.dev, @PiChangelog, Radius, earendil), Codex, Claude Code / Anthropic, Gemini / Antigravity (Neon, agy CLI, quota rules), Orca | Like | Always, first-hand first |
| **P1** | Coding agents and agent orchestration; LLM releases and evals; robotics, embodied AI, world models, driving foundation models; model-architecture papers (alphaXiv, Hugging Face) | Like | First-hand ones only |
| **P2** | General tech and tools, Obsidian, Rust and other non-AI topics | None | No |
| **Negative** | Politics, current-affairs gossip, commentary on national leaders, anything unrelated to technology | "Not interested", then "Show fewer posts from <account>" | No |

Ads (posts with no `time` element, `ad: true` in the extraction) are skipped with no action.

## First-hand

Report first:

- Posts by official accounts, product leads or the engineers themselves: release notes,
  changelogs, replies on GitHub issues.
- The original post of a paper or code repository.
- Measurements published by the person who ran them.

Demote or drop:

- Retellings, "reportedly", roundups by aggregator or marketing accounts, leaks with no source.

When a second-hand item is still worth reporting, label it **rumor** and link the original
post if it can be found.
