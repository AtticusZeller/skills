# Show Me Change browser verification

Run from the skill folder with Git, uv and Python 3.10+. The UI bundle is checked in. The panel uses no runtime CDN or JavaScript build step.

```bash
uv run --no-project --with playwright==1.66.1 playwright install chromium
uv run --no-project --with playwright==1.66.1 python scripts/verify-ui.py --doctor
uv run --no-project --with playwright==1.66.1 python scripts/verify-ui.py
```

The runner creates a temporary Git repository for each width, starts the actual CLI on ephemeral loopback ports and keeps screenshots, HTTP traces, failures and asset hashes in the printed evidence directory. Open the images before accepting the result. Check server teardown, unexpected page or network errors and the deliberate 503 per viewport. The paired desktop pass also expects a stale-quote 400, then recovers and explicitly rebinds the draft after reload. Never seed test comments into a live review.

## Desktop playbook

1. Use 1366 × 844 and 1440 × 900. Scroll inside a long file, mark it read and undo with Space. Confirm no loading frame, duplicate diff request, focus loss or scroll reset. Try wrapping, switching files, collapsing and returning from another view.
2. Open the file tree, expand and collapse directories, select a historical revision and compare the path, line numbers and highlighted tokens with Git. Filter two nonadjacent commits, then search by filename. Only matching versions should be marked by a topic action. Repeat with two browser profiles sharing one review.
3. Drag across a description and across source lines, or click a gutter. Write inline. Close, reopen, retry a failed save, and check the stored anchor using `comments`. Reply from the CLI and from the browser. Confirm the original thread, jump back to the file, resolve, reopen and delete only the resolved test conversation.
4. Commit a change to one file. Refresh on the other client. The touched file and its items need review, unrelated items retain progress and old comments keep their original context. Check both `comments --outdated` and the browser.
5. Smoke-test touch at 390 × 844. Inspect line wrapping, input visibility and save controls. Emulation does not cover a native on-screen keyboard.

## Offline browser bundle

`assets/review-tools.js` contains the browser exports used here from [Plannotator v0.29.54](https://github.com/backnotprop/plannotator/tree/a89feee6f4041d7ec2cc3b4cd470d71f163b04d0) (MIT, file tree, guide coverage, selection and comment keyboard handling) and jsdiff 8.0.4 (BSD-3-Clause, inline word changes). Both notices are embedded. To rebuild, pass a Plannotator checkout containing that commit to `bash scripts/build-review-tools.sh /path/to/plannotator`. The build uses Bun 1.3.12 and npm, verifies the pinned jsdiff tarball and runs the selected upstream tests. Exercise DOM-dependent behavior in Chromium.
