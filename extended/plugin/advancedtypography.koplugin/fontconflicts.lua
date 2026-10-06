--[[--
Font conflicts (Font cache menu, "Show conflicts"): the fonts of which crengine can use only one
file, though there are several, as it can't tell them apart.

They're found from crengine's installed fonts cache (slantinfo.lua), with the rules crengine chooses
a font by (LVFontSelector, lvfntman.cpp). The names shown are read from the font files, when the
list is opened. It only shows them: which file is used stays as it is.
]]

local FontChooser = require("fontchooser")
local InfoMessage = require("ui/widget/infomessage")
local SlantInfo = require("slantinfo")
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")
local ffiUtil = require("ffi/util")
local T = ffiUtil.template

local FontConflicts = {}

-- Whether crengine could choose either of two faces of a family for the same text: it then takes
-- the one registered first. Fixed weights have to be the same, and those of variable fonts to
-- overlap (a fixed weight is always chosen before a variable font). Upright text uses the faces
-- not flagged as italic, even if their style name says they're slanted
local function compete(a, b)
    if a.weight_axis ~= b.weight_axis then return false end
    if a.weight_axis then
        if a.weight_max <= b.weight_min or b.weight_max <= a.weight_min then return false end
    elseif a.weight_min ~= b.weight_min then
        return false
    end
    local function isItalic(face) return face.slant == SlantInfo.ITALIC or face.ital_axis end
    local function isOblique(face) return face.slant == SlantInfo.OBLIQUE or face.slnt_axis end
    return not a.is_italic and not b.is_italic
        or isItalic(a) and isItalic(b)
        or isOblique(a) and isOblique(b)
end

-- Whether a font file comes with KOReader or with Android, as crengine's isStockFontFile(); all
-- others are the user's
local ANDROID_ROOT = os.getenv("ANDROID_ROOT")
if ANDROID_ROOT == "" then ANDROID_ROOT = nil end
local function isStock(path)
    return path:sub(1, 1) ~= "/" or ANDROID_ROOT ~= nil and util.stringStartsWith(path, ANDROID_ROOT .. "/fonts/")
end

-- Which font a face is: a file reached by several paths (a link to its folder) is only one
local function getFontId(face)
    face.font_id = face.font_id or (ffiUtil.realpath(face.path) or face.path) .. "\t" .. face.index
    return face.font_id
end

