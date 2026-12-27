// Turns Squirt's Gemini pictures (28 Dec 2026: a wing, an orb's fill and
// shell, a crest's frame and shield, each glowing on plain black) into the
// Shield arc's painted pieces (ShieldArc.lua). The pictures are his; this
// only cuts each one out.
//
//   node Tools/ImportShieldArt.mjs <folder> [suffix] [grey|colour]
//
//   the gold set:   node Tools/ImportShieldArt.mjs <...>/gemini
//   a mage's set:   node Tools/ImportShieldArt.mjs <...>/arcane _Arcane colour
//
// The folder holds wing, orb-fill, orb-shell, crest-frame and crest-shield
// (.webp or .png). Needs ffmpeg on the PATH to read them. Black becomes
// see-through, alpha from each pixel's brightness so the glow fades softly.
// "grey" (the gold set) turns the colour into grey shading for the addon to
// paint any colour; "colour" (the mages' sets) keeps the picture's own.
// Each piece is cut to the square round what's lit, the same square for the
// orb's fill and shell so they line up. The crest's shield is fitted into
// its frame's empty middle, found here, and the fit printed for ShieldArc.lua's S.CREST.
import { execFileSync } from 'node:child_process';
import { existsSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const folder = process.argv[2];
const suffix = process.argv[3] || '';
const colour = process.argv[4] === 'colour';
if (!folder) throw new Error('Pass the folder with the pictures');
const SIZE = 1024;

function read(name) {
  const file = ['webp', 'png'].map(kind => join(folder, `${name}.${kind}`)).find(existsSync);
  if (!file) throw new Error(`${folder}: no ${name}.webp or .png`);
  const raw = execFileSync('ffmpeg', ['-v', 'error', '-i', file, '-vf', `scale=${SIZE}:${SIZE}`, '-f', 'rawvideo', '-pix_fmt', 'rgba', '-'],
    { maxBuffer: SIZE * SIZE * 4 + 1024 });
  if (raw.length !== SIZE * SIZE * 4) throw new Error(`${name}: read ${raw.length} bytes`);
  return raw;
}
const bright = (img, i) => Math.max(img[i], img[i + 1], img[i + 2]);
// The box round everything lit (brighter than the black's own noise).
function bounds(img, floor = 28) {
  let x0 = SIZE, y0 = SIZE, x1 = 0, y1 = 0;
  for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) {
    if (bright(img, (y * SIZE + x) * 4) > floor) { x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y); }
  }
  return { x0, y0, x1, y1 };
}
function square(b, margin = 1.04) {
  const cx = (b.x0 + b.x1) / 2, cy = (b.y0 + b.y1) / 2;
  const side = Math.max(b.x1 - b.x0, b.y1 - b.y0) * margin;
  return { x: cx - side / 2, y: cy - side / 2, side };
}
// The dark middle of the crest's frame: everything dark joined to the
// picture's middle, as a box.
function hole(img, floor = 40) {
  const seen = new Uint8Array(SIZE * SIZE), stack = [(SIZE / 2) * SIZE + SIZE / 2];
  let x0 = SIZE, y0 = SIZE, x1 = 0, y1 = 0;
  while (stack.length) {
    const at = stack.pop();
    if (seen[at]) continue;
    seen[at] = 1;
    if (bright(img, at * 4) > floor) continue;
    const x = at % SIZE, y = Math.floor(at / SIZE);
    x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y);
    if (x > 0) stack.push(at - 1);
    if (x < SIZE - 1) stack.push(at + 1);
    if (y > 0) stack.push(at - SIZE);
    if (y < SIZE - 1) stack.push(at + SIZE);
  }
  return { x0, y0, x1, y1 };
}
// One piece: the square cut from the picture, averaged down to out x out.
function piece(img, sq, out, mirror = false) {
  const px = new Float64Array(out * out * 4);
  const step = sq.side / out;
  for (let oy = 0; oy < out; oy++) for (let ox = 0; ox < out; ox++) {
    let r = 0, g = 0, b = 0, n = 0;
    for (let sy = 0; sy < step; sy += Math.max(1, step / 4)) for (let sx = 0; sx < step; sx += Math.max(1, step / 4)) {
      const x = Math.floor(sq.x + ox * step + sx), y = Math.floor(sq.y + oy * step + sy);
      if (x < 0 || y < 0 || x >= SIZE || y >= SIZE) { n++; continue; }
      const i = (y * SIZE + x) * 4;
      r += img[i]; g += img[i + 1]; b += img[i + 2]; n++;
    }
    const at = (oy * out + (mirror ? out - 1 - ox : ox)) * 4;
    px[at] = r / n; px[at + 1] = g / n; px[at + 2] = b / n;
  }
  let top = 1;
  for (let i = 0; i < out * out; i++) top = Math.max(top, Math.max(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]));
  const tga = Buffer.alloc(18 + out * out * 4);
  tga.writeUInt8(2, 2);
  tga.writeUInt16LE(out, 12);
  tga.writeUInt16LE(out, 14);
  tga.writeUInt8(32, 16);
  tga.writeUInt8(0x08, 17);
  for (let y = 0; y < out; y++) for (let x = 0; x < out; x++) {
    const i = (y * out + x) * 4, m = Math.max(px[i], px[i + 1], px[i + 2]);
    const t = Math.max(0, Math.min(1, (m - 14) / (colour ? 70 : 90)));
    const alpha = Math.round(255 * t * t * (3 - 2 * t));
    const at = 18 + ((out - 1 - y) * out + x) * 4;
    if (colour) {
      // Its own colour at full strength (the alpha carries how bright it was).
      const lift = m > 0 ? Math.min(255 / m, 4) : 0;
      tga[at] = Math.min(255, Math.round(px[i + 2] * lift));
      tga[at + 1] = Math.min(255, Math.round(px[i + 1] * lift));
      tga[at + 2] = Math.min(255, Math.round(px[i] * lift));
    } else {
      const lum = .3 * px[i] + .59 * px[i + 1] + .11 * px[i + 2];
      tga[at] = tga[at + 1] = tga[at + 2] = Math.min(255, Math.round((lum / top) * 255 * 1.25));
    }
    tga[at + 3] = alpha;
  }
  return tga;
}
function save(name, tga) {
  writeFileSync(new URL(`../Media/${name}${suffix}.tga`, import.meta.url), tga);
  console.log(`Media/${name}${suffix}.tga`);
}

