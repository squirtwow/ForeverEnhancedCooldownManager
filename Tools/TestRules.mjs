// Rules read straight from the addon's source, beside the mock-game tests:
// Edit Mode and Blizzard's panels are never opened from addon code (only a
// click on the Raid Timers page's secure button runs the game's own
// /editmode), and the only sizes set on Blizzard's frames are Raid Timers'
// (one scale call, for the countdown, and one text height call, for raid
// warning lines). Tools/TestSkin.lua and Tools/TestRaidTimers.lua check what
// those calls do; this checks there are no others. Also: the .toc loads every
// file once, in order, and the Cooldown pulse only hands cooldowns on (it
// never reads one's times, only whether it's on hold) and never takes the
// mouse but for the box that moves it. And the pulse's link with Forever
// Enhanced Cooldown Pulse: one shared global, made only when missing, its
// code the same as that addon's Link.lua when it's beside this one. And no
// option marked experimental. And the generated consumable buffs are one
// sorted list with a spell ID each.
// Run with: node --test Tools/TestRules.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync } from 'node:fs';

const root = new URL('../', import.meta.url);
const files = readdirSync(root).filter(name => name.endsWith('.lua'));
// Code without its comments, so notes about these calls don't count.
const bare = text => text.replace(/--\[\[[\s\S]*?\]\]/g, '').replace(/--[^\n]*/g, '');
const code = Object.fromEntries(files.map(name => [name, bare(readFileSync(new URL(name, root), 'utf8'))]));
const count = (text, pattern) => (text.match(pattern) || []).length;
const where = pattern => files.filter(name => pattern.test(code[name]));

test('the addon files are all read', () => {
  assert.ok(files.includes('RaidTimers.lua') && files.includes('RaidTimersPage.lua') && files.length >= 20);
});

test('the .toc loads every file once, each after what it needs', () => {
  const toc = readFileSync(new URL('ForeverEnhancedCooldownManager.toc', root), 'utf8').split(/\r?\n/)
    .filter(line => line.endsWith('.lua'));
  assert.deepEqual([...toc].sort(), [...files].sort(), 'every .lua file in the folder, and no other');
  assert.equal(new Set(toc).size, toc.length, 'each once');
  const at = name => toc.indexOf(name);
  // The pulse watches with the bars' spell list; its page follows Raid Timers' under More, both before the window.
  assert.ok(at('Spells.lua') < at('Pulse.lua') && at('Bars.lua') < at('Pulse.lua'), 'Pulse.lua after Spells.lua and Bars.lua');
  // A share string's keys are checked with Spells.lua's own reading of a pinned key.
  assert.ok(at('Spells.lua') < at('ProfileShare.lua'), 'ProfileShare.lua after Spells.lua');
  // The bars read which forms can cast what (Forms.lua's data) as they load.
  assert.ok(at('Forms.lua') >= 0 && at('Forms.lua') < at('Bars.lua'), 'Forms.lua before Bars.lua');
  assert.ok(at('RaidTimersPage.lua') < at('PulsePage.lua') && at('PulsePage.lua') < at('Window.lua'),
    'PulsePage.lua after RaidTimersPage.lua, before Window.lua');
  // The Totems bar lays its spots out with the bars' and adds the Buffs bar's slots; its page follows the pulse's.
  assert.ok(at('Pulse.lua') < at('Totems.lua') && at('Buffs.lua') < at('Totems.lua'), 'Totems.lua after Pulse.lua and Buffs.lua');
  assert.ok(at('PulsePage.lua') < at('TotemsPage.lua') && at('TotemsPage.lua') < at('Window.lua'),
    'TotemsPage.lua after PulsePage.lua, before Window.lua');
  // The Resource fill draws on your bars' icons, so it loads after them; its page follows the Totems one under More.
  assert.ok(at('Bars.lua') < at('Fill.lua') && at('Fill.lua') < at('Window.lua'), 'Fill.lua after Bars.lua, before Window.lua');
  // Its fill on your action bars is drawn by Fill.lua, so it loads after it.
  assert.ok(at('Fill.lua') < at('FillBars.lua') && at('FillBars.lua') < at('Window.lua'),
    'FillBars.lua after Fill.lua, before Window.lua');
  assert.ok(at('TotemsPage.lua') < at('FillPage.lua') && at('FillPage.lua') < at('Window.lua'),
    'FillPage.lua after TotemsPage.lua, before Window.lua');
  // The DoTs part reads which spells are DoTs from the bars' own spell data,
  // so it loads after them; the band it draws loads after the part itself,
  // and its page follows the Resource fill's under More.
  assert.ok(at('Bars.lua') < at('Dots.lua') && at('Dots.lua') < at('DotsBand.lua') && at('DotsBand.lua') < at('Window.lua'),
    'Dots.lua after Bars.lua, DotsBand.lua after it, both before Window.lua');
  assert.ok(at('FillPage.lua') < at('DotsPage.lua') && at('DotsPage.lua') < at('Window.lua'),
    'DotsPage.lua after FillPage.lua, before Window.lua');
  // The combo points' Set up pop-up: after the pages, before the window that opens it (it uses the theme).
  assert.ok(at('Theme.lua') < at('ComboSetUp.lua') && at('TotemsPage.lua') < at('ComboSetUp.lua')
    && at('ComboSetUp.lua') < at('ProfileShare.lua') && at('ComboSetUp.lua') < at('Window.lua'),
    'ComboSetUp.lua after TotemsPage.lua, before ProfileShare.lua and Window.lua');
  assert.equal(at('Core.lua'), 0, 'Core.lua first');
});

test('the Cooldown pulse hands cooldowns on, never reads one, and takes no mouse but to move it', () => {
  const pulse = code['Pulse.lua'];
  // A duration object or a cooldown frame is never asked anything.
  for (const pattern of [/IsActive/, /IsZero/, /GetRemaining/, /GetElapsed/, /GetTotal/, /Evaluate/, /GetCooldownTimes/,
    /GetCooldownDuration\b/, /cooldown:IsShown/, /cooldown:IsVisible/, /startTime/, /modRate/, /isActive/]) {
    assert.equal(pattern.test(pulse), false, `${pattern} in Pulse.lua`);
  }
  // Two plain questions, whether a spell's cooldown is on hold and whether
  // it's only the global cooldown: only those two fields, never secret
  // (SpellSharedDocumentation.lua), are read, and nothing else of it.
  assert.equal(count(pulse, /GetSpellCooldown\(/g), 1, 'C_Spell.GetSpellCooldown, once');
  assert.equal(count(pulse, /C_Spell\.GetSpellCooldown and C_Spell\.GetSpellCooldown\(watch\.spellID\)/g), 1);
  assert.deepEqual([...new Set(pulse.match(/\binfo\.\w+/g))].sort(), ['info.isEnabled', 'info.isOnGCD'],
    'only isEnabled and isOnGCD are read');
  assert.equal(count(pulse, /GetSpellCooldownDuration\(watch\.spellID, true\)/g), 1, 'asked for once, without the global cooldown');
  assert.equal(count(pulse, /SetCooldownFromDurationObject\(duration\)/g), 1, 'and handed straight on');
  // The one frame that takes the mouse: the box that moves it.
  assert.equal(count(pulse, /EnableMouse\(true\)/g), 1);
  assert.match(pulse, /mover = CreateFrame\("Frame", "FECMPulseMover", UIParent, "BackdropTemplate"\)[\s\S]*?mover:EnableMouse\(true\)/);
  assert.equal(count(pulse, /EnableMouse\(false\)/g), 7,
    "the pulse, its icon (the proc pulses' too), the watchers and their frame, and the procs' container, frames and the game's icons");
  assert.match(pulse, /local function ProcLook\(slot\)\r?\n\s+return function\(button\)\r?\n\s+button:EnableMouse\(false\)/,
    "a proc's icon, in the middle of your screen while the proc is up, never takes the mouse");
  assert.deepEqual(where(/FECMPulse\b/), ['Pulse.lua']);
});

// The proc pulses' animation is the game's to play once handed over, so
// nothing of the addon's may run as it plays: no script is set or hooked in
// the Procs section but on the hush's own frame (Watch: a frame of the
// addon's, hearing events and the interface coming back), and the only
// alpha set there is each texture's 0 before the hand-off and the
// container's see-through, through pcall (Fade). Tools/TestPulse.lua checks
// the same on the mock game.
test('the proc pulses hand the game an animation with no scripts, and never set its alpha after', () => {
  const pulse = code['Pulse.lua'];
  const start = pulse.indexOf('P.PROCS = {'), end = pulse.indexOf('function P:ProcReport');
  assert.ok(start > 0 && end > start, 'the Procs section found');
  const procs = pulse.slice(start, end);
  assert.deepEqual(procs.match(/\w*:(SetScript|HookScript)\([^,]*/g), ['watch:SetScript("OnEvent"', 'watch:SetScript("OnShow"'],
    "no script set or hooked but the hush's own frame's");
  assert.match(procs, /local watch = CreateFrame\("Frame", nil, UIParent\)/, "the hush's frame is the addon's own");
  assert.deepEqual(procs.match(/\w*:SetAlpha\w*\([^)]*\)/g), ['texture:SetAlpha(0)'], "only each texture's 0, before the hand-off");
  assert.deepEqual(procs.match(/(?:pcall\()?[\w.:]*SetAlpha\b[^)]*\)/g), ['texture:SetAlpha(0)', 'pcall(procs.container.SetAlpha, procs.container, alpha)'],
    "and the container's see-through, through pcall");
  const look = procs.slice(procs.indexOf('local function ProcLook'), procs.indexOf('local function Container'));
  assert.ok(look.indexOf('texture:SetAlpha(0)') < look.indexOf('AddAuraShownAnimation'), 'set before the hand-off');
  assert.equal(count(procs, /pcall\(button\.AddAuraShownAnimation, button, group\)/g), 1, 'handed once, through pcall');
  // Never a key written on the game's icon or container.
  assert.deepEqual(procs.match(/\b(button|container)\.\w+\s*=[^=]/g), null, "nothing written on the game's icon or container");
});

