-- The fonts in conflict (Font cache menu, "Show conflicts"): files crengine takes for the same weight
-- and slant are found, sorted into different styles and copies of the same font, and the file said to be
-- used is the one crengine uses, on Android too, and in a family crengine splits by spacing. What isn't
-- a conflict isn't listed: a variable font beside fixed weights, KOReader's and Android's own copies.
-- Then the page itself: the menu entry and its number, the two sections, their explanations, a
-- conflict's files, the search with the on-screen keyboard, every way to close it.
local T = dofile(os.getenv("AT_TESTS") .. "/lib/common.lua")
T.init(false)
local lfs = require("libs/libkoreader-lfs")
local ROOT = T.WORK .. "/conflicts_android"
local SYSTEM, OWN = ROOT .. "/fonts", T.WORK .. "/conflicts_own"
for _, dir in ipairs({ ROOT, SYSTEM, OWN }) do lfs.mkdir(dir) end
local function put(file, dir, name)
    local folder = lfs.attributes(T.TESTS .. "/fonts-extra/" .. file .. ".ttf") and "/fonts-extra/" or "/fonts/"
    os.execute(("cp %q %q"):format(T.TESTS .. folder .. file .. ".ttf", dir .. "/" .. (name or file) .. ".ttf"))
end
put("StockFam-Regular", SYSTEM); put("OwnFam-Caption", OWN) -- two styles, both read as regular
put("StockLight-Light", SYSTEM); put("OwnLight-Light", OWN) -- two copies, without a regular weight
put("OwnSerif-Regular", OWN) -- a copy of KOReader's Noto Serif
put("UprFam-Bold", SYSTEM); put("UprFam-Bold", SYSTEM, "UprFam-Copy") -- both are the system's
put("TestVar-VF", OWN); put("StockVar-Regular", OWN); put("StockVar-Bold", OWN) -- a variable font and fixed weights
put("GrpCond-Regular", OWN); put("GrpCond-Condensed", OWN) -- two widths: two families
-- Two copies, then a proportional font: crengine splits the family, which reverses the copies' order
put("GrpSpace-Mono", OWN, "GrpSpace-A"); put("GrpSpace-Mono", OWN, "GrpSpace-B"); put("GrpSpace-Prop", OWN, "GrpSpace-C")
-- A folder that is also reached by a link: its files aren't copies
os.execute(("ln -s %q %q"):format(OWN, T.WORK .. "/conflicts_link"))
-- An italic whose file isn't marked as italic: crengine uses it for upright text too
put("MixFam-Regular", OWN); put("MixFam-Italic", OWN)
local function unmarkItalic(from, to)
    local f = assert(io.open(from, "rb")); local s = f:read("*a"); f:close()
    local function u16(pos) return s:byte(pos) * 256 + s:byte(pos + 1) end
    local function clearBit(pos, bit) -- pos: of a 16-bit value, from 1
        local value = u16(pos)
        if math.floor(value / bit) % 2 == 1 then value = value - bit end
        s = s:sub(1, pos - 1) .. string.char(math.floor(value / 256), value % 256) .. s:sub(pos + 2)
    end
    for i = 0, u16(5) - 1 do
        local entry = 13 + i * 16
        local start = u16(entry + 8) * 65536 + u16(entry + 10) + 1
        if s:sub(entry, entry + 3) == "OS/2" then clearBit(start + 62, 1) end -- fsSelection
        if s:sub(entry, entry + 3) == "head" then clearBit(start + 44, 2) end -- macStyle
    end
    T.writeFile(to, s)
end
unmarkItalic(OWN .. "/MixFam-Italic.ttf", OWN .. "/MixFam-Unmarked.ttf")

local n = 0
local function session(label, android, folders)
    n = n + 1
    local out = ("%s/conflicts_%d.txt"):format(T.WORK, n)
    local ok = os.execute(("%s AT_FONT_FOLDERS=%q ./luajit %q %q > %q 2>&1"):format(
        android and ("ANDROID_ROOT=%q"):format(ROOT) or "env -u ANDROID_ROOT", folders, T.TESTS .. "/lib/font_conflicts.lua", out, out .. ".log"))
    T.check(ok == 0 or ok == true, label .. " ran", true)
    local r = {}
    local f = io.open(out)
    if f then
        for line in f:lines() do
            local k, v = line:match("^([^\t]+)\t(.*)$")
            r[k] = v
        end
        f:close()
    end
    return r
