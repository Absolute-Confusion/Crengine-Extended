-- On Android, the user's fonts replace the copies that come with KOReader and with Android, style by
-- style: from KOReader's user folder or an extra font folder, whichever of crengine and the plugin starts
-- first, also as fallback font and in a book laid out before. Styles only the others have stay in use,
-- another style with the same weight replaces nothing, a variable font replaces the weights it covers,
-- and without the user's file the others are used. The order of the families never changes. Elsewhere
-- than on Android (no ANDROID_ROOT) nothing is replaced.
local T = dofile(os.getenv("AT_TESTS") .. "/lib/common.lua")
T.init(false)
local lfs = require("libs/libkoreader-lfs")
local ROOT = T.WORK .. "/android"
local SYSTEM, OWN, OTHER = ROOT .. "/fonts", T.WORK .. "/own", T.WORK .. "/own_other"
for _, dir in ipairs({ ROOT, SYSTEM, OWN, OTHER }) do lfs.mkdir(dir) end
local function put(file, dir) os.execute(("cp %q %q"):format(T.TESTS .. "/fonts-extra/" .. file .. ".ttf", dir)) end
for _, file in ipairs({ "StockFam-Regular", "StockFam-Bold", "StockLight-Light", "StockVar-Regular", "StockVar-Bold" }) do
    put(file, SYSTEM)
end
for _, file in ipairs({ "OwnFam-Regular", "OwnLight-Light", "OwnSerif-Regular" }) do put(file, OWN) end
put("OwnFam-Caption", OTHER)

local n = 0
local function session(label, opts)
    n = n + 1
    local out = ("%s/own_%d.txt"):format(T.WORK, n)
    local ok = os.execute(("%s AT_EXTRA_FONT_FOLDERS=%q AT_STARTUP_PLUGIN=%s %s ./luajit %q %q > %q 2>&1"):format(
        opts.android and ("ANDROID_ROOT=%q"):format(ROOT) or "env -u ANDROID_ROOT", opts.folder and opts.folder .. "|1" or "",
        opts.plugin or "first", opts.system == false and "" or ("AT_SYSTEM_FONTS=%q"):format(SYSTEM),
        T.TESTS .. "/lib/own_fonts.lua", out, out .. ".log"))
    T.check(ok == 0 or ok == true, label .. " ran", true)
    local r = {}
    local f = io.open(out)
    if f then
        for line in f:lines() do
            local k, v = line:match("^([^\t]+)\t(.*)$")
            r[k] = k:find("^file ") and v:match("[^/]*$") or v
        end
        f:close()
    end
    return r
end
local function uses(r, font, file, label)
    T.check(r["file " .. font] == file, ("%s: %s from %s (%s)"):format(label, font, file, tostring(r["file " .. font])))
end
local function same(a, b, page, label)
    T.check(a["page " .. page] and a["page " .. page] ~= "BLANK" and a["page " .. page] == b["page " .. page], label)
end
local function differ(a, b, page, label)
    T.check(a["page " .. page] and b["page " .. page] and a["page " .. page] ~= b["page " .. page], label)
end

print("== Without the user's copies")
local stock = session("stock", { android = true })
uses(stock, "StockFam", "StockFam-Regular.ttf", "no copy")
uses(stock, "StockLight", "StockLight-Light.ttf", "no copy")
uses(stock, "Noto Serif", "NotoSerif-Regular.ttf", "no copy")

print("== The user's copies, alone (what they look like)")
local own = session("own", { android = true, folder = OWN, system = false })
for _, font in ipairs({ "StockFam", "StockLight" }) do
    differ(own, stock, font, font .. ": the two copies look different")
end

for _, plugin in ipairs({ "first", "last" }) do
    print("== Both, plugin loaded " .. plugin)
    local both = session("both " .. plugin, { android = true, folder = OWN, plugin = plugin })
    uses(both, "StockFam", "OwnFam-Regular.ttf", "both")
    same(both, own, "StockFam", "StockFam is drawn from the user's file")
    uses(both, "StockFam bold", "StockFam-Bold.ttf", "a style only the system has")
    same(both, stock, "StockFam bold", "StockFam's bold is drawn as before")
    uses(both, "StockLight", "OwnLight-Light.ttf", "a family without a regular weight")
    same(both, own, "StockLight", "StockLight is drawn from the user's file")
    uses(both, "Noto Serif", "OwnSerif-Regular.ttf", "KOReader's own font")
    differ(both, stock, "Noto Serif", "Noto Serif is drawn from the user's file")
    uses(both, "Noto Serif bold", "NotoSerif-Bold.ttf", "a style only KOReader has")
    same(both, stock, "Noto Serif bold", "Noto Serif's bold is drawn as before")
    differ(both, stock, "NoQFam", "a missing character comes from the user's copy of the fallback font")
    same(both, own, "NoQFam", "the same one as without the system's fonts")
    T.check(both.families == stock.families, "same families, in the same order")
end

print("== A variable font in KOReader's user folder")
uses(stock, "TestVar", "TestVar-VF.ttf", "instead of the system's fixed weights")
uses(stock, "TestVar bold", "TestVar-VF.ttf", "instead of the system's fixed weights")
same(stock, session("variable alone", { android = true, system = false }), "TestVar bold", "TestVar's bold is drawn from it")

print("== Another style with the same weight")
local other = session("other style", { android = true, folder = OTHER })
uses(other, "StockFam", "StockFam-Regular.ttf", "Caption isn't Regular")
same(other, stock, "StockFam", "StockFam is drawn as before")

print("== A book laid out before")
local cached = session("cached", { android = true, folder = OWN }) -- its cache is from the session before, with the system's
os.execute(("rm -rf %q"):format(require("datastorage"):getDataDir() .. "/cache/cr3cache"))
local fresh = session("fresh", { android = true, folder = OWN })
T.check(cached["cache found"] == "yes" and fresh["cache found"] == "no", "its cache was there, then not")
same(cached, fresh, "cached book", "it's laid out again with the user's file")
differ(cached, stock, "cached book", "it was drawn from the system's")

print("== The user's copies removed")
local removed = session("removed", { android = true })
local all = true
for k, v in pairs(stock) do all = all and (removed[k] == v or k == "cache found") end
T.check(all, "everything as at first")

print("== Not on Android")
local linux = session("linux", { folder = OWN })
uses(linux, "StockFam", "StockFam-Regular.ttf", "nothing replaced")
uses(linux, "TestVar", "StockVar-Regular.ttf", "nothing replaced")
uses(linux, "Noto Serif", "NotoSerif-Regular.ttf", "nothing replaced")

T.finish()
