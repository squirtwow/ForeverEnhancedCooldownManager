// Writes the Shield arc's other looks (ShieldArc.lua; Squirt's Gemini design
// sheets, 28 Dec 2026, drawn here as our own shapes): every piece a white
// picture whose shape is in its alpha, so the addon tints it. Plain Node, no
// packages, the same bytes every run.
//
//   node Tools/GenerateShieldLooks.mjs
//
// A piece that drains is a StatusBar's fill, cut off past the shield's value
// (Tools/GenerateArc.mjs explains); a piece that only shows while there's a
// shield (a frame, ticks, a crest) is a StatusBar's fill too, full from 1 up.
// Pieces split into halves drain in toward the middle from both ends.
import { writeFileSync, readFileSync } from 'node:fs';

const smoothstep = t => (t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t));
const clamp = v => (v < 0 ? 0 : v > 1 ? 1 : v);
// A shape's alpha from its distance field (positive inside), with a soft glow outside.
function lit(inside, glow = .32, reach = 5) {
  const core = smoothstep(inside / 1.3 + .5);
  const halo = inside < 0 ? glow * Math.exp(-Math.pow(-inside / reach, 2)) : 0;
  return Math.max(core, halo);
}
// A stroke: how far inside a line of half width `half` a point at `dist` is.
const stroke = (dist, half, glow, reach) => lit(half - dist, glow, reach);
function segDist(px, py, ax, ay, bx, by) {
  const dx = bx - ax, dy = by - ay;
  const t = clamp(((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy));
  return Math.hypot(px - ax - t * dx, py - ay - t * dy);
}
function polyDist(px, py, pts) {
  let d = Infinity;
  for (let i = 0; i < pts.length - 1; i++) d = Math.min(d, segDist(px, py, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1]));
  return d;
}
// A rounded box's distance field, positive inside.
function inBox(x, y, x0, y0, x1, y1, r) {
  const cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, hx = (x1 - x0) / 2 - r, hy = (y1 - y0) / 2 - r;
  const dx = Math.abs(x - cx) - hx, dy = Math.abs(y - cy) - hy;
  return r - (Math.hypot(Math.max(dx, 0), Math.max(dy, 0)) + Math.min(Math.max(dx, dy), 0));
}
// A small repeatable noise, for the smoke.
function hash(x, y) {
  const s = Math.sin(x * 127.1 + y * 311.7) * 43758.5453;
  return s - Math.floor(s);
}
function noise(x, y) {
  const ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy;
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  const a = hash(ix, iy), b = hash(ix + 1, iy), c = hash(ix, iy + 1), d = hash(ix + 1, iy + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}

// The left crescent's circle, as ArcLeft (Tools/GenerateArc.mjs).
const ARC = { cx: 234, cy: 128, r: 220 };

const SHAPES = {
  // 1. Segmented arc: the crescent in chunky pieces.
  SegLeft: [64, 256, (x, y) => {
    const dist = Math.abs(Math.hypot(x - ARC.cx, y - ARC.cy) - ARC.r);
    const t = (y - ARC.cy) / 118;
    if (Math.abs(t) > 1) return 0;
    const phase = (((t + 1) / 2) * 17) % 1;
    const piece = smoothstep((.36 - Math.abs(phase - .5)) / .06 + .5);
    return stroke(dist, 6.5, .3, 5) * piece;
  }],
  // 3 and 10. A ring, cut down the middle; 18 a thinner one.
  RingLeft: [64, 128, (x, y) => stroke(Math.abs(Math.hypot(x - 64, y - 64) - 54), 4.5, .35, 5)],
  RingRight: [64, 128, (x, y) => stroke(Math.abs(Math.hypot(x, y - 64) - 54), 4.5, .35, 5)],
  HaloLeft: [64, 128, (x, y) => stroke(Math.abs(Math.hypot(x - 64, y - 64) - 46), 2.8, .4, 6)],
  HaloRight: [64, 128, (x, y) => stroke(Math.abs(Math.hypot(x, y - 64) - 46), 2.8, .4, 6)],
  // The ring's ticks, every ten degrees, and a faint circle inside them.
  RingTicks: [128, 128, (x, y) => {
    const dx = x - 64, dy = y - 64, r = Math.hypot(dx, dy);
    const a = Math.atan2(dy, dx), step = Math.PI / 18;
    const off = Math.abs(((a / step) % 1 + 1) % 1 - .5) * step * r; // across the nearest tick, in pixels
    const tick = r > 40 && r < 47 ? stroke(Math.abs(off - step * r * .5), .8, 0, 1) : 0;
    return Math.max(tick, .5 * stroke(Math.abs(r - 37), .7, 0, 1));
  }],
  // A heater shield: a bright edge round a softer middle.
  Shield: [64, 64, (x, y) => {
    const half = y < 30 ? 22 : 22 * Math.sqrt(Math.max(0, 1 - Math.pow((y - 30) / 27, 2)));
    const inside = Math.min(half - Math.abs(x - 32), y - 7, 57 - y);
    return Math.max(.55 * lit(inside, 0, 1), stroke(Math.abs(inside - 1.5), 1.6, .3, 4));
  }],
  // 4. Five charges stacked, and the frame round them.
  Charges: [32, 128, (x, y) => {
    let best = -99;
    for (let i = 0; i < 5; i++) best = Math.max(best, inBox(x, y, 6, 8 + i * 23.4, 26, 27 + i * 23.4, 4));
    return lit(best, .3, 3);
  }],
  ChargesFrame: [32, 128, (x, y) => stroke(Math.abs(inBox(x, y, 2.5, 2.5, 29.5, 125.5, 7)), .9, .2, 3)],
  // 5. The HUD arcs' ticks, on the inside of each crescent.
  HudTicksLeft: [64, 256, (x, y) => hudTick(x, y)],
  HudTicksRight: [64, 256, (x, y) => hudTick(64 - x, y)],
  // 6. The runic bar: a bar of diamonds, and its frame.
  RuneBar: [256, 32, (x, y) => {
    const bar = inBox(x, y, 5, 9, 251, 23, 6);
    if (bar < -3) return 0;
    const d = Math.abs(((x - 5) % 24) - 12) + Math.abs(y - 16);
    const rune = d < 6 ? 1 : .55 + .15 * stroke(Math.abs(y - 16), .6, 0, 1);
    return lit(bar, .3, 3) * rune;
  }],
  RuneFrame: [256, 32, (x, y) => stroke(Math.abs(inBox(x, y, 1.5, 4.5, 254.5, 27.5, 9)), 1, .25, 3)],
  // 9. Five crystal shards, the middle one tallest, cut in two.
  ShardsLeft: [128, 64, (x, y) => shard(x, y)],
  ShardsRight: [128, 64, (x, y) => shard(x + 128, y)],
  // 11. The reticle's brackets and its sight.
  BracketLeft: [64, 128, (x, y) => bracket(x, y)],
  BracketRight: [64, 128, (x, y) => bracket(64 - x, y)],
  Reticle: [128, 128, (x, y) => {
    const dx = x - 64, dy = y - 64, r = Math.hypot(dx, dy);
    const a = Math.abs(Math.atan2(dy, dx)) % (Math.PI / 2);
    const gap = Math.abs(a - Math.PI / 4) < .3 ? 0 : 1;
    const ring = stroke(Math.abs(r - 40), .9, .2, 3) * gap;
    const cross = (Math.abs(dx) < 1.6 && Math.abs(dy) > 9 && Math.abs(dy) < 26) || (Math.abs(dy) < 1.6 && Math.abs(dx) > 9 && Math.abs(dx) < 26) ? 1 : 0;
    return Math.max(ring, cross * .9, stroke(r, 1.6, 0, 1));
  }],
  // 13. A waveform of bars, tallest in the middle, cut in two.
  WaveLeft: [128, 64, (x, y) => wave(x, y)],
  WaveRight: [128, 64, (x, y) => wave(x + 128, y)],
  // 15. Double chevrons either side.
  ChevLeft: [64, 64, (x, y) => chevron(x, y)],
  ChevRight: [64, 64, (x, y) => chevron(64 - x, y)],
  // 17. The nameplate bar and its frame.
  PlateBar: [256, 32, (x, y) => lit(inBox(x, y, 3, 10, 253, 22, 6), .25, 3) * (1 - .3 * clamp((y - 10) / 12))],
  PlateFrame: [256, 32, (x, y) => stroke(Math.abs(inBox(x, y, 1, 6.5, 255, 25.5, 9)), .9, .25, 3)],
  // 18. The halo's four points and the dots between them.
  HaloPoints: [128, 128, (x, y) => {
    let best = 0;
    for (let i = 0; i < 4; i++) {
      const a = i * Math.PI / 2, ux = Math.cos(a), uy = Math.sin(a);
      const along = (x - 64) * ux + (y - 64) * uy, across = -(x - 64) * uy + (y - 64) * ux;
      const d = Math.abs(along - 50) / 13 + Math.abs(across) / 5;
      best = Math.max(best, lit((1 - d) * 5, .4, 4));
      const da = a + Math.PI / 4, dot = Math.hypot(x - 64 - Math.cos(da) * 50, y - 64 - Math.sin(da) * 50);
      best = Math.max(best, lit(2.4 - dot, .3, 3));
    }
    return best;
  }],
  // Fire's embers: a soft bright dot.
  Ember: [32, 32, (x, y) => lit(5 - Math.hypot(x - 16, y - 16), .5, 6)],
  // Frost's and Arcane's sparkles: a four-pointed star with a soft middle.
  Sparkle: [32, 32, (x, y) => {
    const dx = Math.abs(x - 16), dy = Math.abs(y - 16);
    const ray = (a, b) => Math.exp(-Math.pow(a / 1.3, 2)) * clamp(1 - b / 15);
    return clamp(Math.max(ray(dx, dy), ray(dy, dx), lit(2.5 - Math.hypot(dx, dy), .5, 4)));
  }],
  // The Shadow colour's smoke: a soft, ragged puff.
  Smoke: [64, 64, (x, y) => {
    const r = Math.hypot(x - 32, y - 32) / 30;
    let n = 0, amp = .55, f = .09;
    for (let i = 0; i < 4; i++) { n += amp * noise(x * f + 17, y * f + 5); amp *= .5; f *= 2.1; }
    return clamp((1 - r * r) * 1.3) * clamp(n * 1.6 - .25);
  }],
};

function hudTick(x, y) {
  const dx = x - ARC.cx, dy = y - ARC.cy, r = Math.hypot(dx, dy);
  const a = Math.atan2(dy, dx), mid = Math.PI;
  let best = 0;
  for (let i = -4; i <= 4; i++) {
    const at = mid + i * .115, long = i === 0 ? 14 : 8;
    const off = Math.abs(((a - at + Math.PI * 3) % (Math.PI * 2)) - Math.PI) * r;
    if (r < ARC.r - 9 && r > ARC.r - 9 - long) best = Math.max(best, stroke(off, .9, 0, 1));
  }
  return best;
}
function shard(x, y) {
  const SHARDS = [[40, 13, 8], [84, 18, 10], [128, 24, 12], [172, 18, 10], [216, 13, 8]];
  let best = 0;
  for (const [cx, h, w] of SHARDS) {
    const d = Math.abs(x - cx) / w + Math.abs(y - 32) / h;
    const inside = (1 - d) * Math.min(w, h);
    const facet = Math.abs(x - cx) < .8 && d < 1 ? .25 : 0;
    best = Math.max(best, Math.min(1, lit(inside, .35, 4) * (.8 + facet)));
  }
  return best;
}
function bracket(x, y) {
  return stroke(polyDist(x, y, [[46, 8], [28, 13], [23, 54], [12, 64], [23, 74], [28, 115], [46, 120]]), 3, .35, 5);
}
function wave(x, y) {
  const col = Math.round((x - 3) / 6) * 6 + 3;
  const d = Math.abs(col - 128) / 128;
  if (d >= 1) return 0;
  const envelope = 1 - Math.pow(d, 1.5);
  const h = 2 + 26 * envelope * (.35 + .65 * Math.abs(Math.sin(col * .21) * Math.sin(col * .047 + 1)));
  return stroke(segDist(x, y, col, 32 - h, col, 32 + h), 1.4, .3, 3);
}
function chevron(x, y) {
  const one = polyDist(x, y, [[38, 10], [18, 32], [38, 54]]), two = polyDist(x, y, [[56, 10], [36, 32], [56, 54]]);
  return stroke(Math.min(one, two), 4.5, .35, 5);
}

// An uncompressed 32 bit TGA, rows from the bottom up (descriptor 0x08), as
// every other picture this addon ships (Tools/GenerateWave.mjs).
function write(name, w, h, alphaAt) {
  const header = Buffer.alloc(18);
  header.writeUInt8(2, 2);
  header.writeUInt16LE(w, 12);
  header.writeUInt16LE(h, 14);
  header.writeUInt8(32, 16);
  header.writeUInt8(0x08, 17);
  const pixels = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) {
    const row = (h - 1 - y) * w * 4;
    for (let x = 0; x < w; x++) {
      const at = row + x * 4;
      pixels[at] = pixels[at + 1] = pixels[at + 2] = 255;
      pixels[at + 3] = Math.max(0, Math.min(255, Math.round(alphaAt(x + .5, y + .5) * 255)));
    }
  }
  const url = new URL(`../Media/${name}.tga`, import.meta.url);
  writeFileSync(url, Buffer.concat([header, pixels]));
  return url;
}

let failed = 0;
const pow2 = n => (n & (n - 1)) === 0;
for (const [name, [w, h, alphaAt]] of Object.entries(SHAPES)) {
  const file = readFileSync(write(name, w, h, alphaAt));
  let lit = 0;
  for (let i = 0; i < w * h; i++) if (file[18 + i * 4 + 3] > 128) lit++;
  const ok = file.length === 18 + w * h * 4 && pow2(w) && pow2(h) && lit > 20;
  if (!ok) failed++;
  console.log(`${ok ? 'ok  ' : 'FAIL'}  ${name}.tga ${w}x${h}, ${lit} bright pixels`);
}
if (failed) { console.log(`${failed} failed`); process.exit(1); }
console.log('all good');
