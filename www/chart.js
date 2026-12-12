// SPDX-License-Identifier: MIT · Copyright (c) 2026 Jonah Duckles · openstick-network-wizard
// Tiny SVG time-series chart for signal history. chart(el, opts) → {draw(points, marks)}
//  points: [[t, v|null], ...]  (null = gap)   marks: [[t, label], ...] (mode/uplink changes)
//  opts: {min, max, bands:[[from,to,cls]], unit, win (seconds), label}
function chart(el, o) {
  const W = 360, H = 72, NS = 'http://www.w3.org/2000/svg';
  const mk = (n, a) => { const e = document.createElementNS(NS, n); for (const k in a) e.setAttribute(k, a[k]); return e; };
  const svg = mk('svg', { viewBox: `0 0 ${W} ${H}`, preserveAspectRatio: 'none', class: 'chart', role: 'img' });
  const y = v => H - 2 - (Math.max(o.min, Math.min(o.max, v)) - o.min) / (o.max - o.min) * (H - 4);
  for (const [a, b, c] of o.bands || []) svg.append(mk('rect', { x: 0, y: y(b), width: W, height: y(a) - y(b), class: 'band ' + c }));
  const area = mk('path', { class: 'area' }), line = mk('path', { class: 'line' }), marks = mk('g', { class: 'marks' });
  const dot = mk('circle', { r: 2.5, class: 'now' }), hair = mk('line', { y1: 0, y2: H, class: 'hair' });
  svg.append(area, line, marks, hair, dot); hair.style.display = 'none';
  el.replaceChildren(svg);
  const tip = document.createElement('div'); tip.className = 'tip'; tip.hidden = true; el.append(tip);
  let P = [], t0 = 0, t1 = 0;
  const x = t => (t - t0) / (t1 - t0) * W;
  function draw(points, mk2 = []) {
    t1 = Math.max(Date.now() / 1000, points.length ? points[points.length - 1][0] : 0); t0 = t1 - o.win;
    P = points.filter(p => p[0] >= t0);
    let d = '', a = '', seg = [];
    const flush = () => { if (seg.length > 1) { a += `M${seg[0][0]},${H}` + seg.map(p => `L${p[0]},${p[1]}`).join('') + `L${seg[seg.length - 1][0]},${H}Z`; } seg = []; };
    let prev = null;
    for (const [t, v] of P) {
      const gap = v == null || (prev && t - prev > 3 * (o.step || 10));
      if (gap) flush();
      if (v != null) { const pt = [x(t).toFixed(1), y(v).toFixed(1)]; d += (seg.length ? 'L' : 'M') + pt.join(','); seg.push(pt); }
      prev = t;
    }
    flush(); line.setAttribute('d', d); area.setAttribute('d', a);
    const last = [...P].reverse().find(p => p[1] != null);
    if (last) { dot.setAttribute('cx', x(last[0])); dot.setAttribute('cy', y(last[1])); dot.style.display = ''; } else dot.style.display = 'none';
    marks.replaceChildren(...mk2.filter(m => m[0] >= t0).map(([t, l]) => { const g = mk('g', {}); const X = x(t);
      g.append(mk('line', { x1: X, x2: X, y1: 0, y2: H, class: 'mark' })); const ti = mk('title', {}); ti.textContent = l; g.append(ti); return g; }));
    const vals = P.filter(p => p[1] != null).map(p => p[1]);
    svg.setAttribute('aria-label', `${o.label}: ${vals.length ? 'now ' + Math.round(vals[vals.length - 1]) + o.unit + ', range ' + Math.round(Math.min(...vals)) + '–' + Math.round(Math.max(...vals)) + o.unit : 'no data'} over the last ${Math.round(o.win / 60)} minutes`);
  }
  // hover / touch readout
  const move = e => {
    const r = svg.getBoundingClientRect(), cx = ((e.touches ? e.touches[0].clientX : e.clientX) - r.left) / r.width * W;
    const t = t0 + cx / W * (t1 - t0); let best = null;
    for (const p of P) if (p[1] != null && (!best || Math.abs(p[0] - t) < Math.abs(best[0] - t))) best = p;
    if (!best) return;
    hair.setAttribute('x1', x(best[0])); hair.setAttribute('x2', x(best[0])); hair.style.display = '';
    const ago = Math.round(t1 - best[0]);
    tip.textContent = `${Math.round(best[1] * 10) / 10}${o.unit} · ${ago < 60 ? ago + ' s' : Math.round(ago / 60) + ' min'} ago`;
    tip.hidden = false; tip.style.left = Math.min(r.width - 90, Math.max(0, x(best[0]) / W * r.width - 45)) + 'px';
  };
  const out = () => { hair.style.display = 'none'; tip.hidden = true; };
  svg.addEventListener('pointermove', move); svg.addEventListener('pointerleave', out);
  svg.addEventListener('touchmove', move, { passive: true }); svg.addEventListener('touchend', out);
  return { draw, set win(w) { o.win = w; } };
}
