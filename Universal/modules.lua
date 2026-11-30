-- Dawn's Scriptbase
-- Universal/modules.lua
-- Modules: anything that can be switched on and off (each ESP type, and later
-- movement features, game features...). Each module has:
--   an on/off state, a keybind (optional), a mode (Toggle or Hold), and a group
--   ("Universal" or the game it belongs to).
-- Destroying the menu switches every module off. Settings > Active Modules lists
-- the ones that are on.

local ROW_HEIGHT = 36
local KEY_WIDTH = 100
local MODE_WIDTH = 64
local GAP = 8

return function(GUI, Options)
    local keybinds = Options.Keybinds
    local config = Options.Config
    local log = Options.Log or function() end

    local modes = config.Section("ModuleModes")

    local modules = {}
    local moduleOrder = {}
    local listeners = {}

    local api = {}

    local function Notify()
        for _, listener in ipairs(listeners) do
            pcall(listener)
        end
    end

    local function KeybindName(id)
        return "Module." .. id
    end

    function api.SetEnabled(id, enabled)
        local module = modules[id]

        if not module then
            return false
        end

        enabled = enabled == true

        if module.Enabled == enabled then
            return true
        end

        local callback = enabled and module.Definition.OnEnable or module.Definition.OnDisable

        module.Enabled = enabled

        if callback then
            local ok, err = pcall(callback)

            if not ok then
                log("Error", module.Name .. " failed to turn " .. (enabled and "on" or "off") .. ": " .. tostring(err))

                if enabled then
                    module.Enabled = false
                    pcall(module.Definition.OnDisable or function() end)
                end
            end
        end

        if module.Enabled == enabled then
            log("Event", module.Name .. (enabled and " on" or " off"))
        end

        module.Changed:Fire(module.Enabled)
        Notify()

        return module.Enabled == enabled
    end

    function api.Toggle(id)
        local module = modules[id]

        return module and api.SetEnabled(id, not module.Enabled)
    end

    function api.IsEnabled(id)
        local module = modules[id]

        return module ~= nil and module.Enabled
    end

    function api.SetMode(id, mode)
        local module = modules[id]

        if not module then
            return false
        end

        module.Mode = mode == "Hold" and "Hold" or "Toggle"
        modes[id] = module.Mode
        config.Save()

        module.ModeChanged:Fire(module.Mode)

        return true
    end

    -- definition: {
    --     Id, Name,
    --     Group = "Universal" or a game's name, GameId (for game modules),
    --     OnEnable = function() end, OnDisable = function() end,
    --     DefaultKey (optional), Mode = "Toggle" | "Hold" (default Toggle)
    -- }
    function api.Add(definition)
        assert(type(definition) == "table", "AddModule expects a table")
        assert(type(definition.Id) == "string" and definition.Id ~= "", "AddModule needs an Id")

        local id = definition.Id

        if modules[id] then
            api.Remove(id)
        end

        local module = {
            Id = id,
            Name = tostring(definition.Name or id),
            Group = tostring(definition.Group or "Universal"),
            GameId = definition.GameId,
            Definition = definition,
            Enabled = false,
            Mode = modes[id] or definition.Mode or "Toggle",
            Changed = GUI.CreateEvent(),
            ModeChanged = GUI.CreateEvent()
        }

        modules[id] = module
        table.insert(moduleOrder, id)

        keybinds.Add(KeybindName(id), {
            Text = module.Group == "Universal" and module.Name or (module.Group .. ": " .. module.Name),
            Default = definition.DefaultKey,
            AllowModifierOnly = true,

            OnPress = function()
                if module.Mode == "Hold" then
                    api.SetEnabled(id, true)
                else
                    api.Toggle(id)
                end
            end,

            OnRelease = function()
                if module.Mode == "Hold" then
                    api.SetEnabled(id, false)
                end
            end
        })

        Notify()

        return api.Get(id)
    end

    function api.Remove(id)
        local module = modules[id]

        if not module then
            return false
        end

        api.SetEnabled(id, false)

        modules[id] = nil

        local index = table.find(moduleOrder, id)

        if index then
            table.remove(moduleOrder, index)
        end

        keybinds.Remove(KeybindName(id))

        module.Changed:Destroy()
        module.ModeChanged:Destroy()

        Notify()

        return true
    end

    -- A handle with the module's info and methods.
    function api.Get(id)
        local module = modules[id]

        if not module then
            return nil
        end

        return {
            Id = id,
            Name = module.Name,
            Group = module.Group,
            GameId = module.GameId,
            Changed = module.Changed,
            ModeChanged = module.ModeChanged,

            Enable = function() return api.SetEnabled(id, true) end,
            Disable = function() return api.SetEnabled(id, false) end,
            Toggle = function() return api.Toggle(id) end,
            SetEnabled = function(_, enabled) return api.SetEnabled(id, enabled) end,
            IsEnabled = function() return api.IsEnabled(id) end,
            GetMode = function() return module.Mode end,
            SetMode = function(_, mode) return api.SetMode(id, mode) end
        }
    end

    -- Info about every module, in the order they were added.
    function api.GetAll()
        local list = {}

        for _, id in ipairs(moduleOrder) do
            local module = modules[id]

            table.insert(list, {
                Id = id,
                Name = module.Name,
                Group = module.Group,
                Enabled = module.Enabled,
                Mode = module.Mode
            })
        end

        return list
    end

    function api.GetActiveIds()
        local list = {}

        for _, id in ipairs(moduleOrder) do
            if modules[id].Enabled then
                table.insert(list, id)
            end
        end

        return list
    end

    function api.DisableAll()
        for _, id in ipairs(table.clone(moduleOrder)) do
            api.SetEnabled(id, false)
        end
    end

    -- Called whenever a module is added, removed, or switched on/off.
    function api.OnChanged(callback)
        table.insert(listeners, callback)
    end

    -- A row with the module's switch, keybind button and Toggle/Hold button.
    function api.CreateRow(id, parent, rowOptions)
        local module = modules[id]

        assert(module, "Unknown module: " .. tostring(id))

        rowOptions = rowOptions or {}

        local row = Instance.new("Frame")

        row.Name = "Module_" .. id
        row.BackgroundTransparency = 1
        row.BorderSizePixel = 0
        row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
        row.LayoutOrder = rowOptions.LayoutOrder or 0
        row.Parent = parent

        local switch = GUI.CreateWidget("Switch", row, {
            Name = "Switch",
            Text = rowOptions.Text or module.Name,
            Value = module.Enabled,
            Size = UDim2.new(1, -(KEY_WIDTH + MODE_WIDTH + GAP * 2), 1, 0)
        })

        local selector = keybinds.CreateSelector(KeybindName(id), row, {
            Name = "Keybind",
            Text = "",
            BindingWidth = KEY_WIDTH,
            Position = UDim2.new(1, -(KEY_WIDTH + MODE_WIDTH + GAP), 0, 0),
            Size = UDim2.fromOffset(KEY_WIDTH, ROW_HEIGHT)
        })

        local modeButton = GUI.CreateWidget("Button", row, {
            Name = "Mode",
            Text = module.Mode,
            Position = UDim2.new(1, -MODE_WIDTH, 0, 3),
            Size = UDim2.fromOffset(MODE_WIDTH, ROW_HEIGHT - 6),
            TextSize = 13
        })

        switch.OnChanged:Connect(function(value)
            if modules[id] then
                api.SetEnabled(id, value)

                -- If it couldn't switch, put the switch back.
                if modules[id] and modules[id].Enabled ~= value then
                    switch:SetValue(modules[id].Enabled, true)
                end
            end
        end)

        module.Changed:Connect(function(enabled)
            if not switch:IsDestroyed() then
                switch:SetValue(enabled, true)
            end
        end)

        modeButton.OnClick:Connect(function()
            local current = modules[id]

            if current then
                api.SetMode(id, current.Mode == "Toggle" and "Hold" or "Toggle")
            end
        end)

        module.ModeChanged:Connect(function(mode)
            if not modeButton:IsDestroyed() then
                modeButton:SetText(mode)
            end
        end)

        return {
            Frame = row,
            Switch = switch,
            Keybind = selector,
            ModeButton = modeButton
        }
    end

    function api.Destroy()
        for _, id in ipairs(table.clone(moduleOrder)) do
            api.Remove(id)
        end
    end

    return api
end
