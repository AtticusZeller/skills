---
name: info-radar
description: Read the X (Twitter) For you feed and tech forums such as Hacker News and linux.do in Orca's built-in browser, de-duplicate and score posts against the owner's interests, report first-hand news, and, only when the owner authorizes it, train the X recommendations with likes and "Not interested". Use when the owner asks to scan X or forums for news, e.g. "刷推特", "信息雷达", "帮我看看 X 上有什么", "what's new on X".
---

# Info Radar

Scan a feed in an Orca browser tab, score each post against the owner's profile, and report
what is first-hand and relevant.

- Interest tiers, the first-hand rules and what each tier triggers:
  [references/interests.md](references/interests.md). Swap this file to serve another owner.
- Report layout: [references/report.md](references/report.md).
- HN, Discourse and X fetching recipes: [references/sources.md](references/sources.md).
- Orca browser commands: `orca skills get orca-cli --reference browser`. Run the CLI as
  `"${ORCA_CLI_COMMAND:-orca}"`.

## Permission Boundaries

- Reading is always allowed. Liking, "Not interested" and "Show fewer posts from" change the
  owner's account: do them only when the owner explicitly authorized actions for this run.
  Without that, run extraction and report only.
- Never comment, repost, quote, follow, bookmark, post or send messages, and never click ads.
- Per-run caps: at most 50 likes and 15 "Not interested" (and 15 "Show fewer").
  `scripts/x-feed.sh` enforces them through `RUN_LOG` and answers `cap` when one is reached.

## X Workflow

1. Find the x.com tab in `orca tab list --json`, or open one with
   `orca tab create --url https://x.com/home --json`. Keep its `browserPageId` as `PAGE` for
   the whole run and confirm the **For you** tab is selected.
2. Start a fresh run log: `export RUN_LOG="$(mktemp -t info-radar.XXXX)"`. Without it the
   script uses one log per page per day, which makes the caps daily.
3. Each round: `orca scroll --page "$PAGE" --direction down --amount <1200–1800>`, pause a
   random 2–4 s, then `PAGE=$PAGE scripts/x-feed.sh extract`. It prints the visible posts as
   JSON (`link`, `user`, `handle`, `time`, `text`, `quote`, `media`, `liked`, `ad`, `social`,
   `likes`). Key posts by `link` and skip ones already seen.
4. Score each new post by tier and note author, link and engagement.
5. With authorization, act on the post:
   - `scripts/x-feed.sh like <status-url>` for P0 and P1.
   - `scripts/x-feed.sh notint <status-url>`, then `scripts/x-feed.sh fewer <@handle>`, for
     negative posts.

   The script clicks with real `orca mouse` coordinates, scrolls back to a post that left the
   viewport, and prints `<mode> <target> <status>`. On `notfound`, `nobutton`, `notliked` or
   `nomenu`, move on; do not retry by hand with `element.click()`.
6. Stop when a round adds fewer than 2 new posts or about 80 posts have been read, then write
   the report.

## Forums

For Hacker News and Discourse forums, open the site in an Orca tab and fetch its listings from
inside the page as described in `references/sources.md`. Score and report the same way;
forums get no actions.

## Pace

- Pause a random 2–5 s between actions (`x-feed.sh` already waits after each one) and 3–5 s
  between forum requests.
- Close tabs you opened when the run ends.
