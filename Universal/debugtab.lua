-- Dawn's Scriptbase
-- Universal/debugtab.lua
-- Settings > Console: everything the logger recorded. The checkboxes choose what's
-- shown AND what gets saved. The logger keeps every line; the list only draws
-- the newest MAX_SHOWN matching lines so it doesn't lag.

local RIGHT_GAP = 40
local MAX_SHOWN = 300
local CHECK_WIDTH = 100

local LEVEL_COLORS = {
    Warning = Color3.fromRGB(240, 200, 90),
    Error = Color3.fromRGB(245, 105, 105)
}

return function(GUI, page, Options)
    local logger = Options.Logger
    local storage = Options.Storage
    local style = Options.Style
    local config = Options.Config

    -- Which categories are on (saved, so your choice sticks).
    local filters = config.Section("DebugFilters")

    local CATEGORIES = {
        {Source = "Menu", Levels = {"Event", "Warning", "Error"}, Labels = {"Events", "Warnings", "Errors"}},
        {Source = "Roblox", Levels = {"Output", "Warning", "Error"}, Labels = {"Output", "Warnings", "Errors"}}
    }

    local function Key(source, level)
        return source .. "." .. level
    end

    local function IsShown(entry)
        return filters[Key(entry.Source, entry.Level)] ~= false
    end

    local frame = page.Frame

    -- Checkbox rows

    local function NewText(parent, text, width)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.Size = UDim2.fromOffset(width, 28)
        label.Text = text
        label.TextSize = 15
        label.Font = Enum.Font.GothamBold
        label.TextColor3 = style.Text
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Parent = parent

        return label
    end

    local function NewRow(order, height)
        local row = Instance.new("Frame")

        row.BackgroundTransparency = 1
        row.Size = UDim2.new(1, -RIGHT_GAP, 0, height or 28)
        row.LayoutOrder = order
        row.Parent = frame

        local rowLayout = Instance.new("UIListLayout")

        rowLayout.FillDirection = Enum.FillDirection.Horizontal
        rowLayout.Padding = UDim.new(0, 8)
        rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
        rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        rowLayout.Parent = row

        return row
    end

    local Rebuild

    for index, category in ipairs(CATEGORIES) do
        local row = NewRow(index)

        NewText(row, category.Source .. ":", 70).LayoutOrder = 0

        for i, level in ipairs(category.Levels) do
            local key = Key(category.Source, level)

            local checkbox = GUI.CreateWidget("Checkbox", row, {
                Name = key,
                Text = category.Labels[i],
                Checked = filters[key] ~= false,
                Size = UDim2.fromOffset(CHECK_WIDTH, 28),
                LayoutOrder = i
            })

            checkbox.OnChanged:Connect(function(checked)
                filters[key] = checked == true
                config.Save()
                Rebuild()
            end)
        end
    end

    -- Buttons

    local buttons = NewRow(3, 34)

    local clearButton = GUI.CreateWidget("Button", buttons, {
        Name = "Clear",
        Text = "Clear",
        Size = UDim2.fromOffset(90, 32),
        LayoutOrder = 1
    })

    local saveButton = GUI.CreateWidget("Button", buttons, {
        Name = "Save",
        Text = "Save log",
        Size = UDim2.fromOffset(100, 32),
        LayoutOrder = 2
    })

    local status = Instance.new("TextLabel")

    status.Name = "Status"
    status.BackgroundTransparency = 1
    status.Size = UDim2.new(1, -210, 0, 32)
    status.LayoutOrder = 3
    status.Text = ""
    status.TextSize = 13
    status.Font = Enum.Font.GothamMedium
    status.TextColor3 = style.Text
    status.TextTransparency = 0.25
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.TextTruncate = Enum.TextTruncate.AtEnd
    status.Parent = buttons

    -- Log list

    local list = Instance.new("ScrollingFrame")

    list.Name = "Log"
    list.BackgroundColor3 = Color3.new(0, 0, 0)
    list.BackgroundTransparency = 0.75
    list.BorderSizePixel = 0
    list.Size = UDim2.new(1, -RIGHT_GAP, 1, -120)
    list.LayoutOrder = 4
    list.CanvasSize = UDim2.new()
    list.AutomaticCanvasSize = Enum.AutomaticSize.Y
    list.ScrollBarThickness = 4
    list.ScrollBarImageColor3 = style.Outline
    list.Parent = frame

    local corner = Instance.new("UICorner")

    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = list

    local padding = Instance.new("UIPadding")

    padding.PaddingLeft = UDim.new(0, 8)
    padding.PaddingRight = UDim.new(0, 8)
    padding.PaddingTop = UDim.new(0, 6)
    padding.PaddingBottom = UDim.new(0, 6)
    padding.Parent = list

    local listLayout = Instance.new("UIListLayout")

    listLayout.Padding = UDim.new(0, 2)
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Parent = list

    local function Format(entry)
        return ("[%s] %s %s: %s"):format(
            os.date("%H:%M:%S", entry.Time),
            entry.Source,
            entry.Level,
            entry.Text
        )
    end

    local shown = {}
    local lineOrder = 0

    local function AtBottom()
        local maxScroll = list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y

        return list.CanvasPosition.Y >= maxScroll - 20
    end

    local function AddLine(entry)
        lineOrder = lineOrder + 1

        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.Size = UDim2.new(1, 0, 0, 0)
        label.AutomaticSize = Enum.AutomaticSize.Y
        label.LayoutOrder = lineOrder
        label.Text = Format(entry)
        label.TextSize = 13
        label.Font = Enum.Font.Code
        label.TextColor3 = LEVEL_COLORS[entry.Level] or style.Text
        label.TextWrapped = true
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Top
        label.Parent = list

        table.insert(shown, label)

        if #shown > MAX_SHOWN then
            table.remove(shown, 1):Destroy()
        end
    end

    local function ScrollToBottom()
        list.CanvasPosition = Vector2.new(0, math.max(0, list.AbsoluteCanvasSize.Y))
    end

    Rebuild = function()
        for _, label in ipairs(shown) do
            label:Destroy()
        end

        table.clear(shown)

        -- Newest MAX_SHOWN matching lines.
        local matching = {}

        for index = #logger.Entries, 1, -1 do
            local entry = logger.Entries[index]

            if IsShown(entry) then
                table.insert(matching, 1, entry)

                if #matching >= MAX_SHOWN then
                    break
                end
            end
        end

        for _, entry in ipairs(matching) do
            AddLine(entry)
        end

        task.defer(ScrollToBottom)
    end

    logger.OnEntry(function(entry)
        if list.Parent == nil then
            return
        end

        if entry == nil then
            Rebuild()
            return
        end

        if IsShown(entry) then
            local follow = AtBottom()

            AddLine(entry)

            if follow then
                task.defer(ScrollToBottom)
            end
        end
    end)

    clearButton.OnClick:Connect(function()
        logger.Clear()
        status.Text = "Cleared."
    end)

    saveButton.OnClick:Connect(function()
        local lines = {}

        for _, entry in ipairs(logger.Entries) do
            if IsShown(entry) then
                table.insert(lines, Format(entry))
            end
        end

        if not storage.Supported then
            status.Text = "Your executor can't save files."
            return
        end

        local name = "Logs/Log " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt"
        local path = storage.WriteText(name, table.concat(lines, "\n"))

        status.Text = path and ("Saved " .. #lines .. " lines to " .. path) or "Couldn't save the log."
    end)

    Rebuild()

    return {
        Rebuild = Rebuild
    }
end
