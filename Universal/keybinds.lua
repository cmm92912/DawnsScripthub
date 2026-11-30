-- Dawn's Scriptbase
-- Universal/keybinds.lua
-- Every keybind in the menu. A keybind has one value, and any number of buttons
-- can show it (the one next to a module, the row in Settings > Main); changing
-- any of them changes all of them.
--
-- The list in Settings > Main shows only keybinds that are set (plus ones marked
-- AlwaysShow, like the menu toggle). Click a button and press a key to set it;
-- Backspace removes it. While it waits for a key it shows the current one.

local ROW_HEIGHT = 36
local RIGHT_GAP = 40

return function(GUI, GuiData, page, Options)
    Options = Options or {}

    local manager = Options.Manager
    local style = Options.Style
    local onChanged = Options.OnChanged

    -- Values from before an update / from the settings file (false = removed).
    local saved = Options.Saved or {}

    local firstOrder = Options.FirstOrder or 0

    local entries = {}
    local entryOrder = {}
    local nextOrder = firstOrder + 1

    local hint = Instance.new("TextLabel")

    hint.Name = "Hint"
    hint.BackgroundTransparency = 1
    hint.BorderSizePixel = 0
    hint.Size = UDim2.new(1, -RIGHT_GAP, 0, 20)
    hint.LayoutOrder = firstOrder
    hint.Text = "Click a keybind and press a key to change it. Backspace removes it."
    hint.TextSize = 14
    hint.Font = Enum.Font.GothamMedium
    hint.TextColor3 = style.Text
    hint.TextTransparency = 0.35
    hint.TextXAlignment = Enum.TextXAlignment.Left
    hint.TextTruncate = Enum.TextTruncate.AtEnd
    hint.Parent = page.Frame

    local function ToModifiers(binding)
        return {
            Ctrl = binding.Control == true,
            Shift = binding.Shift == true,
            Alt = binding.Alt == true
        }
    end

    local function Describe(binding)
        if not binding then
            return "None"
        end

        local parts = {}

        if binding.Control then table.insert(parts, "Ctrl") end
        if binding.Shift then table.insert(parts, "Shift") end
        if binding.Alt then table.insert(parts, "Alt") end

        table.insert(parts, binding.Key.Name)

        return table.concat(parts, "+")
    end

    local function Copy(binding)
        if not binding then
            return nil
        end

        return {
            Key = binding.Key,
            Control = binding.Control == true,
            Shift = binding.Shift == true,
            Alt = binding.Alt == true
        }
    end

    -- While a key is being captured, no keybind fires. The resume is delayed so
    -- the key that finishes the capture can't also trigger something.
    local pauseToken = 0

    local function Pause()
        pauseToken = pauseToken + 1
        manager:SetManagerEnabled(false)
    end

    local function Resume()
        local token = pauseToken

        task.delay(0.2, function()
            if token == pauseToken and not manager.Destroyed then
                manager:SetManagerEnabled(true)
            end
        end)
    end

    local api = {}
    local SetValue

    local function UpdateCaptureText(entry)
        local text = "Press a key (" .. Describe(entry.Value) .. ")"

        for selector, widgetOptions in pairs(entry.Selectors) do
            widgetOptions.CaptureText = text
        end
    end

    -- Makes a button for a keybind and keeps it in sync with the others.
    local function CreateSelector(entry, parent, extra)
        local widgetOptions = {
            Name = "Keybind_" .. entry.Name,
            Text = entry.Options.Text or entry.Name,
            Value = entry.Value,
            EmptyText = "None",

            AllowMouse = entry.Options.AllowMouse == true,
            AllowGamepad = false,
            AllowModifiers = entry.Options.AllowModifiers ~= false,
            AllowModifierOnly = entry.Options.AllowModifierOnly == true
        }

        for key, value in pairs(extra or {}) do
            widgetOptions[key] = value
        end

        local selector = GUI.CreateWidget("KeybindSelector", parent, widgetOptions)

        entry.Selectors[selector] = widgetOptions

        selector.OnChanged:Connect(function(binding)
            SetValue(entry.Name, binding, selector)
        end)

        selector.OnCaptureStarted:Connect(Pause)
        selector.OnCaptureEnded:Connect(Resume)
        selector.OnCaptureCancelled:Connect(Resume)

        selector.OnDestroy:Connect(function()
            entry.Selectors[selector] = nil
        end)

        UpdateCaptureText(entry)

        return selector
    end

    -- Shows or hides this keybind's row in the Settings list.
    local function RefreshRow(entry)
        local show = entry.Value ~= nil or entry.Options.AlwaysShow == true

        if show and not entry.Row then
            entry.Row = CreateSelector(entry, page.Frame, {
                Size = UDim2.new(1, -RIGHT_GAP, 0, ROW_HEIGHT),
                LayoutOrder = entry.Order
            })

        elseif not show and entry.Row then
            local row = entry.Row

            entry.Row = nil
            entry.Selectors[row] = nil

            -- Deferred: this can run from inside the row's own change event.
            task.defer(function()
                pcall(function()
                    row:Destroy()
                end)
            end)
        end
    end

    SetValue = function(name, binding, source)
        local entry = entries[name]

        if not entry then
            return false
        end

        entry.Value = Copy(binding)

        if entry.Value then
            manager:SetKey(name, entry.Value.Key, ToModifiers(entry.Value))
            manager:SetEnabled(name, true)
        else
            manager:SetEnabled(name, false)
        end

        for selector in pairs(entry.Selectors) do
            if selector ~= source and not selector:IsDestroyed() then
                selector:SetValue(entry.Value, true)
            end
        end

        UpdateCaptureText(entry)
        RefreshRow(entry)

        if onChanged then
            onChanged(name, entry.Value)
        end

        return true
    end

    -- options: Text, Default (KeyCode or {Key, Control, Shift, Alt}), OnPress,
    -- OnRelease, OnHold, AlwaysShow, AllowMouse, AllowModifiers, AllowModifierOnly
    -- (a lone Shift/Ctrl/Alt key), AllowProcessed, AllowWhileTyping, Order
    function api.Add(name, options)
        assert(type(name) == "string" and name ~= "", "Keybind name must be a string")
        assert(not entries[name], "Keybind already exists: " .. name)

        options = options or {}

        local value = options.Default

        if typeof(value) == "EnumItem" then
            value = {Key = value}
        end

        if saved[name] ~= nil then
            value = saved[name] or nil
        end

        local order = options.Order and (firstOrder + options.Order) or nextOrder

        nextOrder = math.max(nextOrder, order) + 1

        local entry = {
            Name = name,
            Options = options,
            Value = Copy(value),
            Order = order,
            Selectors = {}
        }

        entries[name] = entry
        table.insert(entryOrder, name)

        manager:Register(name, {
            -- A removed keybind still needs a key to register; it stays disabled.
            Key = entry.Value and entry.Value.Key or Enum.KeyCode.Unknown,
            Modifiers = entry.Value and ToModifiers(entry.Value) or nil,
            Enabled = entry.Value ~= nil,

            AllowProcessed = options.AllowProcessed,
            AllowWhileTyping = options.AllowWhileTyping,

            OnPress = options.OnPress,
            OnRelease = options.OnRelease,
            OnHold = options.OnHold
        })

        -- A saved key the selector rejects falls back to no key.
        local ok, err = pcall(RefreshRow, entry)

        if not ok then
            warn("[Scriptbase] Keybind " .. name .. " couldn't use its saved key (" .. tostring(err) .. ")")

            entry.Value = nil
            manager:SetEnabled(name, false)
            RefreshRow(entry)
        end

        return entry.Row
    end

    -- A keybind button for somewhere else (e.g. next to a module).
    function api.CreateSelector(name, parent, extra)
        local entry = entries[name]

        assert(entry, "Unknown keybind: " .. tostring(name))

        return CreateSelector(entry, parent, extra)
    end

    function api.Set(name, binding)
        return SetValue(name, binding)
    end

    function api.GetValue(name)
        local entry = entries[name]

        return entry and Copy(entry.Value) or nil
    end

    function api.Remove(name)
        local entry = entries[name]

        if not entry then
            return false
        end

        -- Remember the key so it comes back if this keybind is added again.
        saved[name] = entry.Value and Copy(entry.Value) or false

        entries[name] = nil

        local index = table.find(entryOrder, name)

        if index then
            table.remove(entryOrder, index)
        end

        if not manager.Destroyed then
            manager:Unregister(name)
        end

        local selectors = {}

        for selector in pairs(entry.Selectors) do
            table.insert(selectors, selector)
        end

        for _, selector in ipairs(selectors) do
            pcall(function()
                selector:Destroy()
            end)
        end

        Resume()

        return true
    end

    function api.Has(name)
        return entries[name] ~= nil
    end

    -- The row in Settings (nil if the keybind isn't set).
    function api.Get(name)
        local entry = entries[name]

        return entry and entry.Row or nil
    end

    function api.GetNames()
        return table.clone(entryOrder)
    end

    -- Every keybind's value (false = removed), including removed keybinds,
    -- so an update or the settings file can put them all back.
    function api.Export()
        local data = {}

        for name, value in pairs(saved) do
            data[name] = value
        end

        for name, entry in pairs(entries) do
            data[name] = entry.Value and Copy(entry.Value) or false
        end

        return data
    end

    function api.Destroy()
        for _, name in ipairs(table.clone(entryOrder)) do
            api.Remove(name)
        end
    end

    api.Describe = Describe

    return api
end
