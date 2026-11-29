// Runs inside the x.com page. x-feed.sh evaluates `(<this file>)(op, arg)`, with op and
// arg JSON-encoded, and reads the returned string.
((op, arg) => {
  const posts = () => [...document.querySelectorAll('article[data-testid="tweet"]')];
  const linkOf = (a) => a.querySelector('time')?.closest('a')?.href ?? null;
  const find = (url) => posts().find((a) => linkOf(a) === url);
  const point = (el) => {
    el.scrollIntoView({ block: 'center' });
    const r = el.getBoundingClientRect();
    return JSON.stringify({ status: 'ok', x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) });
  };
  const status = (s) => JSON.stringify({ status: s });
  const text = (el, n) => (el?.innerText || '').slice(0, n);

  switch (op) {
    case 'extract':
      return JSON.stringify(posts().map((a) => {
        const time = a.querySelector('time');
        const name = (a.querySelector('[data-testid="User-Name"]')?.innerText || '').split('\n');
        const bodies = a.querySelectorAll('[data-testid="tweetText"]');
        return {
          link: linkOf(a),
          user: name[0] || '',
          handle: name.find((s) => s.startsWith('@')) || '',
          time: time?.getAttribute('datetime') || '',
          text: text(bodies[0], 400),
          quote: text(bodies[1], 200),
          media: a.querySelectorAll('img[src*="media"], video').length,
          liked: !!a.querySelector('[data-testid="unlike"]'),
          ad: !time,
          social: text(a.querySelector('[data-testid="socialContext"]'), 100),
          likes: a.querySelector('[data-testid="like"], [data-testid="unlike"]')?.getAttribute('aria-label') || '',
        };
      }));
    case 'has':
      return find(arg.url) ? 'yes' : 'no';
    case 'button': {
      const a = find(arg.url);
      if (!a) return status('notfound');
      if (arg.button === 'like' && a.querySelector('[data-testid="unlike"]')) return status('already');
      const b = a.querySelector(arg.button === 'like' ? '[data-testid="like"]' : '[data-testid="caret"]');
      return b ? point(b) : status('nobutton');
    }
    case 'liked': {
      const a = find(arg.url);
      if (!a) return 'notfound';
      return a.querySelector('[data-testid="unlike"]') ? 'liked' : 'notliked';
    }
    case 'menuitem': {
      const m = [...document.querySelectorAll('[role="menuitem"]')]
        .find((e) => /Not interested|不感兴趣/i.test(e.innerText));
      return m ? point(m) : status('nomenu');
    }
    case 'fewer': {
      const handle = arg.handle.replace(/^@/, '').toLowerCase();
      const e = [...document.querySelectorAll('span')].find((s) => {
        const t = s.innerText.trim().toLowerCase();
        return t.startsWith('show fewer posts from') && t.replace(/^show fewer posts from\s*@?/, '') === handle;
      });
      return e ? point(e) : status('notfound');
    }
    default:
      return status('badop');
  }
})
