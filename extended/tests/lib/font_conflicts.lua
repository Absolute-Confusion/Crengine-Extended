-- One KOReader session with KOReader's own fonts and those of the folders AT_FONT_FOLDERS (";" between
-- them; one is Android's if ANDROID_ROOT is its parent). The fonts in conflict, as the plugin's "Show
-- conflicts" has them, and the files crengine uses are written to the file given as argument. Run by
-- 19_font_conflicts.lua, each time in a new process.
local T = dofile(os.getenv("AT_TESTS") .. "/lib/common.lua")
T.init(false)
require("ui/elements/font_settings").getPath = function() return os.getenv("AT_FONT_FOLDERS") end
require("fontlist").fontlist = {} -- built by the test setup, before that: built again when needed
load_plugin("advancedtypography.koplugin")
local cre = require("document/credocument"):engineInit()
local FontConflicts = require("fontconflicts")

local out = assert(io.open(arg[1], "w"))
local conflicts = FontConflicts.find()
local styles, copies = FontConflicts.sort(conflicts)
out:write("number\t", #conflicts, "\n")
for section, list in pairs({ styles = styles, copies = copies }) do
    for _, conflict in ipairs(list) do
        local used = conflict.faces[1]
        local files = {}
        for i, face in ipairs(conflict.faces) do
            files[i] = face.path:match("[^/]*$") .. (i > 1 and FontConflicts.isNeverUsed(face, used) and " (never)" or "")
        end
        out:write(("%s %s %d %d\t%s\n"):format(section, used.family, used.weight_min, used.slant, table.concat(files, ", ")))
    end
end
for _, family in ipairs(cre.getFontFaces()) do
    for _, style in ipairs({ { "", false, false }, { " bold", true, false }, { " italic", false, true } }) do
        local file = cre.getFontFaceFilenameAndFaceIndex(family, style[2], style[3])
        if file then out:write("file ", family, style[1], "\t", file:match("[^/]*$"), "\n") end
    end
end
out:close()
