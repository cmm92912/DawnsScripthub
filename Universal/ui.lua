-- Dawn's Scriptbase
-- Universal/ui.lua
-- Small building blocks for feature tabs (Movement, Teleport, ...):
-- a scrolling page, collapsible sections, and settings controls that save
-- themselves into a config section.

local RIGHT_GAP = 36
local POPUP_ROOM = 220

return function(GUI, style, config)
    local ui = {}

    local sectionStates = config.Section("Sections")

    local function Layout(parent, padding)
        local layout = Instance.new("UIListLayout")

        layout.Padding = UDim.new(0, padding or 6)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = parent

        return layout
    end

    -- A scrolling list that fills a page. Returns the frame to put things in.
    function ui.ScrollPage(page, name)
        local scroll = Instance.new("ScrollingFrame")

        scroll.Name = name or "List"
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.Size = UDim2.fromScale(1, 1)
        scroll.CanvasSize = UDim2.new()
        scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        scroll.ScrollBarThickness = 4
        scroll.ScrollBarImageColor3 = style.Outline
        scroll.Parent = page.Root

        local padding = Instance.new("UIPadding")

        padding.PaddingRight = UDim.new(0, RIGHT_GAP)
        padding.PaddingBottom = UDim.new(0, POPUP_ROOM)
        padding.Parent = scroll

        Layout(scroll)

        return scroll
    end

    -- A collapsible section: a header button and a content frame. The open/closed
    -- state is saved under `key`.
    function ui.Section(parent, title, order, key, expandedByDefault)
        if sectionStates[key] == nil then
            sectionStates[key] = expandedByDefault ~= false
        end

        local holder = Instance.new("Frame")

        holder.Name = "Section_" .. key
        holder.BackgroundTransparency = 1
        holder.BorderSizePixel = 0
        holder.Size = UDim2.new(1, 0, 0, 0)
        holder.AutomaticSize = Enum.AutomaticSize.Y
        holder.LayoutOrder = order
        holder.Parent = parent

        Layout(holder)

        local header = GUI.CreateWidget("Button", holder, {
            Name = "Header",
            Text = "",
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = 0
        })

        local content = Instance.new("Frame")

        content.Name = "Content"
        content.BackgroundTransparency = 1
        content.BorderSizePixel = 0
        content.Size = UDim2.new(1, 0, 0, 0)
        content.AutomaticSize = Enum.AutomaticSize.Y
        content.LayoutOrder = 1
        content.Parent = holder

        Layout(content)

        local function Update()
            header:SetText((sectionStates[key] and "▾  " or "▸  ") .. title)
            content.Visible = sectionStates[key] == true
        end

        header.OnClick:Connect(function()
            sectionStates[key] = not sectionStates[key]
            Update()
            config.Save()
        end)

        Update()

        return content
    end

    function ui.Label(parent, text, order, options)
        options = options or {}

        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.Size = UDim2.new(1, 0, 0, options.Height or 22)
        label.LayoutOrder = order
        label.Text = text
        label.TextSize = options.TextSize or 14
        label.Font = options.Bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
        label.TextColor3 = style.Text
        label.TextTransparency = options.Faded and 0.35 or 0
        label.TextWrapped = true
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.Parent = parent

        return label
    end

    -- A switch that stores true/false in settings[key].
    function ui.Toggle(parent, text, settings, key, order, onChanged)
        local switch = GUI.CreateWidget("Switch", parent, {
            Name = key,
            Text = text,
            Value = settings[key] == true,
            Size = UDim2.new(1, 0, 0, 32),
            LayoutOrder = order
        })

        switch.OnChanged:Connect(function(value)
            settings[key] = value == true
            config.Save()

            if onChanged then
                onChanged(settings[key])
            end
        end)

        return switch
    end

    -- A slider that stores its number in settings[key]. range: {Min, Max, Step,
    -- TypeMin, TypeMax, Suffix}; typing can go past the slider up to TypeMin/TypeMax.
    function ui.Slider(parent, text, settings, key, order, range, onChanged)
        local slider = GUI.CreateWidget("Slider", parent, {
            Name = key,
            Text = text,
            Min = range.Min,
            Max = range.Max,
            Step = range.Step or 1,
            TypeMin = range.TypeMin,
            TypeMax = range.TypeMax,
            Suffix = range.Suffix,
            Value = settings[key],
            Size = UDim2.new(1, 0, 0, 48),
            LayoutOrder = order
        })

        slider.OnChanged:Connect(function(value)
            settings[key] = value
            config.Save()

            if onChanged then
                onChanged(value)
            end
        end)

        return slider
    end

    -- A dropdown with a label to its left. choices: {{Text, Value}, ...}
    function ui.Choice(parent, text, settings, key, order, choices, onChanged)
        local row = Instance.new("Frame")

        row.Name = key
        row.BackgroundTransparency = 1
        row.BorderSizePixel = 0
        row.Size = UDim2.new(1, 0, 0, 34)
        row.LayoutOrder = order
        row.Parent = parent

        local label = ui.Label(row, text, 0)

        label.Size = UDim2.new(0.45, 0, 1, 0)

        local dropdown = GUI.CreateWidget("Dropdown", row, {
            Name = "Dropdown",
            Options = choices,
            Value = settings[key],
            Position = UDim2.fromScale(0.45, 0),
            Size = UDim2.new(0.55, 0, 1, 0)
        })

        dropdown.OnChanged:Connect(function(value)
            settings[key] = value
            config.Save()

            if onChanged then
                onChanged(value)
            end
        end)

        return dropdown
    end

    function ui.Button(parent, text, order, onClick, width)
        local button = GUI.CreateWidget("Button", parent, {
            Name = text,
            Text = text,
            Size = width and UDim2.fromOffset(width, 32) or UDim2.new(1, 0, 0, 32),
            LayoutOrder = order
        })

        if onClick then
            button.OnClick:Connect(onClick)
        end

        return button
    end

    -- Fills in settings[key] = value only where it's missing.
    function ui.Defaults(settings, defaults)
        for key, value in pairs(defaults) do
            if settings[key] == nil then
                settings[key] = value
            end
        end

        return settings
    end

    return ui
end
