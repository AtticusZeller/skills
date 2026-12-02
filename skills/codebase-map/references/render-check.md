# Render-Check Mermaid Diagrams

1. Generate the standalone preview page from the JSON exported by `codebase-map check`:

   ```bash
   <skill-dir>/scripts/codebase-map render-html /tmp/codebase-map/mermaid.json
   ```

   Pass `--out <path>` to change the HTML path (defaults to `preview.html` next to the JSON; paths inside the repository are refused).
2. Open the printed HTML file (`file://...`) in any browser you can drive, wait until `#status` reports completion, and verify zero diagrams show red render-error boxes.
3. Scroll each `#d0`, `#d1`, ... section into view at the default viewport width and take a screenshot (if using headless `--screenshot`, confirm the last diagram is visible and increase window height if clipped).
4. Simplify the diagram and re-run `check` and `render-html` if any screenshot shows:
   - tangled crossing or overlapping arrows, or nodes displaced far from their group;
   - clipped edge labels or text shrunk unreadable by an extreme aspect ratio;
   - rendered label text that differs from the source (for example, Markdown misparsing).
5. Slight clipping at a node box border on a bare preview page comes from fallback fonts and renders cleanly in standard Markdown viewers.