--[[--
The conflicts among the fonts crengine registered this session. Those of KOReader's and Android's
own fonts only are left out: nothing can be done about them.

@treturn table|nil list of { faces = <the faces in conflict> }; its registered field has all faces, in
the order they were registered in. nil if there is no font cache
]]
function FontConflicts.find()
    local faces = SlantInfo.getRegisteredFaces()
    if not faces then return end
    local function byOrder(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.index < b.index
    end
    table.sort(faces, byOrder)
    local families = {}
    for _, face in ipairs(faces) do
        local key = face.family:lower()
        families[key] = families[key] or {}
        table.insert(families[key], face)
    end
    local conflicts = { registered = faces }
    for _, family in pairs(families) do
        local groups = {}
        for _, face in ipairs(family) do
            -- Joins all the groups it competes with
            local group, others = { face }, {}
            for _, other_group in ipairs(groups) do
                local competes = false
                for _, other in ipairs(other_group) do
                    competes = competes or compete(face, other)
                end
                if competes then
                    for _, other in ipairs(other_group) do table.insert(group, other) end
                else
                    table.insert(others, other_group)
                end
            end
            table.insert(others, group)
            groups = others
        end
        for _, group in ipairs(groups) do
            local all_stock, all_same = true, true
            if #group > 1 then
                for _, face in ipairs(group) do
                    all_stock = all_stock and isStock(face.path)
                    all_same = all_same and getFontId(face) == getFontId(group[1])
                end
            end
            if #group > 1 and not all_stock and not all_same then
                table.sort(group, byOrder)
                table.insert(conflicts, { faces = group })
            end
        end
    end
    table.sort(conflicts, function(a, b)
        a, b = a.faces[1], b.faces[1]
        local family_a, family_b = a.family:lower(), b.family:lower()
        if family_a ~= family_b then return family_a < family_b end
        if a.weight_min ~= b.weight_min then return a.weight_min < b.weight_min end
        if a.slant ~= b.slant then return a.slant < b.slant end
        return byOrder(a, b)
    end)
    return conflicts
end

local function u16(s, pos)
    local a, b = s:byte(pos, pos + 1)
    return a * 0x100 + b
end
local function u32(s, pos)
    return u16(s, pos) * 0x10000 + u16(s, pos + 2)
end

-- UTF-16BE to UTF-8
local function fromUtf16(s)
    local chars = {}
    local high
    for pos = 1, #s - 1, 2 do
        local c = u16(s, pos)
        if c >= 0xD800 and c < 0xDC00 then
            high = c
        else
            if high and c >= 0xDC00 and c < 0xE000 then
                c = 0x10000 + (high - 0xD800) * 0x400 + c - 0xDC00
            end
            high = nil
            if c > 0 then table.insert(chars, util.unicodeCodepointToUtf8(c)) end
        end
    end
    return table.concat(chars)
end

--[[--
Read the names of a font from the "name" table of its file.

@string path the font file
@int index the font's index in it (in a collection, .ttc)
@treturn string|nil its full name, eg. "Lora Bold Italic"
@treturn string|nil its style name, the one FreeType gives crengine, eg. "Bold Italic"
]]
function FontConflicts.readNames(path, index)
    local file = io.open(path, "rb")
    if not file then return end
    local ok, full, style = pcall(function()
        local function read(offset, length)
            assert(length <= 0x100000 and file:seek("set", offset))
            local data = file:read(length)
            assert(data and #data == length)
            return data
        end
        local start = read(0, 4) == "ttcf" and u32(read(12 + 4 * index, 4), 1) or 0
        local directory = read(start + 12, u16(read(start + 4, 2), 1) * 16)
        local tables = {}
        for pos = 1, #directory, 16 do
            tables[directory:sub(pos, pos + 3)] = { u32(directory, pos + 8), u32(directory, pos + 12) }
        end
        local data = read(tables["name"][1], tables["name"][2])
        local names, ranks = {}, {}
        for i = 0, u16(data, 3) - 1 do
            local pos = 7 + i * 12
            local platform, language, id = u16(data, pos), u16(data, pos + 4), u16(data, pos + 6)
            -- English is preferred, first among the names for Windows
            local rank = platform == 3 and language % 0x400 == 9 and 4
                or platform == 1 and language == 0 and 3
                or platform == 0 and 2
                or 1
            if rank > (ranks[id] or 0) then
                local offset = u16(data, 5) + u16(data, pos + 10)
                local value = data:sub(offset + 1, offset + u16(data, pos + 8))
                names[id] = platform == 1 and value:gsub("[\128-\255]", "?") or fromUtf16(value)
                ranks[id] = rank
            end
        end
        -- FreeType leaves out the WWS style name if the OS/2 table says the others are WWS ones
        local os2 = tables["OS/2"]
        local is_wws = os2 and math.floor(u16(read(os2[1] + 62, 2), 1) / 0x100) % 2 == 1
        return names[4], not is_wws and names[22] or names[17] or names[2]
    end)
    file:close()
    if ok then return full, style end
end

-- Names are compared as crengine does (getComparableStyleName()): "Semi Bold Italic" is "SemiBold Italic"
local function simplifyName(name)
    return (name:lower():gsub("[ _-]", ""):gsub("regular", ""))
end

-- Reads the names of a face, once. Without any (a compressed or a damaged file), its file's name is used
local function readFaceNames(face)
    if not face.full_name then
        local full, style = FontConflicts.readNames(face.path, face.index)
        local filename = face.path:match("([^/]*)%.[^.]*$") or face.path
        face.has_name = full ~= nil
        face.full_name = full or filename
        face.style_name = style or filename
    end
end

-- Whether crengine, on Android, uses the user's face instead of the stock one, as its isUsersCopy()
local function isUsersCopy(user, stock)
    local function covers(name)
        local user_axis, stock_axis = user[name], stock[name]
        return not stock_axis or stock_axis[1] == stock_axis[2]
            or user_axis and user_axis[1] <= stock_axis[1] and stock_axis[2] <= user_axis[2]
    end
    if user.base_family ~= stock.base_family or user.slant ~= stock.slant or user.is_italic ~= stock.is_italic
            or not covers("slnt") or not covers("ital") then
        return false
    end
    if user.weight_axis then
        return user.weight_min <= stock.weight_min and stock.weight_max <= user.weight_max
    end
    if stock.weight_axis or user.weight_min ~= stock.weight_min then return false end
    readFaceNames(user)
    readFaceNames(stock)
    return simplifyName(user.style_name) == simplifyName(stock.style_name)
end

-- On Android, as crengine's replaceStockFaces(): puts the user's faces in the place of KOReader's
-- and Android's copies. Returns true if the face has been dealt with, false if it is still to be added
local function replaceStock(family, face)
    local stock, replaced = isStock(face.path), false
    local i = 1
    while i <= #family do
        local other = family[i]
        if isStock(other.path) ~= stock and isUsersCopy(stock and other or face, stock and face or other) then
            if stock then return true end
            if replaced then
                table.remove(family, i)
                i = i - 1
            else
                family[i] = face
                replaced = true
            end
        end
        i = i + 1
    end
    return replaced
end

-- Gives each face its place in crengine's list of its family, as crengine uses the first of the
-- faces in conflict: none for those it left out. As its registerInstalledFace(): the faces are added
-- one by one, and when a second width or spacing appears in a base family, those that get another
-- name are added again, last ones first. Also gives the weight crengine takes the face for, as its
-- regularizeWeights()
local function setPlacesInCrengine(faces)
    local families, nb_families = {}, 0 -- by lowercase name: lists of faces, with their names and numbers
    local names, groups = {}, {}
    local function add(face, group)
        local key = names[face]:lower()
        if not families[key] then
            nb_families = nb_families + 1
            families[key] = { name = key, number = nb_families }
        end
        table.insert(families[key], face)
        group.families = group.families or {}
        group.families[key] = true
    end
    local function regroup(base_family, group)
        local list, renamed = {}, {}
        for key in pairs(group.families) do
            if families[key] then table.insert(list, families[key]) end
        end
        table.sort(list, function(a, b) return a.number > b.number end)
        for _, family in ipairs(list) do
            for i = #family, 1, -1 do
                local face = family[i]
                local name = SlantInfo.getGroupedName(face, group)
                if face.base_family:lower() == base_family and name ~= names[face] then
                    names[face] = name
                    table.insert(renamed, face)
                    table.remove(family, i)
                end
            end
            if #family == 0 then families[family.name] = nil end
        end
        for _, face in ipairs(renamed) do add(face, group) end
    end
    for _, face in ipairs(faces) do
        local base_family = face.base_family:lower()
        local old = groups[base_family] or {}
        local mixed_widths, mixed_spacings = old.mixed_widths, old.mixed_spacings
        local group = SlantInfo.addToGroup(groups, face)
        names[face] = SlantInfo.getGroupedName(face, group)
        local family = ANDROID_ROOT and families[names[face]:lower()]
        if not family or not replaceStock(family, face) then add(face, group) end
        if old == group and (mixed_widths ~= group.mixed_widths or mixed_spacings ~= group.mixed_spacings) then
            regroup(base_family, group)
        end
    end
    for _, family in pairs(families) do
        -- The regular and the bold face, not italic and italic: those nearest to 400 and 700
        local nearest = {}
        for place, face in ipairs(family) do
            face.place = place
            if not face.weight_axis then
                local bold = face.weight_min >= 700
                local kind = (bold and "bold" or "regular") .. (face.is_italic and " italic" or "")
                local distance = math.abs(face.weight_min - (bold and 700 or 401))
                if not nearest[kind] or distance < nearest[kind].distance then
                    nearest[kind] = { face = face, distance = distance, weight = bold and 700 or 400 }
                end
            end
        end
        for _, kind in pairs(nearest) do kind.face.regularized_weight = kind.weight end
    end
end

--- Whether a font is slanted, by its style name, though its file isn't marked as italic: crengine then
--- uses it for upright text too.
function FontConflicts.isUnmarkedSlanted(face)
    return face.slant ~= SlantInfo.ROMAN and not face.is_italic
end

--[[--
Tell the conflicts between different styles from those between copies of the same font, by the
full names in the files: a style name can be wrong (that's often why there is a conflict).
Puts the file crengine uses first in each. When slanted fonts not marked as italic compete with
upright ones, it's the file used for upright text, and the conflict gets mixed_slants. This reads the files.

@table conflicts from find()
@treturn table the conflicts between different styles
@treturn table those between copies or versions of the same font
]]
function FontConflicts.sort(conflicts)
    if conflicts.registered then -- once is enough
        setPlacesInCrengine(conflicts.registered)
        conflicts.registered = nil
    end
    local styles, copies = {}, {}
    for _, conflict in ipairs(conflicts) do
        local names, nb_names = {}, 0
        local has_upright, has_unmarked = false, false
        for _, face in ipairs(conflict.faces) do
            has_upright = has_upright or face.slant == SlantInfo.ROMAN
            has_unmarked = has_unmarked or FontConflicts.isUnmarkedSlanted(face)
            readFaceNames(face)
            -- Without punctuation either: "DraftingMono-Thin", a file's name, is "Drafting* Mono Thin"
            local name = simplifyName(face.full_name):gsub("%p", "")
            if not names[name] then nb_names = nb_names + 1 end
            names[name] = true
        end
        conflict.mixed_slants = has_upright and has_unmarked
        table.sort(conflict.faces, function(a, b)
            if conflict.mixed_slants and a.is_italic ~= b.is_italic then return b.is_italic end
            local place_a, place_b = a.place or math.huge, b.place or math.huge
            if place_a ~= place_b then return place_a < place_b end
            if a.order ~= b.order then return a.order < b.order end
            return a.index < b.index
        end)
        -- Only the first path of each file
        local faces, listed = {}, {}
        for _, face in ipairs(conflict.faces) do
            if not listed[getFontId(face)] then table.insert(faces, face) end
            listed[getFontId(face)] = true
        end
        conflict.faces = faces
        table.insert(nb_names > 1 and styles or copies, conflict)
    end
    return styles, copies
end

--[[--
Whether crengine never uses a face, as it always uses another one instead. It can use both of those
in conflict: for other weights, if they're variable fonts, or as one of them only is flagged italic.

@table face one of the faces in conflict, from sort()
@table used the first of them
@treturn boolean
]]
function FontConflicts.isNeverUsed(face, used)
    if not face.place then return true end -- crengine left it out
    if face.slant ~= used.slant or face.is_italic ~= used.is_italic or face.ital_axis ~= used.ital_axis
            or face.slnt_axis ~= used.slnt_axis then
        return false
    end
    if face.weight_axis then
        return used.weight_min <= face.weight_min and face.weight_max <= used.weight_max
    end
    return (face.regularized_weight or face.weight_min) == (used.regularized_weight or used.weight_min)
end

local WEIGHT_NAMES = {
    [100] = _("Thin"), [200] = _("ExtraLight"), [300] = _("Light"), [350] = _("Book"), [400] = _("Regular"),
    [450] = _("Book/Medium"), [500] = _("Medium"), [550] = _("Medium/SemiBold"), [600] = _("SemiBold"),
    [700] = _("Bold"), [800] = _("ExtraBold"), [900] = _("Black"), [950] = _("ExtraBlack"),
}

local function weightText(face)
    if face.weight_axis then
        return T(_("%1 to %2 (variable)"), face.weight_min, face.weight_max)
    end
    local name = WEIGHT_NAMES[face.weight_min]
    return name and face.weight_min .. " (" .. name .. ")" or tostring(face.weight_min)
end

local function slantText(face)
    return face.slant == SlantInfo.ITALIC and _("Italic")
        or face.slant == SlantInfo.OBLIQUE and _("Oblique")
        or _("Upright")
end

-- The list, in the font chooser's page
local ConflictsList = FontChooser:extend{
    search_hint = _("Search conflicts..."),
    sections = nil, -- { title = <with %1 for their number>, info = <explanation>, conflicts = <list> }
}

function ConflictsList:loadFonts()
    self.all_fonts = "" -- the search text: all of them
end

function ConflictsList:filterFonts(query)
    self.menu:switchItemTable(nil, self:getMenuItems(query))
end

function ConflictsList:getMenuItems(query)
    query = query:lower()
    local function isFound(conflict)
        for _, face in ipairs(conflict.faces) do
            for _, text in ipairs({ face.family, face.full_name, face.path }) do
                if text:lower():find(query, 1, true) then return true end
            end
        end
        return false
    end
    local items = {}
    for __, section in ipairs(self.sections) do
        local found = {}
        for __, conflict in ipairs(section.conflicts) do
            if isFound(conflict) then
                local face = conflict.faces[1]
                table.insert(found, {
                    text = face.family .. " · " .. weightText(face) .. " · " .. slantText(face),
                    mandatory = T(_("%1 files"), #conflict.faces),
                    callback = function() self:showConflict(section, conflict) end,
                })
            end
        end
        if #found > 0 then
            table.insert(items, {
                text = T(section.title, #found),
                bold = true,
                callback = function() UIManager:show(InfoMessage:new{ text = section.info }) end,
            })
            for __, item in ipairs(found) do table.insert(items, item) end
        end
    end
    return items
end

function ConflictsList:showConflict(section, conflict)
    self.search_input:onCloseKeyboard()
    local used = conflict.faces[1]
    local others_never_used = true
    for i = 2, #conflict.faces do
        others_never_used = others_never_used and FontConflicts.isNeverUsed(conflict.faces[i], used)
    end
    local lines = {
        T(_("Weight: %1"), weightText(used)),
        T(_("Width: %1"), SlantInfo.getWidthName(used.fc_width) or _("Normal")),
        T(_("Style: %1"), slantText(used)),
        "",
        not conflict.mixed_slants and section.info
            or _("crengine can use several of these files for upright text: a slanted font counts as upright too if its file isn't marked as italic. If upright text is shown slanted, remove the slanted files that aren't marked as italic, then restart KOReader."),
    }
    for i, face in ipairs(conflict.faces) do
        table.insert(lines, "")
        if i <= 2 then
            table.insert(lines, i == 1 and (conflict.mixed_slants and _("Used for upright text:") or _("Used:"))
                or others_never_used and _("Not used:") or _("Others:"))
        end
        if face.has_name then table.insert(lines, face.full_name) end
        table.insert(lines, face.index > 0 and T(_("%1 (font %2 in it)"), face.path, face.index + 1) or face.path)
        if conflict.mixed_slants and FontConflicts.isUnmarkedSlanted(face) then
            table.insert(lines, _("(not marked as italic)"))
        end
    end
    UIManager:show(TextViewer:new{
        title = used.family,
        text = table.concat(lines, "\n"),
    })
end

--[[--
Show the conflicts, in two sections. Reading the files can take a moment: a message says so.

@table conflicts from find()
]]
function FontConflicts.show(conflicts)
    local message = InfoMessage:new{ text = _("Reading the fonts…") }
    UIManager:show(message)
    UIManager:forceRePaint()
    local styles, copies = FontConflicts.sort(conflicts)
    UIManager:close(message)
    local list = ConflictsList:new{
        sections = {
            {
                title = _("Different styles read as the same one (%1)"),
                info = _("crengine reads these files as the same weight and slant and uses only one of them, so the wrong style may be shown. To choose the style, keep only its file, then restart KOReader."),
                conflicts = styles,
            },
            {
                title = _("Same font in several files (%1)"),
                info = _("Copies or versions of the same font. crengine uses only one of the files, the others aren't needed.")
                    .. (ANDROID_ROOT and " " .. _("Your files are used before KOReader's and Android's.") or ""),
                conflicts = copies,
            },
        },
    }
    UIManager:show(list)
    return list
end

return FontConflicts
