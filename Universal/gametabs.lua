-- Dawn's Scriptbase
-- Universal/gametabs.lua
-- Game side tabs (between Universal and Other). Game scripts add one through
-- Dawn.AddGame. Adding a game that's already loaded replaces its tab, so you
-- never get two of the same game. Different games stack up.

local FIRST_GAME_ORDER = 100

return function(GUI, GuiData, layout, Options)
    local style = Options.Style
    local keybinds = Options.Keybinds
    local tracker = Options.Tracker
    local onChanged = Options.OnChanged

    local games = {}
    local nextOrder = FIRST_GAME_ORDER

    local function Changed()
        if onChanged then
            onChanged()
        end
    end

    local function Message(page, text)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.Size = UDim2.new(1, -40, 0, 60)
        label.LayoutOrder = 1000
        label.Text = text
        label.TextSize = 14
        label.Font = Enum.Font.GothamMedium
        label.TextColor3 = style.Text
        label.TextTransparency = 0.25
        label.TextWrapped = true
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Top
        label.Parent = page.Frame

        return label
    end

    -- The `tab` object a game's Build function gets.
    local function NewContext(gameData)
        local tab = {
            Id = gameData.Id,
            Name = gameData.Name,

            GUI = GUI,
            Style = style,
            Dawn = Options.Dawn,

            -- Survives updates and reloads of this game. Keep toggle states etc. here.
            Data = gameData.Data,

            -- Anything added here is cleaned up when the tab is removed or rebuilt.
            Cleanup = gameData.Cleanup
        }

        -- Adds a top tab to this game's side tab and returns its page.
        -- Put widgets in page.Frame (stacked by LayoutOrder) or page.Root (free placement).
        function tab:AddTop(id, text)
            return layout:AddTop(gameData.SideId, id, text or id)
        end

        function tab:GetPage(id)
            return layout:GetPage(gameData.SideId, id)
        end

        -- Adds a row to the keybinds list (Settings > Main) that belongs to this game.
        function tab:AddKeybind(name, keybindOptions)
            local fullName = gameData.Id .. "." .. name
            local copy = table.clone(keybindOptions or {})

            copy.Text = gameData.Name .. ": " .. tostring(copy.Text or name)

            local selector = keybinds.Add(fullName, copy)

            gameData.Cleanup:Add(function()
                keybinds.Remove(fullName)
            end)

            return selector
        end

        -- A module that belongs to this game (shows in Active Modules under the
        -- game's name, and is removed with the tab). definition: see modules.lua.
        function tab:AddModule(definition)
            local copy = table.clone(definition)

            copy.Id = gameData.Id .. "." .. tostring(definition.Id)
            copy.Group = gameData.Name
            copy.GameId = gameData.Id

            local module = Options.Modules.Add(copy)

            gameData.Cleanup:Add(function()
                Options.Modules.Remove(copy.Id)
            end)

            return module
        end

        -- The switch + keybind + Toggle/Hold row for one of this game's modules.
        function tab:CreateModuleRow(moduleId, parent, rowOptions)
            return Options.Modules.CreateRow(gameData.Id .. "." .. tostring(moduleId), parent, rowOptions)
        end

        -- Connections, instances, threads, functions or anything with :Destroy().
        function tab:Add(resource, method)
            return gameData.Cleanup:Add(resource, method)
        end

        function tab:SetName(text)
            gameData.Name = tostring(text)
            tab.Name = gameData.Name
            layout:SetSideText(gameData.SideId, gameData.Name)
        end

        function tab:Select()
            layout:SelectSide(gameData.SideId)
        end

        return tab
    end

    local api = {}

    -- definition: {Id, Name, Build = function(tab) end, Select}
    -- addOptions (used by Universal when it restores games after an update):
    -- {Order, Data, Select}
    function api.Add(definition, addOptions)
        assert(type(definition) == "table", "AddGame expects a table")
        assert(type(definition.Id) == "string" and definition.Id ~= "", "AddGame needs an Id string")
        assert(type(definition.Build) == "function", "AddGame needs a Build function")

        addOptions = addOptions or {}

        local id = definition.Id
        local previous = games[id]

        local order = previous and previous.Order or addOptions.Order or nextOrder
        local data = previous and previous.Data or addOptions.Data or {}

        nextOrder = math.max(nextOrder, order + 1)

        -- The game you're in sits between Universal (0) and Other (50); others start at 100.
        if Options.IsNative and Options.IsNative(id) then
            order = 10
        elseif order < FIRST_GAME_ORDER then
            order = nextOrder
            nextOrder = nextOrder + 1
        end

        -- Replacing a loaded game: its modules that were on come back on.
        local reenable = {}

        if previous and Options.Modules then
            for _, moduleId in ipairs(Options.Modules.GetActiveIds()) do
                if moduleId:sub(1, #id + 1) == id .. "." then
                    table.insert(reenable, moduleId)
                end
            end
        end

        if previous then
            api.Remove(id, true)
        end

        local gameData = {
            Id = id,
            Name = tostring(definition.Name or id),
            SideId = "Game:" .. id,
            Order = order,
            Data = data,
            Definition = definition,
            Cleanup = GUI.CreateCleanup()
        }

        games[id] = gameData

        layout:AddSide(gameData.SideId, gameData.Name, order)

        local tab = NewContext(gameData)

        gameData.Tab = tab

        -- Widgets created during Build are tracked, so they're destroyed with the tab.
        tracker.Begin(gameData.Cleanup)

        local ok, err = pcall(definition.Build, tab)

        tracker.End()

        if not ok then
            warn("[Scriptbase] " .. gameData.Name .. " tab failed to build: " .. tostring(err))
        end

        -- Every side tab needs at least one top tab to show something.
        if not layout:GetSelectedTop(gameData.SideId) then
            local main = layout:AddTop(gameData.SideId, "Main", "Main")

            if ok then
                Message(main, "Nothing here yet.")
            end
        end

        if not ok then
            local page = layout:GetPage(gameData.SideId, layout:GetSelectedTop(gameData.SideId))

            Message(page, "This tab failed to build:\n" .. tostring(err))
        end

        -- Adding a game doesn't switch to it unless the game asks (Select = true).
        for _, moduleId in ipairs(reenable) do
            Options.Modules.SetEnabled(moduleId, true)
        end

        if addOptions.Select ~= false and definition.Select == true then
            layout:SelectSide(gameData.SideId)
        end

        Changed()

        return tab
    end

    function api.Remove(id, silent)
        local gameData = games[id]

        if not gameData then
            return false
        end

        games[id] = nil

        gameData.Cleanup:Destroy()

        layout:RemoveSide(gameData.SideId)

        if not silent then
            Changed()
        end

        return true
    end

    function api.Has(id)
        return games[id] ~= nil
    end

    function api.Get(id)
        local gameData = games[id]

        return gameData and gameData.Tab or nil
    end

    -- Loaded game ids, top to bottom.
    function api.GetIds()
        local ids = {}

        for id in pairs(games) do
            table.insert(ids, id)
        end

        table.sort(ids, function(a, b)
            return games[a].Order < games[b].Order
        end)

        return ids
    end

    -- What an update needs to rebuild every game tab.
    function api.Export()
        local list = {}

        for _, id in ipairs(api.GetIds()) do
            local gameData = games[id]

            table.insert(list, {
                Definition = gameData.Definition,
                Order = gameData.Order,
                Data = gameData.Data
            })
        end

        return list
    end

    function api.Destroy()
        for _, id in ipairs(api.GetIds()) do
            api.Remove(id, true)
        end
    end

    return api
end
