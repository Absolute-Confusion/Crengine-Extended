--[[--
Which slant kinds (italic, oblique) a font family offers, as crengine sees it.

Read from crengine's installed fonts cache (cache/fontlist/crengine_fonts.dat),
where crengine records how it classified each installed font face at startup:
its slant as fontconfig's FC_SLANT (the value fc-query reports): 0 (roman),
100 (italic) or 110 (oblique), and its variable font axes. A variable font's
'ital' axis counts as italic and its 'slnt' axis as oblique, as in crengine's
matchBySlantType(). Plain file reading only: no FreeType or HarfBuzz call, as
those KOReader's Android build doesn't provide.

Faces belong to families named as crengine names installed fonts: their FreeType
family name, with a width word and a spacing word on a collision in that family
(crengine's LVFontRegistry::registerInstalledFace()).

The faces read are also used to find the fonts in conflict (fontconflicts.lua).
]]

local DataStorage = require("datastorage")

local SlantInfo = {
    ROMAN = 0,
    ITALIC = 100,
    OBLIQUE = 110,
}

-- Width and spacing words, as crengine's kFcWidthWords and kFcSpacingWords (lvfntman.cpp)
local WIDTH_WORDS = { "Ultra-Condensed", "Extra-Condensed", "Condensed", "Semi-Condensed",
                      false, "Semi-Expanded", "Expanded", "Extra-Expanded", "Ultra-Expanded" }
local WIDTH_NORMAL = 5 -- no word
local SPACING_WORDS = { "Proportional", "Duospace", "Monospace", "Charcell", "Proportional" }

-- Index in WIDTH_WORDS of a FC_WIDTH value (crengine's fcWidthIndex())
local function widthIndex(fc_width)
    if fc_width < 60 then return 1 end
    if fc_width < 70 then return 2 end
    if fc_width < 80 then return 3 end
    if fc_width < 95 then return 4 end
    if fc_width <= 105 then return WIDTH_NORMAL end
    if fc_width <= 120 then return 6 end
    if fc_width <= 140 then return 7 end
    if fc_width <= 175 then return 8 end
    return 9
end

--- Name of a width (FC_WIDTH), or nil for the normal one.
function SlantInfo.getWidthName(fc_width)
    return WIDTH_WORDS[widthIndex(fc_width)] or nil
end

-- Index in SPACING_WORDS of a FC_SPACING value (crengine's fcSpacingIndex())
local function spacingIndex(fc_spacing)
    return ({ [0] = 1, [90] = 2, [100] = 3, [110] = 4 })[fc_spacing] or 5
end

--[[--
Record the width and the spacing of a face among those of its base family (crengine's _installed_masks).

@table groups those of all base families, by lowercase name
@table face
@treturn table those of its base family; mixed_widths and mixed_spacings tell if there are several
]]
function SlantInfo.addToGroup(groups, face)
    local key = face.base_family:lower()
    local group = groups[key] or {}
    groups[key] = group
    local width, spacing = widthIndex(face.fc_width), spacingIndex(face.fc_spacing)
    group.width, group.spacing = group.width or width, group.spacing or spacing
    group.mixed_widths = group.mixed_widths or width ~= group.width
    group.mixed_spacings = group.mixed_spacings or spacing ~= group.spacing
    return group
end

--- Name of a face's family, as crengine's installedName(), with addToGroup()'s result for the face.
function SlantInfo.getGroupedName(face, group)
    local name = face.base_family
    local width = WIDTH_WORDS[widthIndex(face.fc_width)]
    if group.mixed_widths and width then
        name = name .. " " .. width
    end
    if group.mixed_spacings then
        name = name .. " " .. SPACING_WORDS[spacingIndex(face.fc_spacing)]
    end
    return name
end

--- Path of crengine's installed fonts cache.
function SlantInfo.getFontsCachePath()
    return DataStorage:getDataDir() .. "/cache/fontlist/crengine_fonts.dat"
end

--[[--
The font faces recorded in crengine's installed fonts cache.

@string path the cache file (default: SlantInfo.getFontsCachePath())
@treturn table|nil list of { path, index, is_italic, slant, base_family, fc_width,
fc_spacing, weight_axis, weight_min, weight_max, ital_axis, slnt_axis, ital, slnt }, or
nil if there is no readable cache
]]
function SlantInfo.readFontsCache(path)
    local f = io.open(path or SlantInfo.getFontsCachePath(), "r")
    if not f then return end
    local header = f:read("*l")
    if not header or not header:match("^crengine%-extended fonts cache\t") then
        f:close()
        return
    end
    local faces, file_path = {}, nil
    for line in f:lines() do
        local fields = {}
        for field in (line .. "\t"):gmatch("([^\t]*)\t") do
            fields[#fields + 1] = field
        end
        if fields[1] == "F" and #fields == 4 then
            file_path = fields[2]
        elseif fields[1] == "S" and #fields == 28 and file_path then
            -- Fields as written by crengine's saveFontsCache(): face index, italic flag,
            -- slant, css family, typeface, base family, former name, width, spacing,
            -- emojis, math, small caps, then has/min/max of the wght, opsz, ital, slnt
            -- and wdth axes
            local has_ital, ital_min, ital_max = fields[20] == "1", tonumber(fields[21]), tonumber(fields[22])
            local has_slnt, slnt_min, slnt_max = fields[23] == "1", tonumber(fields[24]), tonumber(fields[25])
            local weight_min, weight_max = tonumber(fields[15]), tonumber(fields[16])
            faces[#faces + 1] = {
                path = file_path,
                index = tonumber(fields[2]),
                is_italic = fields[3] == "1", -- the italic flag of the file; slant also counts its style name
                slant = tonumber(fields[4]),
                base_family = fields[7],
                fc_width = tonumber(fields[9]),
                fc_spacing = tonumber(fields[10]),
                -- as crengine's hasWeightAxis(): a single weight if there is no axis
                weight_axis = fields[14] == "1" and weight_min < weight_max,
                weight_min = weight_min,
                weight_max = weight_max,
                -- as crengine's matchBySlantType()
                ital_axis = has_ital and ital_min < ital_max and ital_max > 0.5,
                slnt_axis = has_slnt and slnt_min < 0,
                -- ranges of these axes, if the font has them
                ital = has_ital and { ital_min, ital_max } or nil,
                slnt = has_slnt and { slnt_min, slnt_max } or nil,
            }
        end
    end
    f:close()
    return faces
end

-- Slant kinds per family (lowercase name), from the cache: built once per session
local kinds_by_family

-- The font files crengine registered this session: KOReader's font list (with the extra font
-- folders' files), as CreDocument:engineInit() registers it. The cache also keeps records of font
-- files still on disk that crengine didn't register (eg. after KOReader's system fonts are turned
-- off): those are left out. Each path with its place in the list
local function registeredFiles()
    local files = {}
    for i, path in ipairs(require("fontlist"):getFontList()) do
        if not path:find("/urw/") and not path:find("/nerdfonts/symbols.ttf") then
            files[path] = files[path] or i
        end
    end
    return files
end

--[[--
The font faces crengine registered this session (see readFontsCache()).

@treturn table|nil the faces, each also with its family, as crengine names it, and its order,
the place of its file among those registered; nil if there is no readable cache
]]
function SlantInfo.getRegisteredFaces()
    local cached = SlantInfo.readFontsCache()
    if not cached then return end
    local registered = registeredFiles()
    local faces = {}
    for _, face in ipairs(cached) do
        face.order = registered[face.path]
        if face.order then faces[#faces + 1] = face end
    end
    -- Widths and spacings present in each base family
    local groups = {}
    for _, face in ipairs(faces) do SlantInfo.addToGroup(groups, face) end
    for _, face in ipairs(faces) do
        face.family = SlantInfo.getGroupedName(face, SlantInfo.addToGroup(groups, face))
    end
    return faces
end

local function buildKinds()
    local faces = SlantInfo.getRegisteredFaces()
    if not faces then return end
    local kinds = {}
    for _, face in ipairs(faces) do
        local name = face.family
        local k = kinds[name:lower()] or { italic = false, oblique = false }
        if face.slant == SlantInfo.ITALIC or face.ital_axis then k.italic = true end
        if face.slant == SlantInfo.OBLIQUE or face.slnt_axis then k.oblique = true end
        kinds[name:lower()] = k
    end
    return kinds
end

--[[--
Slant kinds offered by a font family (as named in crengine's font list).

@treturn table|nil { italic = bool, oblique = bool }, or nil if this family isn't
among the font files crengine registered and recorded in its font cache (so
availability is unknown)
]]
function SlantInfo.getFamilyKinds(family)
    if not family or family == "" then return end
    if not kinds_by_family then
        kinds_by_family = buildKinds() -- nil without a cache: tried again next time
    end
    if not kinds_by_family then return end
    local k = kinds_by_family[family:lower()]
    return k and { italic = k.italic, oblique = k.oblique } or nil
end

return SlantInfo