end
local function is(r, key, value, label)
    T.check(r[key] == value, ("%s: %s (%s)"):format(label, tostring(value), tostring(r[key])))
end
-- The first file of each conflict against crengine's own answer, for the weights it can be asked about
local function firstOnesUsed(r, checks)
    for key, font in pairs(checks) do
        local first = (r[key] or ""):match("^[^,]+")
        T.check(first and first == r["file " .. font], ("crengine uses the first file for %s (%s, %s)"):format(font, tostring(first), tostring(r["file " .. font])))
    end
end

print("== Elsewhere than on Android")
local linux = session("not Android", false, SYSTEM .. ";" .. OWN)
is(linux, "styles StockFam 400 0", "StockFam-Regular.ttf, OwnFam-Caption.ttf (never)", "different styles")
is(linux, "copies StockLight 300 0", "StockLight-Light.ttf, OwnLight-Light.ttf", "copies; crengine takes the first for regular, the other stays light")
is(linux, "copies Noto Serif 400 0", "NotoSerif-Regular.ttf, OwnSerif-Regular.ttf (never)", "a copy of KOReader's font")
is(linux, "copies UprFam 700 0", "UprFam-Bold.ttf, UprFam-Copy.ttf (never)", "copies in the same folder")
is(linux, "copies GrpSpace Monospace 400 0", "GrpSpace-B.ttf, GrpSpace-A.ttf (never)", "a family split by spacing")
is(linux, "styles MixFam 400 0", "MixFam-Regular.ttf, MixFam-Unmarked.ttf, MixFam-Italic.ttf", "an italic not marked as italic")
is(linux, "number", "6", "no other conflict")
firstOnesUsed(linux, { ["styles StockFam 400 0"] = "StockFam", ["copies StockLight 300 0"] = "StockLight",
    ["copies Noto Serif 400 0"] = "Noto Serif", ["copies UprFam 700 0"] = "UprFam bold",
    ["copies GrpSpace Monospace 400 0"] = "GrpSpace Monospace", ["styles MixFam 400 0"] = "MixFam" })

print("== On Android")
local android = session("Android", true, SYSTEM .. ";" .. OWN)
is(android, "styles StockFam 400 0", "StockFam-Regular.ttf, OwnFam-Caption.ttf (never)", "another style replaces nothing")
is(android, "copies StockLight 300 0", "OwnLight-Light.ttf, StockLight-Light.ttf (never)", "the user's copy is used, not Android's")
is(android, "copies Noto Serif 400 0", "OwnSerif-Regular.ttf, NotoSerif-Regular.ttf (never)", "the user's copy is used, not KOReader's")
is(android, "copies UprFam 700 0", nil, "two copies of Android's own aren't listed")
is(android, "copies GrpSpace Monospace 400 0", "GrpSpace-B.ttf, GrpSpace-A.ttf (never)", "a family split by spacing")
is(android, "number", "5", "no other conflict")
firstOnesUsed(android, { ["styles StockFam 400 0"] = "StockFam", ["copies StockLight 300 0"] = "StockLight",
    ["copies Noto Serif 400 0"] = "Noto Serif", ["copies GrpSpace Monospace 400 0"] = "GrpSpace Monospace",
    ["styles MixFam 400 0"] = "MixFam" })
is(session("no conflict", true, SYSTEM), "number", "0", "without the user's fonts")

print("== A folder read by two paths")
local linked = session("linked", false, SYSTEM .. ";" .. T.WORK .. "/conflicts_link;" .. OWN)
for _, key in ipairs({ "number", "styles StockFam 400 0", "copies StockLight 300 0", "copies Noto Serif 400 0", "styles MixFam 400 0" }) do
    is(linked, key, linux[key], "each file counts once: " .. key)
