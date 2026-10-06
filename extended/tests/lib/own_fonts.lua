-- One KOReader session on an Android-like font setup: KOReader's own fonts, a system folder
-- (AT_SYSTEM_FONTS; Android's when ANDROID_ROOT is its parent), and the user's: the test fonts and
-- the extra font folders. Which file crengine uses for some fonts, and what is drawn, are written to the
-- file given as argument. Run by 18_own_fonts_first.lua, each time in a new process.
-- AT_STARTUP_PLUGIN: "first", the plugin loaded before crengine starts; "last", after.
local T = dofile(os.getenv("AT_TESTS") .. "/lib/common.lua")
T.init(false)
T.extraFontFoldersFromEnv()
-- As FontSettings:getPath() on Android: the user's folder, then the system's
local system = os.getenv("AT_SYSTEM_FONTS")
require("ui/elements/font_settings").getPath = function()
    return os.getenv("XDG_DATA_HOME") .. "/fonts" .. (system and ";" .. system or "")
end
require("fontlist").fontlist = {} -- built by the test setup, before that: built again when needed
local plugin = os.getenv("AT_STARTUP_PLUGIN")
if plugin == "first" then load_plugin("advancedtypography.koplugin") end
local cre = require("document/credocument"):engineInit()
if plugin == "last" then load_plugin("advancedtypography.koplugin") end

local out = assert(io.open(arg[1], "w"))
out:write("families\t", table.concat(cre.getFontFaces(), "|"), "\n")
local html = {}
local cases = {}
for _, family in ipairs({ "StockFam", "StockLight", "TestVar", "Noto Serif", "NoQFam" }) do
    for _, bold in ipairs({ false, true }) do
        local id = family .. (bold and " bold" or "")
        out:write("file ", id, "\t", tostring((cre.getFontFaceFilenameAndFaceIndex(family, bold, false))), "\n")
        table.insert(cases, id)
        table.insert(html, ([[<p style="font-family: '%s'; font-weight: %s">quick jumping fox 0123456789</p>]]):format(
            family, bold and "bold" or "normal"))
    end
end
local head = "<html><head><style>p{page-break-before:always; margin:0; font-size:24px}</style></head><body>"
local W, H = 700, 100
local doc = T.openPaged(T.writeHtml("own_fonts", head .. table.concat(html, "\n") .. "</body></html>"), W, H)
doc._document:setStringProperty("crengine.font.fallback.faces", "Noto Serif") -- draws NoQFam's missing "q"
T.rerender(doc)
for n, id in ipairs(cases) do out:write("page ", id, "\t", (T.pagePrint(doc, n, W, H)), "\n") end
doc:close()
-- A book with a cache file, which the next session finds (written once, so that it stays the same)
local book = T.BOOKS .. "/own_fonts_cached.epub"
if not io.open(book) then
    T.writeEpub("own_fonts_cached", [[<p style="font-family: 'StockFam'; font-size: 24px">]] .. ("quick jumping fox "):rep(60) .. "</p>")
end
local function bookCache()
    local dir = require("datastorage"):getDataDir() .. "/cache/cr3cache"
    for f in require("libs/libkoreader-lfs").dir(dir) do
        if f:find("own_fonts_cached", 1, true) then return "yes" end
    end
    return "no"
end
out:write("cache found\t", bookCache(), "\n")
local readerui = T.openReader(book)
local bb = T.paint(readerui)
out:write("page cached book\t", table.concat((T.linePrints(bb, T.findLines(bb))), " "), "\n")
bb:free()
T.closeReader(readerui)
out:close()
