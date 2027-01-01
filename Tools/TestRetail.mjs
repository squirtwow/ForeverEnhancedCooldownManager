// FECM on retail: loads the whole addon into TestHelp's mock game as retail
// (and as Forever, to see nothing of it shows there) and checks what differs.
//   node Tools/TestRetail.mjs
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const fengari = 'C:/AddonDev/_Toolchain/lua-check/node_modules/fengari-node-cli/src/lua-cli.js';
const help = fs.readFileSync('Tools/TestHelp.lua', 'utf8');
const head = help.slice(0, help.indexOf('-- How things fit ---'));
const files = fs.readFileSync('ForeverEnhancedCooldownManager.toc', 'utf8').split(/\r?\n/).filter(l => /\.lua$/.test(l));
const body = String.raw`
;(function()
    local checks = 0
    local function Is(got, want, what)
        checks = checks + 1
        if got ~= want then error(what .. ": wanted " .. tostring(want) .. ", got " .. tostring(got), 2) end
    end
    local function Load(retail)
        Environment()
        BlizzardFrames()
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
        _G.UnitClass = function() return "Warrior", "WARRIOR", 1 end
        _G.GetBuildInfo = function()
            if retail then return "12.1.7", "71586", "Dec 18 2026", 120107 end
            return "1.16.1", "70753", "Dec 18 2026", 16001
        end
        _G.GetSpellBaseCooldown = function() return 0, 1500 end
        _G.C_Spell.GetSpellCharges = function(id) return id == 999999 and { currentCharges = 1, maxCharges = 2, cooldownDuration = 20 } or nil end
        local ns = {}
        _G.ForeverEnhancedCooldownManagerDB = { useBars = true, notesSeen = "dev", helpSeen = true,
            bars = { cd = { spells = { "Moonfire", "Wrath" } } } }
        for _, file in ipairs(FILES) do assert(loadfile(file))("ForeverEnhancedCooldownManager", ns) end
        Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
        Fire("PLAYER_LOGIN")
        Fire("PLAYER_ENTERING_WORLD")
        SlashCmdList.FECM("")
        return ns, FECMFrame
    end
    for _, retail in ipairs({ true, false }) do
        local ns, w = Load(retail)
        local where = retail and " (retail)" or " (Forever)"
        Is(ns.RETAIL, retail, "the game" .. where)
        Is(w.nav.presets:IsShown() == true, not retail, "Presets in the list" .. where)
        Is(w.profileFind:IsShown() == true, not retail, "Find presets" .. where)
        w:Select("layout")
        Is(w.pages.layout.search:IsShown() == true, not retail, "Find a debuff" .. where)
        Is(ns.ShieldArc:ForMe(), retail, "Shield arc for a warrior" .. where)
        Is(#ns.ShieldArc:Themes() > 0, true, "its themes" .. where)
        Is(ns.ShieldArc:Measure(), 0, "no shield spell of its own" .. where)
        Is(ns.Pulse:BaseCooldown(999999), retail and 20 or 0, "a spell with charges pulses" .. where)
        -- Sharp art: dot for dot from 44 to 60 of the screen's pixels.
        _G.GetPhysicalScreenSize = function() return 2560, 1440 end
        local owner = { GetEffectiveScale = function() return 768 / 1440 end }
        local kit = { owner = owner, fine = true, size = 48 }
        Is(ns.Style:Dots(kit), retail and 48 or nil, "48 pixels" .. where)
        kit.size = 40
        Is(ns.Style:Dots(kit), nil, "too small" .. where)
        kit.size = 70
        Is(ns.Style:Dots(kit), nil, "too big" .. where)
        kit.size, kit.ratio = 48, .8
        Is(ns.Style:Dots(kit), nil, "not square" .. where)
        kit.ratio, kit.rounded = 1, true
        Is(ns.Style:Dots(kit), nil, "like Blizzard's" .. where)
        kit.rounded, kit.fine = false, nil
        Is(ns.Style:Dots(kit), nil, "not a cooldown icon" .. where)
        local set
        kit.fine, kit.art = true, { SetTexCoord = function(_, a, b) set = { a, b } end }
        ns.Style:Crop(kit)
        Is(set[1], retail and .125 or ns.Style.ZOOM[1], "its art's left edge" .. where)
        Is(set[2], retail and .875 or ns.Style.ZOOM[2], "and right" .. where)
        -- A cooldown begun before the computer was started (read in game, 1 Jan
        -- 2027: Dedicated Study, 23 hours, its start 4237173.231 at 303.895).
        local time, secret, askInfo = GetTime, issecretvalue, C_Spell.GetSpellCooldown
        GetTime = function() return 303.895 end
        local hidden, real, yes, begun, none = {}, true, false, false, false
        issecretvalue = function(value) return value == hidden end
        C_Spell.GetSpellCooldown = function() return { isActive = real } end
        local study = { IsActive = function() return yes end, HasStarted = function() return begun end, IsZero = function() return none end }
        Is(math.floor(ns.CooldownStart(4237173.231) + 82800 - 303.895), 24702, "its time left" .. where)
        Is(ns.CooldownStart(200), 200, "any other start as it is" .. where)
        Is(ns.OnCooldown(1225469, study), true, "on cooldown" .. where)
        yes, begun, none = hidden, hidden, hidden
        Is(ns.OnCooldown(1225469, study), true, "still in a fight" .. where)
        Is(ns.OnCooldown(5211, study), hidden, "another spell's answer as the game gives it" .. where)
        real = false
        Is(ns.OnCooldown(1225469, study), hidden, "over in the fight: the game's answer again" .. where)
        real, yes, begun, none = true, true, true, false
        Is(ns.OnCooldown(1225469, study), true, "used again" .. where)
        yes, none = false, true
        Is(ns.OnCooldown(1225469, study), false, "ready" .. where)
        yes, begun, none = hidden, hidden, hidden
        Is(ns.OnCooldown(1225469, study), hidden, "and not remembered" .. where)
        GetTime, issecretvalue, C_Spell.GetSpellCooldown = time, secret, askInfo
        -- Sharing says which game a string is from, in the other game only.
        local text = ns.ProfileShare.Export()
        Is(type(text), "string", "a string" .. where)
        local shared = ns.ProfileShare.Read(text)
        Is(shared.skipped, 0, "it reads whole" .. where)
        Is(shared.retail, retail or nil, "its game" .. where)
        Is(ns.ProfileShare.Describe(shared):find("It was made on") == nil, true, "nothing said of its own game" .. where)
        shared.retail = not retail or nil
        Is(ns.ProfileShare.Describe(shared):find(retail and "made on Forever" or "made on retail", 1, true) ~= nil, true, "the other said" .. where)
    end
    io.write(checks .. " retail checks passed\n")
end)()
`;
const file = path.join(os.tmpdir(), 'fecm-test-retail.lua');
fs.writeFileSync(file, 'FILES = { ' + files.map(f => JSON.stringify(f)).join(', ') + ' }\n' + head + body);
const cli = fs.existsSync(fengari) ? [fengari] : null;
const run = cli ? spawnSync(process.execPath, ['--max-old-space-size=6000', cli[0], file], { encoding: 'utf8' })
  : spawnSync('C:/AddonDev/_Toolchain/lua-check/node_modules/.bin/fengari.cmd', [`"${file}"`], { encoding: 'utf8', shell: true, env: { ...process.env, NODE_OPTIONS: '--max-old-space-size=6000' } });
const out = (run.stdout || '') + (run.stderr || '');
const good = /\d+ retail checks passed/.test(out);
console.log(good ? out.match(/\d+ retail checks passed/)[0] : out.split('\n').slice(-12).join('\n') || `nothing came back (exit ${run.status} ${run.signal ?? ""} ${run.error ?? ""})`);
process.exit(good ? 0 : 1);
