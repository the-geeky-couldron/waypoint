/* Waypoint dot-matrix map. Every [data-dots] panel gets a street map made of dots, and the
   pointer is the destination: a route finds its way there along the streets, around the text.
   First-party only: no network, no storage, no libraries. Drawing stops whenever nothing moves.
   Without this file the panels keep the drawn route in their markup. */
(() => {
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  const THEMES = {
    night: { dot: '241,243,232', lit: '213,241,108', pin: '#f1f3e8', edge: '#0b110c', dim: 1 },
    ink: { dot: '24,35,23', lit: '16,28,14', pin: '#182317', edge: '#d5f16c', dim: 1.25 },
  };
  const BLOCK = 0, STREET = 1, MAIN = 2, WATER = 3, TEXT = 4;
  const COST = [5, 1, 0.8, 26, 60];
  const ALPHA = [0.17, 0.46, 0.72, 0, 0];
  const SIZE = [0.95, 1.55, 2, 0, 0];
  const LEVELS = 14, LENS = 150, INTRO = 1.5;
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
  const random = (seed) => () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };

  /* A made-up town: a loose lattice of streets, a few avenues and a river that only avenues cross. */
  function plan(cols, rows, seed) {
    const next = random(seed), kind = new Uint8Array(cols * rows), step = 6;
    const nx = Math.ceil(cols / step) + 2, ny = Math.ceil(rows / step) + 2, joints = [];
    for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
      joints.push([Math.round((i - 0.5) * step + (next() - 0.5) * 4.6), Math.round((j - 0.5) * step + (next() - 0.5) * 4.6)]);
    }
    const bend = next() * 6, high = rows * (0.62 + next() * 0.12);
    for (let x = 0; x < cols; x++) {
      const mid = high + Math.sin(x / cols * 5 + bend) * rows * 0.09;
      for (let y = Math.round(mid - 1); y <= mid + 1; y++) if (y >= 0 && y < rows) kind[y * cols + x] = WATER;
    }
    const line = (a, b, type) => {
      let [x, y] = a;
      const dx = Math.abs(b[0] - x), dy = -Math.abs(b[1] - y), sx = x < b[0] ? 1 : -1, sy = y < b[1] ? 1 : -1;
      for (let e = dx + dy; ;) {
        if (x >= 0 && y >= 0 && x < cols && y < rows) {
          const i = y * cols + x;
          if (kind[i] !== WATER || type === MAIN) kind[i] = kind[i] === MAIN ? MAIN : type;
        }
        if (x === b[0] && y === b[1]) return;
        const twice = 2 * e;
        if (twice >= dy) { e += dy; x += sx; }
        if (twice <= dx) { e += dx; y += sy; }
      }
    };
    for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
      const at = joints[j * nx + i], main = { h: j % 4 === 2, v: i % 3 === 1 };
      if (i + 1 < nx && (main.h || next() < 0.8)) line(at, joints[j * nx + i + 1], main.h ? MAIN : STREET);
      if (j + 1 < ny && (main.v || next() < 0.8)) line(at, joints[(j + 1) * nx + i], main.v ? MAIN : STREET);
      if (i + 1 < nx && j + 1 < ny && next() < 0.13) line(at, joints[(j + 1) * nx + i + 1], STREET);
    }
    return kind;
  }

  /* Dijkstra from the start. Any destination is then a walk back along `from`, so moving the pointer is free. */
  function survey(kind, cols, rows, start) {
    const n = kind.length, cost = new Float32Array(n).fill(Infinity), from = new Int32Array(n).fill(-1);
    const heap = [start], key = (i) => cost[heap[i]];
    const swap = (a, b) => { const t = heap[a]; heap[a] = heap[b]; heap[b] = t; };
    cost[start] = 0;
    const done = new Uint8Array(n);
    while (heap.length) {
      const i = heap[0], last = heap.pop();
      if (heap.length) {
        heap[0] = last;
        for (let p = 0; ;) {
          let c = 2 * p + 1;
          if (c >= heap.length) break;
          if (c + 1 < heap.length && key(c + 1) < key(c)) c++;
          if (key(p) <= key(c)) break;
          swap(p, c); p = c;
        }
      }
      if (done[i]) continue;
      done[i] = 1;
      const x = i % cols, y = (i / cols) | 0;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        const u = x + dx, v = y + dy;
        if ((!dx && !dy) || u < 0 || v < 0 || u >= cols || v >= rows) continue;
        const k = v * cols + u, c = cost[i] + COST[kind[k]] * (dx && dy ? 1.42 : 1);
        if (done[k] || c >= cost[k]) continue;
        cost[k] = c; from[k] = i;
        heap.push(k);
        for (let q = heap.length - 1; q > 0;) {
          const p = (q - 1) >> 1;
          if (key(p) <= key(q)) break;
          swap(p, q); q = p;
        }
      }
    }
    return { cost, from };
  }

  function mount(host) {
    const canvas = document.createElement('canvas'), ctx = canvas.getContext('2d');
    if (!ctx) return;
    canvas.className = 'dots';
    canvas.setAttribute('aria-hidden', 'true');
    host.prepend(canvas);
    host.classList.add('has-dots');
    const theme = THEMES[host.dataset.dots] || THEMES.night;
    const spot = (name) => ((W < 600 && host.dataset[name + 'Small']) || host.dataset[name]).split(',').map(Number);
    const seed = Number(host.dataset.dotsSeed) || 7;

    let W = 0, H = 0, gap = 13, cols = 0, rows = 0, left = 0, top = 0, n = 0;
    let kind, cost, from, soft, far = 1, start = 0, goal = 0;
    let route = [], order, head = 0, shiftX, shiftY, glow;
    let clock = 0, last = 0, frame = 0, seen = false, turn = 0, kick = 0, layout = '';
    const mouse = { x: 0, y: 0, on: 0, want: 0 }, flag = { x: 0, y: 0 }, waves = [];
    const bins = Array.from({ length: LEVELS * 2 }, () => []);
    const px = (i) => left + (i % cols) * gap, py = (i) => top + ((i / cols) | 0) * gap;

    /* Layout boxes, which ignore transforms, so text that is still flying in counts where it will land. */
    const box = (el) => {
      let x = 0, y = 0;
      const w = el.offsetWidth, h = el.offsetHeight;
      for (let e = el; e && e !== host; e = e.offsetParent) { x += e.offsetLeft; y += e.offsetTop; }
      return [x, y, w, h];
    };
    const nearest = (x, y) => {
      const cx = clamp(Math.round((x - left) / gap), 0, cols - 1), cy = clamp(Math.round((y - top) / gap), 0, rows - 1);
      let best = goal, near = Infinity;
      for (let r = 0; r < Math.max(cols, rows) && r * r <= near; r++) {
        for (let v = Math.max(0, cy - r); v <= Math.min(rows - 1, cy + r); v++) {
          const edge = Math.abs(v - cy) === r;
          for (let u = cx - r; u <= cx + r; u += edge ? 1 : Math.max(1, 2 * r)) {
            if (u < 0 || u >= cols) continue;
            const i = v * cols + u;
            if (px(i) < 14 || px(i) > W - 14 || py(i) < 14 || py(i) > H - 14) continue;   // keep the pin whole
            const d = (u - cx) ** 2 + (v - cy) ** 2;
            if ((kind[i] === STREET || kind[i] === MAIN) && d < near) { near = d; best = i; }
          }
        }
      }
      return best;
    };
    const travel = (to) => {
      const path = [];
      for (let i = to; i >= 0; i = from[i]) path.push(i);
      path.reverse();
      let same = 0;
      while (same < path.length && path[same] === route[same]) same++;
      head = Math.min(head, same);          // keep the part both routes share, then draw the rest
      route = path; goal = to;
      order.fill(-1);
      for (let i = 0; i < path.length; i++) order[path[i]] = i;
    };

    const build = () => {
      const w = host.clientWidth, h = host.clientHeight;
      if (!w || !h) return;
      const solid = [...host.querySelectorAll(host.dataset.dotsAvoid || 'h1,h2,p,a')].map(box);
      const now = [w, h, ...solid.flat()].join();
      if (now === layout) return;
      layout = now; W = w; H = h;
      const ratio = Math.min(2, devicePixelRatio || 1);
      canvas.width = W * ratio; canvas.height = H * ratio;
      ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
      gap = W < 600 ? 11 : clamp(W / 104, 12, 15);
      cols = Math.floor(W / gap); rows = Math.floor(H / gap); n = cols * rows;
      left = (W - (cols - 1) * gap) / 2; top = (H - (rows - 1) * gap) / 2;
      kind = plan(cols, rows, seed);
      soft = new Float32Array(n).fill(1);
      solid.forEach(([x, y, bw, bh]) => {
        for (let i = 0; i < n; i++) {
          const dx = Math.max(x - px(i), px(i) - x - bw, 0), dy = Math.max(y - py(i), py(i) - y - bh, 0), d = Math.hypot(dx, dy);
          if (d < gap * 0.8) kind[i] = TEXT;
          else soft[i] = Math.min(soft[i], clamp(0.4 + (d - gap * 0.8) / (gap * 4)));
        }
      });
      order = new Int32Array(n); glow = new Float32Array(n);
      shiftX = new Float32Array(n); shiftY = new Float32Array(n);
      route = []; head = 0;
      const a = spot('dotsFrom'), b = spot('dotsTo');
      start = nearest(a[0] * W, a[1] * H);
      ({ cost, from } = survey(kind, cols, rows, start));
      far = 1;
      for (let i = 0; i < n; i++) if (kind[i] !== TEXT && cost[i] > far) far = cost[i];
      travel(nearest(b[0] * W, b[1] * H));
      flag.x = px(goal); flag.y = py(goal);
      if (calm.matches || clock >= INTRO) { clock = INTRO; head = route.length; route.forEach((i) => { glow[i] = 1; }); }
      if (seen) { calm.matches ? paint(0) : wake(); }
    };

    /* One frame. Returns whether anything is still moving. */
    const paint = (dt) => {
      let busy = false;
      const still = calm.matches;
      clock = still ? INTRO : Math.min(INTRO, clock + dt);
      const t = clock / INTRO, front = still ? Infinity : (1 - (1 - t) ** 2.2) * far * 1.12;
      if (clock < INTRO) busy = true;
      mouse.on += (mouse.want - mouse.on) * Math.min(1, dt * 9);
      if (Math.abs(mouse.want - mouse.on) > 0.01) busy = true; else mouse.on = mouse.want;
      kick *= Math.exp(-dt * 7);
      if (Math.abs(kick) > 0.05) busy = true; else kick = 0;
      for (let i = waves.length; i--;) { waves[i].t += dt; if (waves[i].t > 1) waves.splice(i, 1); else busy = true; }
      if (clock >= INTRO * 0.45 && head < route.length) { head = Math.min(route.length, head + dt * Math.max(70, route.length / 0.55)); busy = true; }
      if (still) head = route.length;

      ctx.clearRect(0, 0, W, H);
      for (const bin of bins) bin.length = 0;
      const follow = Math.min(1, dt * 13), bright = Math.min(1, dt * 16), fade = Math.min(1, dt * 3.2);
      for (let i = 0; i < n; i++) {
        const type = kind[i], on = order[i] >= 0 && order[i] < head;
        if (type === TEXT || (type === WATER && !on && glow[i] < 0.02)) { glow[i] = 0; continue; }   // routes tunnel under words
        const shown = front === Infinity ? 1 : clamp((front - cost[i]) / (far * 0.07));
        if (!shown) continue;
        const x = px(i), y = py(i);
        let light = 0, wantX = 0, wantY = kick * (type === BLOCK ? 0.35 : 1);
        if (mouse.on > 0.01) {
          const dx = x - mouse.x, dy = y - mouse.y, d2 = dx * dx + dy * dy;
          if (d2 < LENS * LENS) {
            const d = Math.sqrt(d2) || 1, k = (1 - d / LENS) ** 2 * mouse.on;
            light = k; wantX += dx / d * k * 16; wantY += dy / d * k * 16;
          }
        }
        for (const wave of waves) {
          const dx = x - wave.x, dy = y - wave.y, d = Math.hypot(dx, dy) || 1;
          const k = Math.max(0, 1 - Math.abs(d - wave.t * 460) / 46) * (1 - wave.t);
          light += k * 0.8; wantX += dx / d * k * 8; wantY += dy / d * k * 8;
        }
        const aim = on ? 1 : 0;
        if (still) { glow[i] = aim; } else {
          shiftX[i] += (wantX - shiftX[i]) * follow; shiftY[i] += (wantY - shiftY[i]) * follow;
          glow[i] += (aim - glow[i]) * (aim ? bright : fade);
          if (Math.abs(aim - glow[i]) > 0.02 || Math.abs(wantX - shiftX[i]) + Math.abs(wantY - shiftY[i]) > 0.08) busy = true;
          else glow[i] = aim;
        }
        const crest = shown < 1 ? (1 - shown) * 0.55 : 0, g = glow[i];
        const alpha = clamp((ALPHA[type] * theme.dim + light * 0.8 + crest) * soft[i] * shown * (1 - g) + g);
        const size = SIZE[type] * (1 + light * 1.1) * (1 - g) + g * 2.7 * (1 + light * 0.25);
        const level = Math.min(LEVELS - 1, Math.round(alpha * (LEVELS - 1)));
        if (level) bins[level + (g > 0.12 ? LEVELS : 0)].push(x + shiftX[i], y + shiftY[i], size);
      }
      for (let b = 0; b < bins.length; b++) {
        const bin = bins[b];
        if (!bin.length) continue;
        ctx.fillStyle = `rgba(${b < LEVELS ? theme.dot : theme.lit},${(b % LEVELS) / (LEVELS - 1)})`;
        ctx.beginPath();
        for (let i = 0; i < bin.length; i += 3) {
          const r = bin[i + 2];
          if (r < 1) ctx.rect(bin[i] - r, bin[i + 1] - r, 2 * r, 2 * r);
          else { ctx.moveTo(bin[i] + r, bin[i + 1]); ctx.arc(bin[i], bin[i + 1], r, 0, 6.2832); }
        }
        ctx.fill();
      }

      // You are here: the navigation arrow turns to face the way the route sets off.
      if (route.length > 1) {
        const ahead = route[Math.min(4, route.length - 1)];
        const face = Math.atan2(py(ahead) - py(start), px(ahead) - px(start)) + Math.PI / 2;
        const gapTo = Math.atan2(Math.sin(face - turn), Math.cos(face - turn));
        if (still) turn = face; else { turn += gapTo * Math.min(1, dt * 10); if (Math.abs(gapTo) > 0.01) busy = true; }
        const pop = still ? 1 : clamp(clock / 0.35);
        ctx.save();
        ctx.translate(px(start), py(start)); ctx.rotate(turn); ctx.scale(pop, pop);
        ctx.beginPath(); ctx.moveTo(0, -14); ctx.lineTo(10.5, 11); ctx.lineTo(0, 5.5); ctx.lineTo(-10.5, 11); ctx.closePath();
        ctx.lineJoin = 'round'; ctx.lineWidth = 5; ctx.strokeStyle = theme.edge; ctx.stroke();
        ctx.fillStyle = `rgb(${theme.lit})`; ctx.fill();
        ctx.restore();
      }
      // The destination glides between streets and settles on the dot the route ends at.
      const fx = px(goal) - flag.x, fy = py(goal) - flag.y, ease = still ? 1 : Math.min(1, dt * 15);
      flag.x += fx * ease; flag.y += fy * ease;
      if (Math.abs(fx) + Math.abs(fy) > 0.3) busy = true;
      const arrive = still ? 1 : clamp((clock - INTRO * 0.4) / 0.4);
      if (arrive) {
        ctx.globalAlpha = arrive;
        ctx.beginPath(); ctx.arc(flag.x, flag.y, 10, 0, 6.2832); ctx.fillStyle = theme.edge; ctx.fill();
        ctx.lineWidth = 2.5; ctx.strokeStyle = `rgb(${theme.lit})`; ctx.stroke();
        ctx.beginPath(); ctx.arc(flag.x, flag.y, 4, 0, 6.2832); ctx.fillStyle = theme.pin; ctx.fill();
        ctx.globalAlpha = 1;
      }
      return busy;
    };

    const tick = (now) => {
      frame = 0;
      const dt = last ? Math.min(0.05, (now - last) / 1000) : 1 / 60;
      last = now;
      if (seen && paint(dt)) frame = requestAnimationFrame(tick); else last = 0;
    };
    const wake = () => { if (seen && n && !frame) frame = requestAnimationFrame(tick); };

    const aim = (e) => {
      if (!n) return;
      const b = canvas.getBoundingClientRect();
      mouse.x = e.clientX - b.left; mouse.y = e.clientY - b.top;
      const to = nearest(mouse.x, mouse.y);
      if (to !== goal) travel(to);
    };
    const control = (e) => e.target.closest && e.target.closest('a,button,input');
    host.addEventListener('pointermove', (e) => {
      if (calm.matches) return;
      if (control(e)) { mouse.want = 0; return wake(); }
      aim(e); mouse.want = 1; wake();
    }, { passive: true });
    host.addEventListener('pointerdown', (e) => {
      if (!n || control(e)) return;
      aim(e);
      if (calm.matches) return paint(0);     // reduced motion: the route simply changes
      mouse.want = 1;
      if (waves.length < 4) waves.push({ x: mouse.x, y: mouse.y, t: 0 });
      wake();
    }, { passive: true });
    const leave = () => { mouse.want = 0; if (!calm.matches) wake(); };
    host.addEventListener('pointerleave', leave);
    host.addEventListener('pointercancel', leave);
    host.addEventListener('pointerup', (e) => { if (e.pointerType !== 'mouse') leave(); });

    // Scrolling drags the streets a little further than the blocks, so touch screens see depth too.
    let was = scrollY;
    addEventListener('scroll', () => {
      const by = scrollY - was; was = scrollY;
      if (!seen || calm.matches) return;
      kick = clamp(kick + by * 0.14, -12, 12);
      wake();
    }, { passive: true });

    new IntersectionObserver((es) => {
      seen = es[es.length - 1].isIntersecting;
      if (seen) { build(); calm.matches ? n && paint(0) : wake(); }
    }).observe(host);
    let soon = 0;
    new ResizeObserver(() => { clearTimeout(soon); soon = setTimeout(() => seen && build(), 120); }).observe(host);
    if (document.fonts) document.fonts.ready.then(() => seen && build());
    calm.addEventListener('change', () => { if (n) { layout = ''; build(); } });
  }

  document.querySelectorAll('[data-dots]').forEach((host) => {
    try { mount(host); } catch (error) { host.classList.remove('has-dots'); }
  });
})();
