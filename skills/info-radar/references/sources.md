# Fetching From Sites

All fetches run inside an Orca tab of the site with `orca eval --page <id> --expression <js>`,
so they carry the browser's cookies and any Cloudflare clearance. `orca eval` awaits a
returned promise; return `JSON.stringify(...)` and parse `.result.result`.

## X

There is no public API. Scroll the feed and read the DOM with `scripts/x-feed.sh extract`
(`scripts/x-page.js` holds the selectors). X re-renders the list as you scroll, so a post that
left the viewport is no longer in the DOM; `x-feed.sh` scrolls back to find it before acting.

X auto-translates posts into the UI language, so `text` is the translation. Turn off
auto-translation in X settings to read originals.

## Hacker News

Front-page listing, page `N` (30 stories per page), parsed in the page:

```js
fetch('/news?p=2').then(r => r.text()).then(html => {
  const doc = new DOMParser().parseFromString(html, 'text/html');
  return JSON.stringify([...doc.querySelectorAll('tr.athing')].map(row => {
    const sub = row.nextElementSibling;
    const a = row.querySelector('.titleline > a');
    return { id: row.id, title: a?.innerText, url: a?.href,
             points: sub?.querySelector('.score')?.innerText || '',
             age: sub?.querySelector('.age')?.title || '' };
  }));
})
```

Search goes through the Algolia API, which is public JSON with CORS:

- `https://hn.algolia.com/api/v1/search?query=<q>&tags=story` (by relevance)
- `https://hn.algolia.com/api/v1/search_by_date?query=<q>&tags=story` (newest first)
- `https://hn.algolia.com/api/v1/search?tags=front_page` (current front page)

Each hit has `title`, `url`, `points`, `num_comments`, `objectID` (the item is
`https://news.ycombinator.com/item?id=<objectID>`) and `created_at`.

## Discourse forums (linux.do and similar)

1. Open the forum in an Orca tab and wait until the Cloudflare check passes and the topic list
   renders. JSON endpoints fetched before that return the challenge page.
2. Fetch from inside that tab, waiting 3–5 s between requests:
   - `fetch('/latest.json').then(r => r.json())`: `topic_list.topics[]` with `id`, `title`,
     `posts_count`, `like_count`, `views`, `created_at`, `last_posted_at`.
   - `fetch('/t/<id>.json').then(r => r.json())`: `post_stream.posts[]` with `username`,
     `created_at` and `cooked` (post HTML).
3. `search.json` requires a logged-in session; without one, read `latest.json` and filter
   titles locally.
