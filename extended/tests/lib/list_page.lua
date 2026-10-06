-- Shared by the suites of the plugin's list pages (the font list, the font conflicts): the ways to
-- close them, by touch and with the Back key, and the search of the page number's dialog. A page
-- left on screen with its list closed (its widgets freed) makes KOReader crash when it's drawn
-- again, so each step is followed by a full redraw.
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Key = require("device/key")
local time = require("ui/time")

local function inStack(w)
    for _, win in ipairs(UIManager._window_stack) do if win.widget == w then return true end end
    return false
end

local function redraw()
    fastforward_ui_events()
    UIManager:setDirty("all", "full")
    UIManager:forceRePaint()
end

local function gesture(ges, page, args)
    args.ges, args.time = ges, time.now()
    local d = args.on or page.menu.item_group[2].dimen
    args.pos = Geom:new{ x = d.x + math.floor(d.w / 2), y = d.y + math.floor(d.h / 2), w = 0, h = 0 }
    UIManager:sendEvent(Event:new("Gesture", args))
    redraw()
end

local CLOSING = {
    { "a swipe down", function(page) gesture("swipe", page, { direction = "south", distance = 300 }) end },
    { "a multiswipe", function(page) gesture("multiswipe", page, { direction = "south", distance = 300, multiswipe_directions = "east south" }) end },
    { "the Back key", function() UIManager:sendEvent(Event:new("KeyPress", Key:new("Back", {}))); redraw() end },
}

-- T: the suites' helpers; show: opens the page and returns it
return function(T, show)
    local function open()
        local page = show()
        redraw()
        return page
    end
    for _, closing in ipairs(CLOSING) do
        local label, close = unpack(closing)
        local page = open()
        local ok, err = pcall(close, page)
        T.check(ok and not inStack(page), label .. " closes the page" .. (ok and "" or ": " .. err))
        if inStack(page) then UIManager:close(page) end

        page = open()
        gesture("tap", page, { on = page.search_input.dimen })
        local keyboard = page.search_input.keyboard
        local shown = inStack(keyboard)
        local swiped
        ok, err = pcall(function()
            close(page)
            swiped = inStack(page) and not inStack(keyboard)
            gesture("swipe", page, { direction = "west", distance = 300 }) -- the list still works
        end)
        T.check(shown and ok and swiped and page.menu.page == math.min(2, page.menu.page_num),
                label .. " with the keyboard open closes the keyboard only" .. (ok and "" or ": " .. err))
        ok, err = pcall(close, page)
        T.check(ok and not inStack(page) and not inStack(keyboard), "again, it closes the page" .. (ok and "" or ": " .. err))
        for _, w in ipairs({ keyboard, page }) do if inStack(w) then UIManager:close(w) end end
    end

    -- The page number's dialog: its search finds the text as typed, also what Lua patterns use
    local page = open()
    local entries = page.menu.item_table
    local name = entries[#entries].text
    local wrong
    for _, text in ipairs({ name:upper(), name:sub(2, 4), "(", "[", "%", ".", "-", "(%", "no such entry" }) do
        for _, button in ipairs({ "Search", "Go to letter" }) do
            local expected
            for i, entry in ipairs(entries) do
                local pos = entry.text:lower():find(text:lower(), 1, true)
                if pos and (pos == 1 or button == "Search") then expected = i; break end
            end
            page.menu.search_index, page.menu.search_string = nil, nil
            page.menu:onGotoPage(1)
            local info = page.menu.page_info_text
            info:onInput(info.hold_input)
            info.input_dialog:setInputText(text)
            local ok, err = pcall(function()
                for _, row in ipairs(info.input_dialog.buttons) do
                    for _, b in ipairs(row) do if b.text == button then b.callback() end end
                end
                redraw()
            end)
            if not ok or page.menu.page ~= (expected and page.menu:getPageNumber(expected) or 1) or inStack(info.input_dialog) then
                wrong = wrong or ("%s %q: %s"):format(button, text, ok and "page " .. page.menu.page or err)
            end
            if inStack(info.input_dialog) then UIManager:close(info.input_dialog) end
        end
    end
    T.check(not wrong, "the page number's dialog searches the text as typed" .. (wrong and ", wrong: " .. wrong or ""))
    UIManager:close(page)
end