end
is(linked, "copies GrpSpace Monospace 400 0", "GrpSpace-B.ttf, GrpSpace-A.ttf (never)", "each file counts once, in a family split by spacing")
T.check(linked["file GrpSpace Monospace"] == "GrpSpace-B.ttf", "crengine uses the first file there (" .. tostring(linked["file GrpSpace Monospace"]) .. ")")

print("== Names read from the files")
require("ui/elements/font_settings").getPath = function() return SYSTEM .. ";" .. OWN end
require("fontlist").fontlist = {}
load_plugin("advancedtypography.koplugin")
local FontConflicts = require("fontconflicts")
local function names(path) return table.concat({ FontConflicts.readNames(path, 0) }, " | ") end
T.check(names(OWN .. "/OwnFam-Caption.ttf") == "StockFam Caption | Caption", "full name and style: " .. names(OWN .. "/OwnFam-Caption.ttf"))
T.check(names("./fonts/noto/NotoSerif-BoldItalic.ttf") == "Noto Serif Bold Italic | Bold Italic", "full name and style: " .. names("./fonts/noto/NotoSerif-BoldItalic.ttf"))
local whole = io.open(OWN .. "/OwnFam-Caption.ttf", "rb"):read("*a")
local unreadable = true
for _, content in ipairs({ "", "wOF2" .. ("\0"):rep(200), whole:sub(1, 100), whole:sub(1, #whole / 2), ("\255"):rep(5000) }) do
    if names(T.writeFile(T.WORK .. "/damaged.ttf", content)):find("%?") then unreadable = false end
end
T.check(unreadable, "a damaged or compressed file has no name, without an error")
-- A compressed file goes by its file name, which has no punctuation
local function sections(...)
    local faces = {}
    for i, name in ipairs({ ... }) do
        faces[i] = { path = "/none/" .. i, index = 0, order = i, slant = 0, is_italic = false, full_name = name }
    end
    local styles, copies = FontConflicts.sort({ { faces = faces } })
    return #styles .. " " .. #copies
end
T.check(sections("Some* Mono Thin", "SomeMono-Thin") == "0 1" and sections("Some Mono", "SomeMono-Regular") == "0 1",
        "names differing by punctuation, spaces or \"Regular\" only: copies of a font")
T.check(sections("Some* Mono Thin", "SomeMono-Light") == "1 0", "other names: different styles")

print("== The page")
G_reader_settings:makeTrue("virtual_keyboard_enabled")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local time = require("ui/time")
local function tap(d, from_left)
    UIManager:sendEvent(Event:new("Gesture", { ges = "tap", time = time.now(),
        pos = Geom:new{ x = d.x + (from_left or math.floor(d.w / 2)), y = d.y + math.floor(d.h / 2), w = 0, h = 0 } }))
    fastforward_ui_events()
end
local function top()
    local w = UIManager._window_stack[#UIManager._window_stack]
    return w and w.widget
end
local function inStack(w)
    for _, win in ipairs(UIManager._window_stack) do if win.widget == w then return true end end
    return false
end
local readerui = T.openReader(T.writeHtml("conflicts", "<html><body><p>x</p></body></html>"))
local menu_items = {}
readerui.advancedtypography:addToMainMenu(menu_items)
local entry = menu_items.advanced_typography.sub_item_table_func()[10].sub_item_table[6]
T.check(entry.text_func() == "Show conflicts (6)" and entry.enabled_func(), "menu entry: " .. entry.text_func())
entry.callback()
UIManager:forceRePaint()
local list = top()
local function rows()
    local texts = {}
    for _, item in ipairs(list.menu.item_table) do table.insert(texts, item.text .. (item.mandatory and " = " .. item.mandatory or "")) end
    return table.concat(texts, "\n")
end
local ALL = table.concat({
    "Different styles read as the same one (2)", "MixFam · 400 (Regular) · Upright = 3 files", "StockFam · 400 (Regular) · Upright = 2 files",
    "Same font in several files (4)", "GrpSpace Monospace · 400 (Regular) · Upright = 2 files", "Noto Serif · 400 (Regular) · Upright = 2 files",
    "StockLight · 300 (Light) · Upright = 2 files", "UprFam · 700 (Bold) · Upright = 2 files" }, "\n")
T.check(rows() == ALL, "two sections, each with its number")
if rows() ~= ALL then print(rows()) end
local function row(i) return list.menu.item_group[i].dimen end
tap(row(1), 60)
T.check(top() ~= list and top().text:find("the wrong style may be shown", 1, true) ~= nil, "a tap on a section explains it")
UIManager:close(top())
-- The text shown for the conflict in a row
local function details(i)
    tap(row(i), 60)
    local viewer = top()
    local text = viewer ~= list and viewer.title .. "\n" .. viewer.text or ""
    if viewer ~= list then UIManager:close(viewer) end
    return text
end
local function shows(text, parts, label)
    local pos, missing = 1, nil
    for _, part in ipairs(parts) do -- in this order
        local _, last = text:find(part, pos, true)
        if last then pos = last + 1 else missing = missing or part end
    end
    T.check(not missing, label .. (missing and (", missing: " .. missing .. " in:\n" .. text) or ""))
end
shows(details(3), { "StockFam\nWeight: 400 (Regular)\nWidth: Normal\nStyle: Upright\n", "the wrong style may be shown",
    "Used:\nStockFam Regular\n" .. SYSTEM .. "/StockFam-Regular.ttf\n", "Not used:\nStockFam Caption\n" .. OWN .. "/OwnFam-Caption.ttf" }, "different styles: both files, the used one first")
shows(details(2), { "several of these files for upright text", "Used for upright text:\nMixFam Regular\n", "Others:\nMixFam Italic\n" .. OWN .. "/MixFam-Unmarked.ttf\n(not marked as italic)\n\n",
    "MixFam Italic\n" .. OWN .. "/MixFam-Italic.ttf" }, "different slants: tells which file isn't marked as italic")
shows(details(5), { "the others aren't needed.\n", "Used:\n", OWN .. "/GrpSpace-B.ttf\n", "Not used:\n", OWN .. "/GrpSpace-A.ttf" }, "copies: both files, the used one first")

print("== Search")
list:filterFonts("CAPTION")
T.check(rows() == "Different styles read as the same one (1)\nStockFam · 400 (Regular) · Upright = 2 files", "by a name that isn't the first file's, any case")
list:filterFonts("conflicts_own/grpspace")
T.check(rows() == "Same font in several files (1)\nGrpSpace Monospace · 400 (Regular) · Upright = 2 files", "by a path")
list:filterFonts("nothing like this")
T.check(rows() == "", "nothing found: an empty list")
list:filterFonts("")
T.check(rows() == ALL, "all of them again")
UIManager:forceRePaint()
list.search_input:onShowKeyboard()
UIManager:forceRePaint()
local keyboard = list.search_input.keyboard
tap({ x = keyboard.dimen.x, y = keyboard.dimen.y, w = keyboard.dimen.w, h = math.floor(keyboard.dimen.h * 2 / 3) })
T.check(inStack(keyboard) and list.search_input:getText() ~= "" and top() == keyboard, "a tap on the keyboard types (" .. list.search_input:getText() .. ")")
list.search_input:setText("")
list:filterFonts("")
UIManager:forceRePaint()
shows(details(2), { "MixFam\n" }, "a tap on a conflict with the keyboard open shows it")
T.check(top() == list and not inStack(keyboard), "then the list again, without the keyboard")
list.search_input:onShowKeyboard()
UIManager:forceRePaint()
tap(list.menu.custom_title_bar[1].dimen)
T.check(not inStack(list) and not inStack(list.search_input.keyboard), "Back closes the list and the keyboard")

print("== Closing the page, and its page number's dialog")
dofile(T.TESTS .. "/lib/list_page.lua")(T, function() return FontConflicts.show(FontConflicts.find()) end)

os.remove(require("datastorage"):getDataDir() .. "/cache/fontlist/crengine_fonts.dat")
T.check(entry.text_func() == "Show conflicts (0)" and entry.enabled_func() == false, "without a font cache: " .. entry.text_func() .. ", greyed out")
T.closeReader(readerui)
T.finish()