const wing = read('wing');
const wingSq = square(bounds(wing));
save('Wing', piece(wing, wingSq, 256));
save('WingRight', piece(wing, wingSq, 256, true));

const fill = read('orb-fill'), shell = read('orb-shell');
const a = bounds(fill), b = bounds(shell);
const orbSq = square({ x0: Math.min(a.x0, b.x0), y0: Math.min(a.y0, b.y0), x1: Math.max(a.x1, b.x1), y1: Math.max(a.y1, b.y1) });
save('OrbFill', piece(fill, orbSq, 256));
save('OrbShell', piece(shell, orbSq, 256));

const frame = read('crest-frame'), shield = read('crest-shield');
const frameSq = square(bounds(frame));
save('CrestFrame', piece(frame, frameSq, 256));
const shieldBox = bounds(shield), shieldSq = square(shieldBox);
save('CrestShield', piece(shield, shieldSq, 128));
// The fit, in the frame picture's own 256 units: the shield's square big
// enough that its lit height fills the hole's, centred on the hole, as how
// far its middle sits below the frame's.
const gap = hole(frame), unit = 256 / frameSq.side;
const holeH = (gap.y1 - gap.y0) * unit, holeY = ((gap.y0 + gap.y1) / 2 - frameSq.y) * unit;
const litShare = (shieldBox.y1 - shieldBox.y0) / shieldSq.side;
const size = holeH * .97 / litShare, below = holeY - 128;
console.log(`S.CREST["${suffix}"] = { ${size.toFixed(1)}, ${below.toFixed(1)} } -- hole ${JSON.stringify(gap)}`);
