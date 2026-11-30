-- Dawn's Scriptbase
-- Universal/keybinds.lua
-- The keybinds list (Settings > Main): one rebindable row per keybind, backed by
-- the keybind manager. Universal adds the menu toggle; game tabs add their own.

local ROW_HEIGHT = 36
local RIGHT_GAP = 40        -- room for the close button in the panel's top-right corner

return function(GUI, GuiData, page, Options)
    Options = Options or {}

    local manager = Options.Manager
    local style = Options.Style

    -- Values from before an update (name -> binding, or false if it was cleared).
    local saved = Options.Saved or {}

    -- Rows start at this LayoutOrder, so other things can sit above the list.
    local firstOrder = Options.FirstOrder or 0
    local onChanged = Options.OnChanged

    local rows = {}
    local rowOrder = {}
    local nextOrder = firstOrder + 1

    local hint = Instance.new("TextLabel")

    hint.Name = "Hint"
    hint.BackgroundTransparency = 1
    hint.BorderSizePixel = 0
    hint.Size = UDim2.new(1, -RIGHT_GAP, 0, 20)
    hint.LayoutOrder = firstOrder
    hint.Text = "Click a keybind to change it. Backspace clears it, Escape cancels."
    hint.TextSize = 14
    hint.Font = Enum.Font.GothamMedium
    hint.TextColor3 = style.Text
    hint.TextTransparency = 0.35
    hint.TextXAlignment = Enum.TextXAlignment.Left
    hint.TextTruncate = Enum.TextTruncate.AtEnd
    hint.Parent = page.Frame

    -- The selector stores Control; the manager calls it Ctrl.
    local function ToModifiers(binding)
        return {
            Ctrl = binding.Control == true,
            Shift = binding.Shift == true,
            Alt = binding.Alt == true
        }
    end

    -- While a new key is being captured, no keybind fires. The resume is delayed
    -- so the key that finishes the capture can't also trigger something.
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

    -- options: Text, Default (KeyCode or {Key, Control, Shift, Alt}), OnPress,
    -- OnRelease, OnHold, AllowMouse, AllowModifiers, AllowProcessed, AllowWhileTyping
    function api.Add(name, options)
        assert(type(name) == "string" and name ~= "", "Keybind name must be a string")
        assert(not rows[name], "Keybind already exists: " .. name)

        options = options or {}

        local order = options.Order and (firstOrder + options.Order) or nextOrder

        nextOrder = math.max(nextOrder, order) + 1

        local function CreateSelector(value)
            return GUI.CreateWidget("KeybindSelector", page.Frame, {
                Name = "Keybind_" .. name,
                Text = options.Text or name,
                Size = UDim2.new(1, -RIGHT_GAP, 0, ROW_HEIGHT),
                LayoutOrder = order,

                Value = value,

                AllowMouse = options.AllowMouse == true,
                AllowGamepad = false,
                AllowModifiers = options.AllowModifiers ~= false
            })
        end

        local value = options.Default

        if saved[name] ~= nil then
            value = saved[name] or nil
        end

        local ok, selector = pcall(CreateSelector, value)

        if not ok then
            warn("[Scriptbase] Keybind " .. name .. " couldn't use its saved key ("
                .. tostring(selector) .. "), using the default")

            selector = CreateSelector(options.Default)
        end

        local binding = selector:GetBinding()

        manager:Register(name, {
            -- A cleared keybind still needs a key to register; it stays disabled.
            Key = binding and binding.Key or Enum.KeyCode.Unknown,
            Modifiers = binding and ToModifiers(binding) or nil,
            Enabled = binding ~= nil,

            AllowProcessed = options.AllowProcessed,
            AllowWhileTyping = options.AllowWhileTyping,

            OnPress = options.OnPress,
            OnRelease = options.OnRelease,
            OnHold = options.OnHold
        })

        selector.OnChanged:Connect(function(newBinding)
            if newBinding then
                manager:SetKey(name, newBinding.Key, ToModifiers(newBinding))
                manager:SetEnabled(name, true)
            else
                manager:SetEnabled(name, false)
            end

            if onChanged then
                onChanged(name)
            end
        end)

        selector.OnCaptureStarted:Connect(Pause)
        selector.OnCaptureEnded:Connect(Resume)
        selector.OnCaptureCancelled:Connect(Resume)

        rows[name] = {
            Selector = selector
        }

        table.insert(rowOrder, name)

        return selector
    end

    function api.Remove(name)
        local row = rows[name]

        if not row then
            return false
        end

        -- Remember the key so it comes back if this keybind is added again.
        local okValue, current = pcall(function()
            return row.Selector:GetBinding()
        end)

        if okValue then
            saved[name] = current or false
        end

        rows[name] = nil

        local index = table.find(rowOrder, name)

        if index then
            table.remove(rowOrder, index)
        end

        if not manager.Destroyed then
            manager:Unregister(name)
        end

        pcall(function()
            row.Selector:Destroy()
        end)

        -- In case it was removed mid-capture.
        Resume()

        return true
    end

    function api.Has(name)
        return rows[name] ~= nil
    end

    function api.Get(name)
        local row = rows[name]

        return row and row.Selector or nil
    end

    function api.GetNames()
        return table.clone(rowOrder)
    end

    -- Every keybind's current value (false = cleared), including ones that were
    -- removed, so an update can put them all back.
    function api.Export()
        local data = table.clone(saved)

        for name, row in pairs(rows) do
            local ok, binding = pcall(function()
                return row.Selector:GetBinding()
            end)

            if ok then
                data[name] = binding or false
            end
        end

        return data
    end

    function api.Destroy()
        for _, name in ipairs(table.clone(rowOrder)) do
            api.Remove(name)
        end
    end

    return api
end