// P.PROCS's block, from "P.PROCS = {" to its closing brace: each line
// trimmed, comments already gone.
function procsBlock(text) {
  const lines = text.split(/\r?\n/);
  const start = lines.findIndex(line => line.startsWith('P.PROCS = {'));
  const end = lines.findIndex((line, i) => i > start && line.trimEnd() === '}');
  return start >= 0 && end > start ? lines.slice(start, end + 1).map(line => line.trim()).filter(Boolean) : null;
}
const pulseFile = new URL('../../ForeverEnhancedCooldownPulse/Pulse.lua', import.meta.url);
const theirProcs = existsSync(pulseFile) ? procsBlock(bare(readFileSync(pulseFile, 'utf8'))) : null;

test('the proc list is the same as Forever Enhanced Cooldown Pulse\'s, when it\'s there',
  { skip: !existsSync(pulseFile) ? 'not beside this addon' : !theirProcs && 'no proc list there yet' }, () => {
    const ours = procsBlock(code['Pulse.lua']);
    assert.ok(ours && ours.length > 9, 'ours found, a line for each class');
    assert.deepEqual(ours, theirProcs, 'line for line');
  });

// A class line's spell IDs, by class token ("WARLOCK = { { 17941 }, ... },").
function classIDs(lines) {
  const found = {};
  for (const line of lines) {
    const named = line.match(/^([A-Z]+)\s*=\s*(.*)$/);
    if (named) found[named[1]] = (named[2].match(/\d+/g) || []).map(Number);
  }
  return found;
}

// The pulse's list is built from the Buffs bar's own (Spells.lua S.PROCS)
// plus the passive buffs that qualify, so every proc on a Buffs bar pulses
// too once it's ticked. A warlock's Shadow and Flame (26 Nov 2026) are named
// by their talent's text alone, so they are only ever in these lists by hand.
test("the Buffs bar's procs are all in the pulse's proc list", () => {
  const lines = code['Spells.lua'].split(/\r?\n/);
  const start = lines.findIndex(line => line.startsWith('local PROCS = {'));
  const end = lines.findIndex((line, i) => i > start && line.trimEnd() === '}');
  assert.ok(start >= 0 && end > start, "the Buffs bar's proc list found");
  const ours = classIDs(lines.slice(start + 1, end).map(line => line.trim()));
  const pulse = classIDs((procsBlock(code['Pulse.lua']) || []).slice(1, -1));
  assert.equal(Object.keys(ours).length, 9, 'a line for each class');
  for (const [token, ids] of Object.entries(ours)) {
    assert.ok(ids.length > 0, `${token} has a proc`);
    for (const id of ids) assert.ok((pulse[token] || []).includes(id), `${token}'s ${id} is in the pulse's list`);
  }
  assert.deepEqual(ours.WARLOCK, [17941, 1293816, 426311], "a warlock's Shadow Trance, Shadow and Flame");
  // Victorious, the 20 second buff a kill gives that lets Victory Rush be
  // used (a player's ask, 2 Dec 2026): its trigger 402974 is hidden.
  assert.deepEqual(ours.WARRIOR, [12966, 12880, 402975], "a warrior's Flurry, Enrage and Victorious");
});

