// Writes the Shield arc's four curves (ShieldArc.lua; Squirt, 28 Dec 2026):
// Media/ArcLeft.tga and Media/ArcRight.tga, a tall crescent for each side of
// your character, and Media/CradleLeft.tga and Media/CradleRight.tga, the
// two halves of the curve under your feet. Plain Node, no packages, the same
// bytes every run.
//
//   node Tools/GenerateArc.mjs
//
// Each is the fill of a StatusBar, which shows only the part of its picture
// up to the bar's value (the rest is cut off, not squashed), so a crescent
// filled bottom to top empties from its top as the shield is used, and each
// cradle half filled from the middle out shrinks in toward the middle. The
// halves are separate files because the bar sets its own picture's edges.
//
// Every pixel is white: the shape is in the alpha alone, so the addon tints
// it. A bright stroke along a circle's edge, thicker in the middle and thin at
// its ends, inside a soft glow.
import { writeFileSync, readFileSync } from 'node:fs';

const smoothstep = t => (t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t));
const CORE = 4.2; // half the stroke's width at its middle, in pixels
const GLOW = 6; // how far the glow reaches past the stroke

// One pixel's alpha: how near the circle's edge it is, thinned toward the
// curve's ends (along is 0 in the middle, 1 at each end).
function stroke(dist, along) {
  const half = CORE * (1 - .55 * along * along);
  const core = smoothstep((half - dist) / 1.4 + .5);
  const glow = .38 * Math.exp(-Math.pow(Math.max(0, dist - half) / GLOW, 2));
  const ends = smoothstep((1 - along) / .12); // the very ends fade out
  return Math.min(1, Math.max(core, glow)) * ends;
}

// The tall crescent on your left: a circle's edge through x 14 at the middle,
// bowing right toward its ends. ArcRight is the same turned round.
const TALL = { w: 64, h: 256 };
function crescent(x, y) {
  const r = 220, cx = 14 + r, cy = TALL.h / 2;
  const dx = x - cx, dy = y - cy;
  const dist = Math.abs(Math.sqrt(dx * dx + dy * dy) - r);
  const along = Math.min(1, Math.abs(dy) / 120);
  return stroke(dist, along);
}

// The cradle under your feet: a circle's edge through y 46 at the middle,
// rising toward its ends, 256 wide, cut down the middle into two 128s.
const WIDE = { w: 256, h: 64 };
function cradle(x, y) {
  const r = 220, cx = WIDE.w / 2, cy = 46 - r;
  const dx = x - cx, dy = y - cy;
  const dist = Math.abs(Math.sqrt(dx * dx + dy * dy) - r);
  const along = Math.min(1, Math.abs(dx) / 120);
  return stroke(dist, along);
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
  const url = new URL(`../Media/${name}`, import.meta.url);
  writeFileSync(url, Buffer.concat([header, pixels]));
  return url;
}

const files = [
  write('ArcLeft.tga', TALL.w, TALL.h, crescent),
  write('ArcRight.tga', TALL.w, TALL.h, (x, y) => crescent(TALL.w - x, y)),
  write('CradleLeft.tga', WIDE.w / 2, WIDE.h, cradle),
  write('CradleRight.tga', WIDE.w / 2, WIDE.h, (x, y) => cradle(x + WIDE.w / 2, y)),
];

// Read each back and prove it.
let failed = 0;
function check(label, ok) {
  if (!ok) failed++;
  console.log(`${ok ? 'ok  ' : 'FAIL'}  ${label}`);
}
for (const url of files) {
  const file = readFileSync(url);
  const w = file.readUInt16LE(12), h = file.readUInt16LE(14);
  const alpha = (x, y) => file[18 + ((h - 1 - y) * w + x) * 4 + 3];
  let lit = 0;
  for (let i = 0; i < w * h; i++) if (file[18 + i * 4 + 3] > 128) lit++;
  const name = url.pathname.split('/').pop();
  check(`${name}: ${w}x${h}, 32 bit, bottom-up, size right`, file.length === 18 + w * h * 4 && file[16] === 32 && file[17] === 8);
  check(`${name}: a stroke drawn (${lit} bright pixels), corners clear`, lit > 200 && [alpha(0, 0), alpha(w - 1, 0), alpha(0, h - 1), alpha(w - 1, h - 1)].every(a => a < 8));
}
const left = readFileSync(files[0]), right = readFileSync(files[1]);
const at = (file, x, y) => file[18 + ((256 - 1 - y) * 64 + x) * 4 + 3];
check('ArcLeft bright at its middle near the left edge', at(left, 14, 128) > 240);
check('ArcRight is ArcLeft turned round', at(right, 49, 128) === at(left, 14, 128) && at(right, 63 - 20, 40) === at(left, 20, 40));
const cl = readFileSync(files[2]), cr = readFileSync(files[3]);
const wide = (file, x, y) => file[18 + ((64 - 1 - y) * 128 + x) * 4 + 3];
check('the cradle halves meet at the middle, bright at the bottom', wide(cl, 127, 46) > 240 && wide(cr, 0, 46) > 240);
if (failed) { console.log(`${failed} failed`); process.exit(1); }
console.log('all good');