test('nothing opens Edit Mode, a panel or Cooldown Settings from addon code', () => {
  for (const pattern of [/ShowUIPanel/, /HideUIPanel/, /EnterEditMode/, /ExitEditMode/, /C_EditMode/, /CooldownViewerSettings/,
    /OpenToCategory/, /RunMacroText/, /SlashCmdList\s*(\.\s*EDITMODE|\[\s*["']EDITMODE)/, /ChatEdit_SendText/]) {
    assert.deepEqual(where(pattern), [], `${pattern} in addon code`);
  }
  // Blizzard's Edit Mode frame is only watched: hooked and asked whether it
  // shows (Bars.lua), and asked whether it shows after a click on the Raid
  // Timers page's secure button, to close the window over it.
  assert.deepEqual(where(/EditModeManagerFrame/).sort(), ['Bars.lua', 'RaidTimersPage.lua']);
  const calls = code['Bars.lua'].match(/\beditor:(\w+)/g);
  assert.deepEqual([...new Set(calls)].sort(), ['editor:HookScript', 'editor:IsShown']);
  const page = code['RaidTimersPage.lua'];
  assert.equal(count(page, /EditModeManagerFrame/g), 1);
  assert.match(page, /local editor = _G\.EditModeManagerFrame\r?\n/);
  assert.deepEqual([...new Set(page.match(/\beditor\b\s*[:.[]\s*\w*/g))], ['editor:IsShown'], 'only asked whether it shows');
  assert.equal(count(page, /\beditor\s*=[^=]/g), 1, 'set once, from Blizzard\'s, and never written on');
});

test('/editmode runs only from the secure button, a click of yours', () => {
  assert.deepEqual(where(/\/editmode/i).sort(), ['RaidTimersPage.lua']);
  const page = code['RaidTimersPage.lua'];
  assert.equal(count(page, /SetAttribute\("macrotext", "\/editmode"\)/g), 1);
  assert.equal(count(page, /"\/editmode"/g), 1, 'only as the macro text');
  assert.equal(count(page, /SetAttribute\("type", "macro"\)/g), 1);
  // One secure button, UIParent's (never a child of the window).
  assert.deepEqual(where(/SecureActionButtonTemplate|SecureActionButton|SecureHandler|SecureFrameTemplate/), ['BarExtras.lua', 'RaidTimersPage.lua']);
  assert.equal(count(page, /CreateFrame\("Button", "FECMEditModeButton", UIParent, "SecureActionButtonTemplate"\)/g), 1);
  assert.equal(count(page, /SecureActionButtonTemplate/g), 1);
});

test('the only sizes set on Blizzard\'s frames are Raid Timers\' own two calls', () => {
  const timers = code['RaidTimers.lua'];
  assert.equal(count(timers, /:SetScale\(/g), 1, 'one scale call, in Resize');
  assert.match(timers, /local function Resize\(region, scale\)[\s\S]*?region:SetScale\(scale\)[\s\S]*?\nend/);
  // Resize is used only for the countdown's bar and big digits.
  const uses = timers.match(/Resize\(([^)]*)\)/g).filter(use => !use.startsWith('Resize(region'));
  assert.deepEqual(uses.map(use => use.replace(/,.*$/, '')).sort(),
    ['Resize(timer.bar', 'Resize(timer.digit1', 'Resize(timer.digit2'].sort());
  assert.equal(count(timers, /:SetTextHeight\(/g), 1, 'one text height call, in Height');
  assert.match(timers, /local function Height\(line, scale\)[\s\S]*?line:SetTextHeight\(height \* scale\)[\s\S]*?\nend/);
  // Nowhere else in the addon.
  assert.deepEqual(where(/SetTextHeight/), ['RaidTimers.lua']);
  // No other way to size anything: text scale, font height, ignoring the parent's scale.
  assert.deepEqual(where(/SetTextScale|SetFontHeight|SetIgnoreParentScale/), []);
  // The only other scale call is on the addon's own frame, its Buffs bar's
  // container (B:SetScale is the addon's own All bars size, in Bars.lua),
  // and the Totems page's preview, drawn smaller to fit its box (its own frame).
  // And Window size (a player's ask): the /ccm window, its small strip and its
  // link box (Window.lua), and the addon's own tooltip (Theme.lua), all the
  // addon's own frames.
  assert.deepEqual(where(/(?<!\bB):SetScale\(/).sort(), ['Buffs.lua', 'RaidTimers.lua', 'Theme.lua', 'TotemsPage.lua', 'Window.lua']);
  assert.equal(count(code['TotemsPage.lua'], /:SetScale\(/g), 1, 'one scale call on the Totems page');
  assert.match(code['TotemsPage.lua'], /self\.preview:SetScale\(scale\)/, 'on its own preview');
  const windowScales = code['Window.lua'].match(/[\w.]+:SetScale\(/g).map(call => call.replace(/:SetScale\($/, '')).sort();
  assert.deepEqual(windowScales, ['copyBox', 'copyBox', 'strip', 'window', 'window', 'window.small'],
    'Window.lua scales only the window, its small strip and its link box');
  assert.equal(count(code['Theme.lua'], /:SetScale\(/g), 1, 'one scale call in Theme.lua');
  assert.match(code['Theme.lua'], /tip:SetScale\(/, 'on its own tooltip');
});

test("the DoTs band is the only file that reaches for Blizzard's target frame or a nameplate", () => {
  // Every line of the DoTs part that touches a frame of Blizzard's lives in
  // DotsBand.lua, so that rule can be read in one file. (RaidTimers.lua's boss
  // frames are its own, by name, and are checked in its own suite.) Beside it
  // BarExtras.lua finds your focus's nameplate for a bar to sit by: it only
  // asks the plate whether it's forbidden and anchors the bar to it.
  assert.deepEqual(where(/_G\.TargetFrame|C_NamePlate/), ['BarExtras.lua', 'DotsBand.lua']);
  const extras = code['BarExtras.lua'];
  assert.equal(count(extras, /_G\.TargetFrame/g), 0, 'no target frame in BarExtras.lua');
  assert.deepEqual([...new Set((extras.match(/\bplate[:.]([A-Z]\w*)/g) || []).map(call => call.replace(/^plate[:.]/, '')))].sort(),
    ['IsForbidden'], 'BarExtras.lua only asks a plate whether it is forbidden');
  assert.match(extras, /bar:SetPoint\(side\[1\], plate, side\[2\]/, 'and anchors the bar (its own frame) to it');
  // And what it does with what it finds is read it. This is every call and
  // every method name it looks for on the frame, its health bar, its portrait,
  // the bar's own fill, a plate and a plate's unit frame. GetChildren is a read
  // as well: it is how the health bar is found on a plate whose shape this does
  // not know by name, which is what a plate another addon has restyled is.
  // GetAlpha, GetFrameStrata, GetName and GetParent are reads too (27 Nov
  // 2026): whether a bar is really drawn (EraUI's look fades Blizzard's to 0),
  // where ours must sit above a restyled plate's bar, and /ccm debug's report.
  const asked = (code['DotsBand.lua'].match(/\b(?:frame|bar|portrait|fill|plate|unit)[:.]([A-Z]\w*)/g) || [])
    .map(call => call.replace(/^[a-z]+[:.]/, ''));
  assert.deepEqual([...new Set(asked)].sort(),
    ['CreateTexture', 'GetAlpha', 'GetChildren', 'GetFrameLevel', 'GetFrameStrata', 'GetName', 'GetParent', 'GetStatusBarTexture',
      'GetWidth', 'IsShown', 'IsVisible'],
    'reads only: nothing of Blizzard\'s is ever set');
});

// The pulse link's shared part, from "local link = _G.ForeverPulseLink" to
// the end of the block that puts its functions in: each line trimmed, blank
// ones left out, and each copy's name for its version number made the same.
function linkBlock(text, version) {
  const lines = text.split(/\r?\n/);
  const start = lines.findIndex(line => line.startsWith('local link = _G.ForeverPulseLink'));
  const open = lines.findIndex((line, i) => i > start && line.startsWith('if type(link.version)'));
  const end = lines.findIndex((line, i) => i > open && line.trimEnd() === 'end');
  assert.ok(start >= 0 && open > start && end > open, 'the link\'s shared part found');
  return lines.slice(start, end + 1).map(line => line.trim().split(version).join('VERSION')).filter(Boolean);
}
const pulseLink = new URL('../../ForeverEnhancedCooldownPulse/Link.lua', import.meta.url);

test('the pulse link: one shared global, made only when missing, its functions only from a newer version', () => {
  const pulse = code['Pulse.lua'];
  assert.deepEqual(where(/ForeverPulseLink/), ['Pulse.lua'], 'only the pulse uses it');
  assert.match(pulse, /local link = _G\.ForeverPulseLink\r?\nif type\(link\) ~= "table" then\r?\n\s+link = \{\}\r?\n\s+_G\.ForeverPulseLink = link\r?\nend/,
    'made only when missing, never replaced');
  assert.equal(count(pulse, /_G\.ForeverPulseLink\s*=/g), 1, 'set in one place');
  assert.match(pulse, /local LINK_VERSION = 1\b/);
  assert.match(pulse, /local LINK_RANK = 2\b/, 'rank 2: with both on, this one wins');
  const block = linkBlock(pulse, 'LINK_VERSION');
  assert.equal(block[3 + block.indexOf('if type(link) ~= "table" then')], 'end');
  assert.ok(block.includes('if type(link.version) ~= "number" or link.version < VERSION then'), 'its functions only from a newer version');
  for (const name of ['Register(key, owner)', 'Notify(from)', 'Runner()']) {
    assert.ok(block.includes(`function link:${name}`), `link:${name} in the shared part`);
  }
  // Registered once, by its folder name, as the contract has it.
  assert.equal(count(pulse, /pcall\(link\.Register, link, ADDON, \{/g), 1);
  assert.match(pulse, /local ADDON, ns = \.\.\./);
});

test('the pulse link is the same code as Forever Enhanced Cooldown Pulse\'s Link.lua, when it\'s there',
  { skip: !existsSync(pulseLink) && 'not beside this addon' }, () => {
    const theirs = bare(readFileSync(pulseLink, 'utf8'));
    const ours = code['Pulse.lua'];
    assert.deepEqual(linkBlock(ours, 'LINK_VERSION'), linkBlock(theirs, 'L.VERSION'), 'the shared part matches, line for line');
    assert.equal(theirs.match(/L\.VERSION = (\d+)/)[1], ours.match(/local LINK_VERSION = (\d+)/)[1], 'the same version');
    // That addon knows this one by its folder name and rank, and ranks itself lower.
    assert.match(theirs, /L\.MANAGER = "ForeverEnhancedCooldownManager"/);
    const rank = Number(ours.match(/local LINK_RANK = (\d+)/)[1]);
    assert.equal(Number(theirs.match(/L\.MANAGER_RANK = (\d+)/)[1]), rank, 'this one\'s rank as that one expects it');
    assert.ok(Number(theirs.match(/L\.RANK = (\d+)/)[1]) < rank, 'that one\'s rank lower, so this one wins with both on');
  });

// Never the game's tooltip: an addon writing into it taints it, and in
// Forever it then breaks on your hidden health every frame it shows a player
// (thousands of errors, 2026-10-06). The addon's own (Theme.lua T:ShowTip).
// Every way in: GameTooltip and its helpers (GameTooltip_SetDefaultAnchor),
// the one the game picks (GetAppropriateTooltip), and the item, comparison,
// embedded and shared ones.
test("never the game's tooltip", () => {
  const ways = [/\bGameTooltip/, /GetAppropriateTooltip/, /ItemRefTooltip/, /ShoppingTooltip/, /EmbeddedItemTooltip/,
    /SharedTooltip/, /TooltipDataProcessor/, /\bTooltipUtil\b/, /NamePlateTooltip/, /\b\w*Tooltip_\w+\s*\(/];
  for (const pattern of ways) assert.deepEqual(where(pattern), [], `${pattern} in addon code`);
  // What the old rule (\bGameTooltip\b) let through is caught now.
  for (const sample of ['GameTooltip_SetDefaultAnchor(tip, UIParent)', 'GetAppropriateTooltip():SetOwner(self)', 'ItemRefTooltip:Hide()']) {
    assert.ok(ways.some(pattern => pattern.test(sample)), sample);
  }
});

// The game's settings (CVars) are only ever changed by a click of yours: the
// Turn on buttons for Blizzard's Cooldown Manager and Personal Resource
// Display (Window.lua), the Layout page's display tick, turning your bars
// on or off (ns.SetBars, Core.lua: Blizzard's Cooldown Manager goes the other
// way), and an import with its look of a string shared with the display off
// (ProfileShare.lua, after its question says so), through ns.TurnOn and
// ns.TurnOff (Core.lua), which only ever set those two.
// Tools/TestBars.lua checks nothing is written as the addon loads.
test("the game's settings change only through ns.TurnOn and ns.TurnOff, from your clicks", () => {
  const writers = /\b(SetCVar\w*|ConsoleExec|RegisterCVar|SetCVarToDefault|ResetTestCVars)\b/;
  assert.deepEqual(where(writers), ['Core.lua'], 'files writing CVars');
  const core = code['Core.lua'];
  const body = name => core.match(new RegExp(`\\nfunction ns\\.${name}\\(cvar\\)\\r?\\n([\\s\\S]*?)\\r?\\nend\\r?\\n`))?.[1] ?? '';
  const on = body('TurnOn'), off = body('TurnOff');
  assert.equal(count(on, /pcall\(C_CVar\.SetCVar, cvar, "1"\)/g), 1, 'TurnOn sets the one it is given to 1');
  assert.equal(count(off, /pcall\(C_CVar\.SetCVar, cvar, "0"\)/g), 1, 'TurnOff sets it to 0');
  assert.ok(/InCombatLockdown\(\)/.test(on) && /InCombatLockdown\(\)/.test(off), 'never in a fight');
  const outside = core.replace(on, '').replace(off, '');
  assert.equal(count(outside, new RegExp(`${writers.source}\\s*[,(]`, 'g')), 0, 'no CVar written anywhere else in Core.lua');
  // Who asks, and for what: the switches, each a click of yours.
  const calls = files.flatMap(name => [...code[name].matchAll(/(?<!function )ns\.(TurnOn|TurnOff)\(([^)]*)\)/g)]
    .map(match => `${name} ${match[1]}(${match[2]})`)).sort();
  assert.deepEqual(calls, ['Core.lua TurnOff("cooldownViewerEnabled")', 'Core.lua TurnOn("cooldownViewerEnabled")',
    'LayoutPage.lua TurnOff("nameplateShowSelf")', 'LayoutPage.lua TurnOn("nameplateShowSelf")',
    'ProfileShare.lua TurnOff("nameplateShowSelf")',
    'Window.lua TurnOn("cooldownViewerEnabled")', 'Window.lua TurnOn("nameplateShowSelf")']);
  // ns.SetBars itself is only ever called from a click, or a layout asked for by one,
  // or an import with its look (ProfileShare.lua), after its question says so.
  const setters = files.flatMap(name => [...code[name].matchAll(/(?<!function )ns\.SetBars\(/g)].map(() => name)).sort();
  assert.deepEqual(setters, ['BarPage.lua', 'Layout.lua', 'Layout.lua', 'Layout.lua', 'Layout.lua', 'LayoutPage.lua', 'ProfileShare.lua', 'Window.lua']);
  const share = code['ProfileShare.lua'];
  assert.match(share, /if part\.key == "useBars" then note = ns\.SetBars\(true\)/, 'an import only ever turns your bars on');
  assert.match(share, /window:Ask\("Use its look and layout too\?", P\.LookQuestion\(shared\)/, 'after a question that names it');
  const window = code['Window.lua'], layout = code['LayoutPage.lua'];
  assert.match(window, /local function TurnOnManager\(\)\r?\n\s+local on, why = ns\.TurnOn\("cooldownViewerEnabled"\)/);
  assert.match(window, /managerOn:SetScript\("OnClick", TurnOnManager\)/, "the Cooldown Manager's Turn on button");
  assert.match(window, /personalOn:SetScript\("OnClick", function\(\)\r?\n\s+local on, why = ns\.TurnOn\("nameplateShowSelf"\)/,
    "the display's Turn on button");
  assert.match(layout, /local shown = Tick\("Show the Personal Resource Display", \d+,\r?\n[^\n]*function\(self\)\r?\n\s+local on, why\r?\n\s+if self:GetChecked\(\) then on, why = ns\.TurnOn/,
    "the Layout page's tick");
});

// Answers the game may keep secret in a fight are never compared, tested or
// used in sums until Open() (or issecretvalue) says they can be read: a
// secret compared errors in the game ("attempt to compare ... a secret
// number value, while execution tainted by ..."). The mock game's secrets
// catch most of this as the tests run, but Lua can't make `secret == true`
// or `if secret then` error, so this reads it from the source: after each
// answer is taken, every comparison, test or sum with it within its
// function needs an Open() of it first: on the same line, in the `if` it
// sits in, or in an `if not Open(...) then return` before it.
// Keybinds.lua's Call(fn, ...) runs one of these for it (GetActionInfo,
// GetMacroItem, C_ActionBar's questions).
// Your health and power (and the game's text of them) are secret on Forever
// in and out of combat (FERF's probe, 2026-10).
const SECRET_ANSWERS = ['GetInventoryItemCooldown', 'C_Item.GetItemCooldown', 'C_Item.GetItemCount', 'C_Item.IsUsableItem',
  'C_Item.IsEquippedItem', 'C_Spell.IsSpellUsable', 'C_Spell.IsSpellInRange', 'C_Spell.SpellHasRange', 'UnitCanAttack',
  'IsSpellOverlayed', 'UnitCastingInfo', 'UnitChannelInfo', 'GetInventoryItemCount', 'UnitPower', 'GetShapeshiftFormID', 'IsStealthed',
  'UnitHealth', 'UnitHealthMax', 'UnitHealthPercent', 'UnitHealthMissing', 'UnitPowerMax', 'UnitPowerPercent', 'BreakUpLargeNumbers',
  'AbbreviateNumbers', 'Call'];
// Answers the game's events hand on, which can be secret too: the cast bar's
// cast ID and who broke the channel (UNIT_SPELLCAST_*, secret when the
// unit's casts are), and the swing's time and hand (PLAYER_SWING).
const SECRET_PARAMETERS = { 'CastBar.lua': { 'C:Event': ['id', 'interruptedBy'], 'C:Swing': ['duration', 'kind'] } };
const escape = text => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const indent = line => line.match(/^\s*/)[0].length;
// From line i to the end of its function, each compare, test or sum with
// `name` needs an Open() of it first.
function follow(lines, i, name, found) {
  const v = escape(name);
  // Compared, in a sum or joined, or tested (if x, not x, x and, x or).
  const use = new RegExp(`(?<![\\w.:])${v}\\s*(==|~=|<=|>=|<|>|\\.\\.|[-+*/%^])|(==|~=|<=|>=|<|>|\\.\\.|[-+*/%^])\\s*${v}(?![\\w(])`
    + `|\\bnot\\s+${v}\\b|(?<![\\w.:])${v}\\s+(and|or)\\b|\\b(if|elseif|while)\\s+${v}\\s+(then|do)\\b`);
  const check = new RegExp(`(Open|issecretvalue|Secret)\\(${v}\\)`);
  // Made safe in place: x = Word(x) or Number(x) (Keybinds.lua, both Open() first).
  const cleaned = new RegExp(`^\\s*${v}\\s*=\\s*(Word|Number)\\(${v}\\)\\s*$`);
  let always = false, block = -1; // guarded from here on; guarded while deeper than this
  for (let j = i + 1; j < lines.length && !/^(end|function|local function)\b/.test(lines[j]); j++) {
    const text = lines[j];
    if (block >= 0 && text.trim() && indent(text) <= block) block = -1;
    const at = text.search(use);
    if (at >= 0 && !always && block < 0 && !check.test(text.slice(0, at + 1))) {
      found.push(`line ${j + 1}: ${name} (${text.trim()})`);
    }
    if (cleaned.test(text)) always = true;
    if (check.test(text) && !/\bor\b/.test(text)) {
      // Leaves early unless it's open, or puts a plain value in its place:
      // `if not Open(x) then return`, `if not (Open(x) and ...) then` with a
      // return in its block, `if not Open(x) then x = true end`. Not
      // `if not other and Open(x) and x == y then`: that tests other.
      let exits = /\bthen\s+return\b/.test(text) || new RegExp(`\\bthen\\s+${v}\\s*=(?!=)`).test(text);
      if (!exits && /\bthen\s*$/.test(text)) {
        const body = [];
        for (let k = j + 1; k < lines.length && (!lines[k].trim() || indent(lines[k]) > indent(text)); k++) body.push(lines[k]);
        const depth = body.find(line => line.trim()) ? indent(body.find(line => line.trim())) : -1;
        exits = body.some(line => line.trim() && indent(line) === depth && /^\s*return\b/.test(line));
      }
      if (/^\s*if not\s*(\(|(Open|issecretvalue|Secret)\()/.test(text) && exits) always = true;
      else if (/^\s*if\b.*\bthen\s*$/.test(text)) block = indent(text);
    }
  }
}
function unguarded(source, parameters = {}) {
  // Each line with its strings emptied, so "usable %s" in a report isn't a sum.
  const lines = source.split(/\r?\n/).map(line => line.replace(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/g, '""')), found = [];
  let taken = 0;
  lines.forEach((line, i) => {
    for (const api of SECRET_ANSWERS) {
      const left = line.match(new RegExp(`((?:\\b\\w+\\s*,\\s*)*\\b\\w+)\\s*=(?!=)\\s*(?:[\\w.()" ,]+?\\s+and\\s+)?(?:\\w+\\.)?${escape(api)}\\(`));
      if (!left) continue;
      taken++;
      for (const name of left[1].split(',').map(part => part.trim()).filter(part => part && part !== '_')) {
        follow(lines, i, name, found);
      }
    }
  });
  for (const [fn, names] of Object.entries(parameters)) {
    const i = lines.findIndex(line => new RegExp(`^function ${escape(fn)}\\(`).test(line));
    if (i < 0) {
      found.push(`function ${fn} not found`);
      continue;
    }
    taken++;
    for (const name of names) {
      if (!new RegExp(`\\b${escape(name)}\\b`).test(lines[i])) found.push(`${fn} has no ${name}`);
      follow(lines, i, name, found);
    }
  }
  return { found, taken };
}

test('answers the game may keep secret are read with Open() first', () => {
  let taken = 0;
  const found = files.flatMap(name => {
    const result = unguarded(code[name], SECRET_PARAMETERS[name]);
    taken += result.taken;
    return result.found.map(problem => `${name} ${problem}`);
  });
  assert.ok(taken >= 20, `the answers found (${taken})`);
  assert.deepEqual(found, [], 'compared or summed before Open()');
  // Word and Number only ever give back an answer Open() passed.
  assert.match(code['Keybinds.lua'], /local function Number\(v\) if Open\(v\) and /);
  assert.match(code['Keybinds.lua'], /local function Word\(v\) if Open\(v\) and /);
  // The check finds what the mock game can't.
  const sample = 'local function Lit(id)\n    local usable = C_Spell.IsSpellUsable(id)\n    return usable == true\nend\n';
  assert.equal(unguarded(sample).found.length, 1, 'usable == true with no Open() first');
  assert.equal(unguarded(sample.replace('return usable', 'return Open(usable) and usable')).found.length, 0, 'and fine with one');
  const event = 'function C:Event(event, id)\n    if id == cast.id then Done() end\nend\n';
  assert.equal(unguarded(event, { 'C:Event': ['id'] }).found.length, 1, "an event's cast ID compared with no Open() first");
  assert.equal(unguarded(event.replace('if id', 'if Open(id) and id'), { 'C:Event': ['id'] }).found.length, 0, 'and fine with one');
  const kept = 'local function Read()\n    local _, link = Call(GetMacroItem, 1)\n    link = Word(link)\n    return link and link:match("x")\nend\n';
  assert.equal(unguarded(kept).found.length, 0, 'made safe in place by Word()');
  assert.equal(unguarded(kept.replace('    link = Word(link)\n', '')).found.length, 1, 'and caught without it');
});

// The resource display's health and power text (Resource.lua). Your health
// and power are secret on Forever, in and out of combat, so the game's
// numbers only ever go straight into its own calls: each is asked for in one
// place, a source's function that returns it as it comes; what a source
// gives goes only into Number() (the game's own number writers) or straight
// into SetFormattedText; and nothing turns one into text or a number, joins,
// compares, measures or reads one back. Tools/TestSkin.lua runs it on the
// mock game's secrets, which fail on any of that.
test("the display's text hands your health and power straight to the game's own text calls", () => {
  const resource = code['Resource.lua'];
  const lineAt = index => resource.slice(resource.lastIndexOf('\n', index) + 1, resource.indexOf('\n', index)).trim();
  const asks = {
    'UnitHealth("player")': 'return UnitHealth("player")',
    'UnitHealthMax("player")': 'return UnitHealthMax("player")',
    'UnitHealthPercent("player", false, curve)': 'return UnitHealthPercent("player", false, curve)',
    'UnitPower("player", PowerType())': 'return UnitPower("player", PowerType())',
    'UnitPowerMax("player", PowerType())': 'return UnitPowerMax("player", PowerType())',
    'UnitPowerPercent("player", PowerType(), false, curve)': 'return UnitPowerPercent("player", PowerType(), false, curve)',
    // A druid's extra mana and energy bars: their own power, as it comes.
    'UnitPower("player", power)': 'return UnitPower("player", power)',
    'UnitPowerMax("player", power)': 'return UnitPowerMax("player", power)',
    'UnitPowerPercent("player", power, false, curve)': 'return UnitPowerPercent("player", power, false, curve)',
  };
  for (const [ask, returned] of Object.entries(asks)) {
    assert.equal(resource.split(ask).length - 1, 1, `${ask} asked once`);
    assert.equal(resource.split(returned).length - 1, 1, `${ask} returned as it comes`);
  }
  // Every other ask of the game's numbers in the file: the combo points'
  // count, handed straight to its segments, a druid's energy straight to its
  // bar, Number()'s two writers, and your power and its most straight to the
  // vertical power bar (a player's idea).
  const others = [...resource.matchAll(/\b(UnitHealth\w*|UnitPower(?:Max|Percent)?|BreakUpLargeNumbers|AbbreviateNumbers)\(/g)]
    .map(match => lineAt(match.index)).filter(line => !Object.values(asks).some(returned => line.includes(returned)));
  assert.deepEqual([...new Set(others)], ['local points = UnitPower("player", COMBO)',
    'energy:SetMinMaxValues(0, UnitPowerMax("player", ENERGY))', 'energy:SetValue(UnitPower("player", ENERGY))',
    'if AbbreviateNumbers and ns.Get("prdTextNumbers") == "short" then return AbbreviateNumbers(value) end',
    'if BreakUpLargeNumbers then return BreakUpLargeNumbers(value) end',
    'vert:SetMinMaxValues(0, UnitPowerMax("player", kind))', 'vert:SetValue(UnitPower("player", kind))']);
  assert.match(resource, /local points = UnitPower\("player", COMBO\)\r?\n\s+for _, bar in ipairs\(combo\.segments\) do bar:SetValue\(points\) end/);
  // What a source gives: only into Number() or SetFormattedText.
  const uses = [...resource.matchAll(/source\.(Current|Max|Percent)\(\)/g)].map(match => lineAt(match.index));
  assert.ok(uses.length >= 4, 'the sources are used');
  for (const line of uses) {
    assert.match(line, /^text:SetFormattedText\("[^"]*"(, (Number\(source\.(Current|Max)\(\)\)|source\.Percent\(\)))+\)$/, line);
  }
  // Number() hands its value to the game's writers or back, and does nothing else with it.
  const number = resource.match(/local function Number\(value\)\r?\n([\s\S]*?)\r?\nend/)[1];
  assert.doesNotMatch(number.replace(/AbbreviateNumbers\(value\)|BreakUpLargeNumbers\(value\)|return value/g, ''), /\bvalue\b/);
  // Never turned into a number, measured or read back; nor the event whose payload is secret.
  for (const pattern of [/tonumber/, /:GetText\(/, /GetStringWidth/, /GetStringHeight/, /:GetValue\(/, /GetMinMaxValues/,
    /UNIT_MAX_HEALTH_MODIFIERS_CHANGED/]) {
    assert.doesNotMatch(resource, pattern);
  }
  assert.deepEqual([...new Set([...resource.matchAll(/tostring\((\w+)\)/g)].map(match => match[1]))], ['err'],
    'tostring only for an error');
  // Its events read nothing they bring: Update takes the frame alone. The
  // power bar's take one thing more, the power's name (a plain word: no
  // SecretPayloads on UNIT_POWER_FREQUENT or UNIT_MAXPOWER), compared with
  // your power's only once both are checked plain words.
  assert.match(resource, /local function Update\(holder\)\r?\n/);
  assert.match(resource, /holder:SetScript\("OnEvent", kind == "health" and Update or PowerEvent\)/);
  assert.equal(count(resource, /:SetScript\("OnEvent"/g), 6,
    'the holders, the combo, energy, vertical power bar and Show when listeners and the load watcher');
  // The vertical power bar's reads only which event came, nothing it brings.
  assert.match(resource, /vertEvents:SetScript\("OnEvent", function\(_, event\)\r?\n/);
  assert.match(resource, /local function Plain\(word\)\r?\n\s+return type\(word\) == "string" and not \(issecretvalue and issecretvalue\(word\)\)\r?\nend/);
  const powerEvent = resource.match(/local function PowerEvent\(holder, event, _, token\)\r?\n([\s\S]*?)\r?\nend/)[1];
  // (A druid's extra mana and energy bars compare with their own power's name.)
  assert.equal(powerEvent.replace(/\s+/g, ' ').trim(), 'if POWER_CHANGES[event] and Plain(token) then local own = OWN_POWER[holder.kind] '
    + 'local current = own and own[2] or select(2, UnitPowerType("player")) '
    + 'if Plain(current) and current ~= token then return end end Update(holder)', 'the name compared only once both are plain');
  // Blizzard's own text on the bars: only its alpha.
  assert.match(resource, /local BLIZZARD_TEXT = \{ "TextString", "LeftText", "RightText" \}/);
  assert.match(resource, /for _, key in ipairs\(BLIZZARD_TEXT\) do\r?\n\s+local text = Part\(holder\.bar, key\)\r?\n\s+if text then text:SetAlpha\(mute and 0 or 1\) end\r?\n\s+end/);
  assert.equal(resource.split('BLIZZARD_TEXT').length - 1, 2, 'used in that one place');
});

// Escape closes the addon's windows through the game's own list of windows
// it closes (UISpecialFrames), never by changing key bindings: a binding
// changed from addon code has the game rebuild your action bars and state
// inside the addon's code, which then breaks on your hidden health
// (thousands of errors, 2026-10-06). Tools/TestBars.lua checks Escape closes
// them, and its mock game stops on any binding call.
test('no key binding is ever changed from addon code', () => {
  assert.deepEqual(where(/\b(SetOverrideBinding\w*|ClearOverrideBindings?|SetBinding\w*|SaveBindings|LoadBindings)\b/), [],
    'files changing key bindings');
  assert.deepEqual(where(/EscUpdate|EscButton/), [], 'nothing left of the old Escape button');
});

test("Escape closes the windows through the game's own list", () => {
  assert.equal(count(code['Core.lua'], /table\.insert\(UISpecialFrames, name\)/g), 1, 'ns.CloseOnEscape lists a window by name');
  assert.equal(count(code['Window.lua'], /ns\.CloseOnEscape\(window\)/g), 1, 'the /ccm window');
  assert.equal(count(code['Notes.lua'], /ns\.CloseOnEscape\(window\)/g), 1, "What's new");
  assert.equal(count(code['Debug.lua'], /table\.insert\(UISpecialFrames, "FECMDebugFrame"\)/g), 1, 'the debug report');
});

// Blizzard's aura containers never run the addon's code while they update.
// The only addon code a container runs is a slot's or group's look
// (initializeFrame), on each icon it makes: one as a slot is added, ten as a
// group is added, and more mid-update only for a group showing more than it
// has. So slots and groups are only added through Buffs.lua's F.Add, every
// look goes through F.Guard (it only works during that add), no group asks
// for more than ten, and AddGroup holds a group to the icons made.
// Tools/TestBars.lua checks it runs that way.
test("Blizzard's aura containers never run the addon's code while they update", () => {
  assert.deepEqual(where(/CustomAuraContainerTemplate/).sort(),
    ['Buffs.lua', 'Dots.lua', 'IconAuras.lua', 'ProcAlerts.lua', 'Pulse.lua', 'Totems.lua', 'TriggerGlows.lua'], 'the only containers');
  assert.deepEqual(where(/:AddAura(Slot|Group)\(/), [], 'no slot or group added but through F.Add');
  const looks = files.flatMap(name => (code[name].match(/initializeFrame\s*=\s*[^,}]+/g) || []).map(look => `${name}: ${look.trim()}`));
  assert.equal(looks.length, 18,
    "eighteen looks: Buffs bar spots, their edges (Warn at), the anyone's debuffs set's spots and its edges, packed entries,"
    + " your debuffs, buff and debuff times, proc pulses, glows for more procs, tick counts on cooldown icons, the Totems"
    + " bar's range warning, the DoTs list's icons, Show each proc's two icons on a fixed spot, and the proc alerts,"
    + " Purge on target and Debuffs on you (ProcAlerts.lua), the Dispel glow (TriggerGlows.lua), and the stack covers on cooldown icons (IconAuras.lua, 31 Dec 2026)");
  assert.deepEqual(looks.filter(look => !/: initializeFrame = (F|ns\.BuffBar)\.Guard\(/.test(look)), [], 'every look guarded');
  const buffs = code['Buffs.lua'];
  assert.match(buffs, /function F\.Add\(container, method, \.\.\.\)\r?\n\s+adding = true\r?\n\s+local ok, result = pcall\(container\[method\], container, \.\.\.\)\r?\n\s+adding = false\r?\n/);
  assert.match(buffs, /function F\.Guard\(look\)\r?\n\s+return function\(button\)\r?\n\s+if adding then look\(button\) end/);
  assert.equal(count(buffs, /\badding = true/g), 1, 'looks opened in F.Add only');
  // (2: Show each proc's two icons on a fixed spot, Buffs.lua CopyContainer.)
  assert.deepEqual([...buffs.matchAll(/maxFrameCount = (\w+)/g)].map(match => match[1]).sort(), ['1', '2', 'SELF_MAX']);
  assert.ok(Number(buffs.match(/local SELF_MAX = (\d+)/)[1]) <= 10, 'your debuffs: no more than the ten made up front');
  assert.match(buffs, /local function AddGroup\(container, key, filter, options\)\r?\n\s+F\.Add\(container, "AddAuraGroup", key, filter, options\)[\s\S]*?container:SetAuraGroupMaxFrameCount\(key, made\)/);
  // (A packed entry's key carries the set's letter: "g1" or, with Light up
  // for anyone's debuffs on, "ag1".)
  // (And Show each proc's "c" on a fixed spot, CopyContainer.)
  assert.equal(count(buffs, /AddGroup\(container, (letter \.\. )?"/g), 3, 'all three kinds of group added through AddGroup');
});

// The addon reads your buffs in two places only, both in Buffs.lua: OnYou,
// for the Buffs bar's Only show missing, and TimeLeft, for Warn at's glow
// out of a fight. Never in a fight (the game keeps them secret then, and
// finds none even with them up), nor while it says auras are secret; each
// answer through pcall, and Open() before it's tested (and an answer's end
// time Open() too), so a secret or unreadable one counts as no answer.
// Tools/TestAuraContainers.lua checks what it does with them.
// Dots.lua reads your target's debuffs the same way, in one place, to put
// its own list straight out of a fight: in one the game answers nil for
// every index, on every unit, with any filter (proved in game, 26 Nov 2026).
// Yours alone, unless other players' spells are ticked, when it asks for
// everyone's and tells them apart by the caster on the aura.
test('your buffs are read only by Only show missing and Warn at, out of combat, each answer through pcall and Open()', () => {
  assert.deepEqual(where(/C_UnitAuras|UnitAura\(|UnitBuff\(|UnitDebuff\(|GetAuraDataBy|AuraBySpellID/),
    ['Buffs.lua', 'Dots.lua'], 'two files read auras');
  const dots = code['Dots.lua'];
  assert.equal(count(dots, /GetAuraDataByIndex/g), 1, "one ask: the DoTs list's reconcile");
  assert.match(dots, /local function Readable\(\)\r?\n\s+if InCombatLockdown\(\) then return false end\r?\n\s+local fighting = UnitAffectingCombat/,
    'never in a fight');
  assert.match(dots, /local ok, secret = pcall\(ask\)\r?\n\s+if not \(ok and Open\(secret\) and secret == false\) then return false end/,
    'nor while auras are said to be secret');
  assert.match(dots, /if not Readable\(\) then return false end/, 'the reconcile runs only when readable');
  assert.match(dots, /local ok = pcall\(function\(\)\r?\n\s+for i = 1, MOST_AURAS do\r?\n\s+local aura = get\("target", i, filter\)/,
    'the whole read inside one pcall');
  // Yours alone, unless other players' spells are ticked: then everyone's, so
  // the band behind yours has something to read. Those are the only two
  // filters in the file, and the wider one is behind that tick.
  assert.match(dots, /local theirs = Others\(\) and \{\} or nil\r?\n\s+local filter = theirs and "HARMFUL" or "HARMFUL\|PLAYER"/,
    "everyone's only where other players' spells are wanted, yours alone otherwise");
  assert.deepEqual([...new Set(dots.match(/"HARMFUL[^"]*"/g))].sort(), ['"HARMFUL"', '"HARMFUL|PLAYER"'],
    'and no other filter anywhere');
  assert.match(dots, /"AddAuraSlot", key, "HARMFUL\|PLAYER"/,
    "while the container's own slots watch yours alone: an icon in the list is always a cast of yours");
  assert.match(dots, /if not \(type\(aura\) == "table" and Open\(aura\)\) then return nil end/, 'the answer Open() before any field');
  const buffs = code['Buffs.lua'];
  assert.equal(count(buffs, /GetPlayerAuraBySpellID/g), 3, 'three asks: OnYou, TimeLeft and Mine only');
  // Mine only (a buff's sound for your own cast alone): out of a fight only,
  // the answer through pcall and Open(), and its caster and instance Open() before use.
  assert.match(buffs, /function F:MineHeard\(quiet\)\r?\n\s+if not Readable\(\) then/, 'Mine only reads only when readable');
  assert.match(buffs, /local ok, aura = pcall\(get, id\)\r?\n\s+if ok and Open\(aura\) then/, 'Mine only through pcall and Open()');
  assert.match(buffs, /if Open\(own\) and own == true then mark = Open\(instance\)/, "its caster and instance Open() before use");
  assert.equal(count(buffs, /local ok, aura = pcall\(get, id\)\r?\n\s+if not ok or not Open\(aura\) then\r?\n\s+unknown = true/g), 2,
    'both through pcall and Open()');
  assert.match(buffs, /local ends = aura\.expirationTime\r?\n\s+if not Open\(ends\) then\r?\n\s+unknown = true/, 'an end time Open() before use');
  assert.match(buffs, /local readable = watch and Readable\(\)[\s\S]*?if readable then\r?\n\s+local left, unknown = TimeLeft\(bar\.slotIDs\[i\], ns\.AuraUnit\(bar\.key\)\)/,
    'Warn at reads only when readable');
  // A Pet Buffs bar's entries (4 Dec 2026) are read on your pet, by place
  // (the game has no by-ID read for another unit): one ask, only from OnYou
  // and TimeLeft, which run only when readable, each answer through pcall
  // and Open(), and its spell ID Open() too.
  // And your target's, by place too (Target missing this buff, 14 Dec 2026):
  // only whether a buff by that name is there, only when readable.
  assert.equal(count(buffs, /GetAuraDataByIndex/g), 2, "two asks: a Pet Buffs bar's pet, and TargetHas");
  assert.match(buffs, /if type\(byIndex\) ~= "function" or not Readable\(\) then return false end/, 'TargetHas only when readable');
  assert.match(buffs, /local ok, aura = pcall\(byIndex, "target", i, mine and "HELPFUL\|PLAYER" or "HELPFUL"\)\r?\n\s+if not ok or not Open\(aura\)/,
    "your target's buffs through pcall and Open()");
  assert.match(buffs, /local name = aura\.name\r?\n\s+if Open\(name\)/, 'its name Open() before use');
  assert.match(buffs, /local ok, aura = pcall\(byIndex, "pet", i, "HELPFUL"\)\r?\n\s+if not ok or not Open\(aura\) then\r?\n\s+unknown = true/,
    "your pet's buffs only, through pcall and Open()");
  assert.match(buffs, /local id = aura\.spellId\r?\n\s+if not Open\(id\) then unknown = true/, 'its spell ID Open() before use');
  assert.equal(count(buffs, /PetGetter\(\)/g), 3, 'PetGetter defined once, asked from OnYou and TimeLeft only');
  assert.equal(count(buffs, /TimeLeft\(/g), 2, 'TimeLeft defined once, asked from F:LowTime only');
  assert.match(buffs, /local function Readable\(\)\r?\n\s+if InCombatLockdown\(\) then return false end\r?\n\s+local fighting = UnitAffectingCombat/,
    'never in a fight');
  assert.match(buffs, /local ok, secret = pcall\(ask\)\r?\n\s+if not \(ok and Open\(secret\) and secret == false\) then return false end/,
    'nor while auras are said to be secret');
  assert.match(buffs, /local ok, aura = pcall\(get, id\)\r?\n\s+if not ok or not Open\(aura\) then\r?\n\s+unknown = true/,
    'each answer through pcall and Open()');
  assert.match(buffs, /local readable = \(watches or counting\) and Readable\(\)[\s\S]*?if readable then on = OnYou\(bar\.slotIDs\[i\], ns\.AuraUnit\(bar\.key\)\) end/, 'read only when readable');
  // Close up empty rows (6 Dec 2026): F:Lit asks too, only when readable.
  assert.match(buffs, /local readable = Readable\(\)[\s\S]*?if readable and ids then on = OnYou\(ids, unit\) end/,
    'Close up empty rows reads only when readable');
  assert.equal(count(buffs, /OnYou\(/g), 3, 'OnYou defined once, asked from F:Check and F:Lit only');
});

// Play a sound and Sound on procs (a player's idea, 17 Nov 2026): the game's
// own aura sounds, which it plays itself as an aura lands, in a fight too.
// Registered in one place, Buffs.lua's F:ApplySounds, and never in a fight:
// its one add comes after the fight check that sends it away. All of ours
// are let go of there, and as you log out or reload. Every call to
// them goes through pcall (a check that they're there aside), and Buffs.lua
// asks C_UnitAuras for nothing else but your buffs (above). The old name for
// them (AddPrivateAuraAppliedSound) is nowhere. Tools/TestAuraContainers.lua
// and Tools/TestPulse.lua check what they do on the mock game.
test('aura sounds: registered from Buffs.lua only, out of a fight, through pcall', () => {
  assert.deepEqual(where(/AddAuraSound|RemoveAuraSound/), ['Buffs.lua'], 'one file registers aura sounds');
  const buffs = code['Buffs.lua'];
  assert.equal(count(buffs, /pcall\(api\.AddAuraSound, /g), 1, 'one add, through pcall');
  const uses = [...buffs.matchAll(/[\w.(]*\b(?:AddAuraSound|RemoveAuraSound)\b/g)].map(match => match[0]);
  assert.ok(uses.length >= 4, 'its uses found');
  assert.deepEqual(uses.filter(use => !/^(type\(api\.|pcall\(api\.|pcall\(C_UnitAuras\.)(Add|Remove)AuraSound$/.test(use)), [],
    'each through pcall, or only checked for');
  const apply = buffs.match(/\nfunction F:ApplySounds\(\)\r?\n([\s\S]*?)\r?\nend\r?\n/)?.[1] ?? '';
  const fight = apply.indexOf('if InCombatLockdown() then'), add = apply.indexOf('pcall(api.AddAuraSound, ');
  assert.ok(fight >= 0 && add > fight, 'the add in F:ApplySounds, after its fight check');
  assert.match(apply.slice(fight, add), /^if InCombatLockdown\(\) then[\s\S]*?\r?\n\s+return\r?\n\s+end/, 'which sends it away in a fight');
  // Removed (LetGo) only from F:ApplySounds, after its fight check, and as you log out or reload.
  assert.ok(apply.indexOf('LetGo(') > fight, 'all of ours let go in F:ApplySounds after its fight check');
  assert.equal(count(buffs, /\bLetGo\(/g), 3, 'LetGo made once, called from two places');
  assert.match(buffs, /if event == "PLAYER_LOGOUT" then return LetGo\(/, 'all let go of as you log out or reload');
  const asked = [...new Set([...buffs.matchAll(/C_UnitAuras\.(\w+)/g)].map(match => match[1]))].sort();
  assert.deepEqual(asked.filter(name => !['GetPlayerAuraBySpellID', 'AddAuraSound', 'RemoveAuraSound'].includes(name)), [],
    'nothing else asked of C_UnitAuras');
  assert.deepEqual(where(/AddPrivateAuraAppliedSound/), [], 'never the old name');
});

// Nothing the addon reads is ever run as code: a shared profile is taken
// apart a character at a time (ProfileShare.lua). No way of running text is
// anywhere in what it ships, nor named in a string, and the share strings'
// reader never looks a global up by name. Tools/TestShare.lua also traps
// every such call while strings are read and imported.
test('no text is ever run as code', () => {
  const ways = /\b(loadstring|load|dofile|loadfile|require|setfenv|getfenv|getglobal|setglobal|RunScript|RunMacroText|RunMacro)\b/;
  assert.deepEqual(files.filter(name => ways.test(code[name])).map(name => `${name}: ${code[name].match(ways)[0]}`), [],
    'a way to run text');
  const named = /["'](loadstring|load|dofile|loadfile|RunScript|RunMacroText|RunMacro)["']|["'](load|Run)["']\s*\.\./;
  assert.deepEqual(where(named), [], 'a way to run text, named in a string');
  assert.ok(code['ProfileShare.lua'], 'the share strings are read in ProfileShare.lua');
  assert.doesNotMatch(code['ProfileShare.lua'], /\b_G\b|\brawget\b/, 'the reader looks nothing up by name');
});

// Nothing left behind: every function the shipped files define is used by
// them (T:Panel was left over until 2026-10-07). A few read the addon's own
// state for the tests and say "For the tests" in the note just above them;
// the public API (ForeverEnhancedCooldownManagerAPI, which EraUI calls)
// counts as used.
test('every function the addon defines is used, or says it is for the tests', () => {
  const unused = [];
  const all = files.map(name => code[name]).join('\n');
  for (const name of files) {
    const lines = readFileSync(new URL(name, root), 'utf8').split(/\r?\n/);
    lines.forEach((line, i) => {
      const method = line.match(/^\s*function\s+([\w.]+)[:.](\w+)\s*\(/);
      const local = line.match(/^\s*local\s+function\s+(\w+)\s*\(/);
      if (!method && !local) return;
      let uses;
      if (method) {
        if (method[1] === 'api') return;
        uses = count(all, new RegExp(`[:.]${method[2]}\\b|["']${method[2]}["']`, 'g')) - 1;
      } else uses = count(code[name], new RegExp(`\\b${local[1]}\\b`, 'g')) - 1;
      if (uses > 0) return;
      let note = '';
      for (let j = i - 1; j >= 0 && /^\s*--/.test(lines[j]); j--) note = lines[j] + note;
      if (!/for the tests/i.test(note)) unused.push(`${name}:${i + 1} ${line.trim()}`);
    });
  }
  assert.deepEqual(unused, [], 'defined but never used');
  assert.match(code['RaidTimers.lua'], /ForeverEnhancedCooldownManagerAPI = setmetatable\(\{\}, \{\s*__index = api,/, 'api is the public API');
});

// No option is marked experimental (Squirt's call, 2026-11-14: he tries each
// new one in game right away; new options still start off). Not
// "(experimental)" after a label or hover, not the lowercase word beside a
// heading, and never the old "Needs testing", in any case. Comments can say
// it. What's new (Notes.lua) keeps released versions' lines word for word, as
// history; its lines waiting for a version number follow the rule.
test('no option is marked experimental or "Needs testing"', () => {
  const shipped = files.filter(name => name !== 'Notes.lua');
  const marked = text => /needs testing|experimental/i.test(text);
  assert.deepEqual(shipped.filter(name => marked(code[name])), [], 'an option marked experimental, or the old wording');
  const unreleased = code['Notes.lua'].split(/version = "/).filter(part => part.startsWith('Unreleased'));
  assert.deepEqual(unreleased.filter(marked), [], "What's new for the next update");
  assert.deepEqual(where(/\bUNTESTED\b|\broleTesting\b/), [], 'no label kept for untested options, no tag beside the Roles heading');
});

// The update notices (SquirtVersions.lua) are one file shared by Squirt's
// addons on CurseForge: the same in every one beside this one (EraUI keeps it
// in Core/), and so is its test but for the last line its runner reads. One
// global, set only there; registered once, from Core.lua.
const SHARED_HOMES = [['EraUI', 'Core/SquirtVersions.lua'], ['ForeverEnhancedCooldownManager', 'SquirtVersions.lua'],
  ['ForeverEnhancedCooldownPulse', 'SquirtVersions.lua'], ['ForeverEnhancedPrivacy', 'SquirtVersions.lua'],
  ['ForeverEnhancedCursor', 'SquirtVersions.lua']];
test('the shared update notices: one global, the same file as in every other addon beside this one', () => {
  const plain = text => text.replace(/\r\n/g, '\n');
  const lastOff = text => plain(text).replace(/\n[^\n]*\n?$/, '');
  assert.deepEqual(where(/_G\.SquirtVersions\s*=/), ['SquirtVersions.lua'], 'set in one file');
  assert.deepEqual(where(/SquirtVersions/).sort(), ['Core.lua', 'SquirtVersions.lua'], 'used only from Core.lua');
  assert.equal(count(code['Core.lua'], /notices:Register\(\{ code = "CM"/g), 1, 'registered once');
  const ours = plain(readFileSync(new URL('SquirtVersions.lua', root), 'utf8'));
  const test = lastOff(readFileSync(new URL('Tools/TestSquirtVersions.lua', root), 'utf8'));
  let compared = 0;
  for (const [home, file] of SHARED_HOMES) {
    if (home === 'ForeverEnhancedCooldownManager' || !existsSync(new URL(`../../${home}/`, import.meta.url))) continue;
    const theirs = new URL(`../../${home}/${file}`, import.meta.url);
    assert.ok(existsSync(theirs), `${home} has the shared file`);
    assert.equal(plain(readFileSync(theirs, 'utf8')), ours, `${home}/${file} is the same file`);
    const theirTest = new URL(`../../${home}/Tools/TestSquirtVersions.lua`, import.meta.url);
    assert.ok(existsSync(theirTest), `${home} has the shared test`);
    assert.equal(lastOff(readFileSync(theirTest, 'utf8')), test, `${home}'s test is the same but its last line`);
    compared++;
  }
  console.log(`compared with ${compared} other addons`);
});

// The consumable buffs in the generated data (Ranks.lua ns.ITEM_BUFFS, the
// names the add box finds an elixir or a flask by): one line each, a name
// with one spell ID, sorted by name, no name twice. Sorted so a rebuild on a
// later game build shows only what changed; Tools/TestBars.lua checks the
// names and IDs themselves.
test('the generated consumable buffs are one sorted list, a spell ID each', () => {
  const data = readFileSync(new URL('Ranks.lua', root), 'utf8');
  const block = data.match(/^ns\.ITEM_BUFFS = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(block, 'ns.ITEM_BUFFS is in the generated data');
  const names = block[1].split(/\r?\n/).filter(line => line.trim() !== '').map(line => {
    const row = line.match(/^ \["([^"]+)"\]=(\d+),$/);
    assert.ok(row, `a name with its spell ID: ${line}`);
    return row[1];
  });
  assert.ok(names.length > 200, `plenty of them: ${names.length}`);
  assert.equal(new Set(names).size, names.length, 'each name once');
  assert.deepEqual(names, [...names].sort(), 'sorted by name');
});

// Eating leaves one Well Fed whatever the food is, so every aura a food leads
// to belongs in the same family (Ranks.lua ns.AURA_FAMILIES): a Buffs bar
// entry for Well Fed lights for any of them. Build 71139 moved the clam
// dishes and Murloc Fin Soup from Food onto Nutritious Food, which gives Food
// 435 and Well Fed 1248406, and left Food 5006 and Well Fed 19708 with no
// food leading to them, so those two are in no family and in no list of
// auras no one learns.
test('the auras food leads to are one family each', () => {
  const data = readFileSync(new URL('Ranks.lua', root), 'utf8');
  const block = data.match(/^ns\.AURA_FAMILIES = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(block, 'ns.AURA_FAMILIES is in the generated data');
  const families = block[1].split(/\r?\n/).filter(line => line.trim() !== '').map(line => {
    const row = line.match(/^ \{([\d,]+)\},$/);
    assert.ok(row, `a family of aura IDs: ${line}`);
    return row[1].split(',').map(Number);
  });
  const familyOf = id => families.find(ids => ids.includes(id));
  const food = familyOf(433), wellFed = familyOf(19705);
  assert.ok(food, 'the Food auras are a family');
  assert.ok(wellFed, 'the Well Fed auras are a family');
  for (const id of [435, 1127, 1129, 1131]) assert.ok(food.includes(id), `Food ${id} is in the Food family`);
  for (const id of [1248406, 1248420, 1249519]) assert.ok(wellFed.includes(id), `Well Fed ${id} is in the Well Fed family`);
  const only = data.match(/^ns\.AURA_ONLY = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(only, 'ns.AURA_ONLY is in the generated data');
  for (const id of [5006, 19708]) {
    assert.equal(familyOf(id), undefined, `${id}: no food leads to it, so it is in no family`);
    assert.equal(only[1].includes(`[${id}]=true,`), false, `${id}: no food leads to it, so it is not an aura no one learns`);
  }
});

// Build 71309 renamed two balance talents (Improved Wrath is Starlight Wrath,
// Improved Moonfire is Moon and Stars), made Dreamstate a druid passive with
// its own buff (408261), and added an Enrage buff (1334295) to the warrior's
// Enrage talent (12317). Ranks.lua must carry the new names and IDs.
test('Ranks.lua keeps build 71309\'s changes', () => {
  const data = readFileSync(new URL('Ranks.lua', root), 'utf8');
  const passives = data.match(/^ns\.PASSIVES = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(passives, 'ns.PASSIVES is in the generated data');
  assert.ok(passives[1].includes(' ["Starlight Wrath"]={16814},'), 'Starlight Wrath by its new name');
  assert.ok(passives[1].includes(' ["Moon and Stars"]={16821},'), 'Moon and Stars by its new name');
  assert.equal(passives[1].includes('["Improved Wrath"]'), false, 'Improved Wrath is gone');
  assert.equal(passives[1].includes('["Improved Moonfire"]'), false, 'Improved Moonfire is gone');
  assert.ok(passives[1].includes(' ["Dreamstate"]={408258},'), 'Dreamstate is a passive');
  const buffs = data.match(/^ns\.PASSIVE_BUFFS = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(buffs, 'ns.PASSIVE_BUFFS is in the generated data');
  assert.ok(buffs[1].includes(' [408258]={408261},'), "Dreamstate leads to its buff");
  const enrage = buffs[1].match(/^ \[12317\]=\{([\d,]+)\},$/m);
  assert.ok(enrage, 'Enrage leads to its buffs');
  assert.ok(enrage[1].split(',').includes('1334295'), 'Enrage leads to the new 1334295');
});

// Build 71346 gave the rogue's Boot Knife passive (1329286) a buff of its own
// (1329285), and its data now carries the 4 Dec cooldowns (Volley 30 sec,
// Lightning Mastery 2 min) the generator had set by hand.
test('Ranks.lua keeps build 71346\'s changes', () => {
  const data = readFileSync(new URL('Ranks.lua', root), 'utf8');
  const buffs = data.match(/^ns\.PASSIVE_BUFFS = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(buffs && buffs[1].includes(' [1329286]={1329285},'), 'Boot Knife leads to its buff');
  const only = data.match(/^ns\.AURA_ONLY = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(only && only[1].includes(' [1329285]=true,'), 'the Boot Knife buff is an aura no one learns');
  for (const [id, sec] of [[1510, 30], [14294, 30], [14295, 30], [16166, 120]]) {
    assert.ok(data.includes(` [${id}]=${sec},`), `${id}: ${sec} sec cooldown from the game's data`);
  }
  const generator = readFileSync(new URL('Tools/GenerateRanks.mjs', root), 'utf8');
  assert.equal(generator.includes('HOTFIX_COOLDOWNS'), false, 'no cooldowns set by hand');
});

// Build 71427 moved Explosive Trap's fire off the trap's effect (13812, 14314,
// 14315) onto spells of its own no one learns (1334727, 1334724, 1334709), and
// added an Enrage buff (1311115) to the warrior's Enrage talent (12317). The
// trap still leaves a hunter's debuff (the Layout page's search offers it) and
// leads to every rank's fire.
test('Ranks.lua matches build 71542 (71427 moves kept)', () => {
  const data = readFileSync(new URL('Ranks.lua', root), 'utf8');
  assert.match(data, /for build 1\.60\.1\.71542\./, 'generated from build 71542');
  // Build 71542: Riptide 8 sec (was 12), Spearing Strike 15 (was 20).
  for (const [id, sec] of [[408521, 8], [1239242, 8], [1239243, 8], [1310222, 15]]) assert.ok(data.includes(` [${id}]=${sec},`), `${id}: ${sec} sec in 71542`);
  const hunter = data.match(/^ HUNTER=\{(.*)\},$/m);
  assert.ok(hunter && hunter[1].split(',').includes('"Explosive Trap"'), 'Explosive Trap is still a hunter debuff');
  const auras = data.match(/^ns\.SPELL_AURAS = \{\r?\n([\s\S]*?)^\}/m);
  assert.ok(auras, 'ns.SPELL_AURAS is in the generated data');
  for (const id of [13812, 13813, 14314, 14315, 14316, 14317]) {
    assert.ok(auras[1].includes(` [${id}]={1334709,1334724,1334727},`), `${id} leads to every rank's fire`);
  }
  const only = data.match(/^ns\.AURA_ONLY = \{\r?\n([\s\S]*?)^\}/m);
  for (const id of [1334709, 1334724, 1334727, 1311115]) assert.ok(only && only[1].includes(` [${id}]=true,`), `${id}: an aura no one learns`);
  const enrage = data.match(/^ \[12317\]=\{([\d,]+)\},$/m);
  assert.ok(enrage && enrage[1].split(',').includes('1311115'), 'Enrage leads to the new 1311115');
});
