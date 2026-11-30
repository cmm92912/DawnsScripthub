-- Dawn's Scriptbase
-- Universal/activemodules.lua
-- Settings > Active Modules: every module that's on right now, with a search
-- box and a filter (All / Universal / a specific game).

local RIGHT_GAP = 40
local ROW_HEIGHT = 34
local FILTER_WIDTH = 170
local OFF_WIDTH = 80

return function(GUI, page, Options)
    local modules = Options.Modules
    local style = Options.Style

    local root = page.Root

    -- Search + filter

    local search = GUI.CreateWidget("TextField", root, {
        Name = "Search",
        Placeholder = "Search modules",
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.new(1, -(RIGHT_GAP + FILTER_WIDTH + 8), 0, 34)
    })

    local filter = GUI.CreateWidget("Dropdown", root, {
        Name = "Filter",
        Options = {{Text = "All", Value = "All"}},
        Value = "All",
        Position = UDim2.new(1, -(RIGHT_GAP + FILTER_WIDTH), 0, 0),
        Size = UDim2.fromOffset(FILTER_WIDTH, 34)
    })

    -- List

    local list = Instance.new("ScrollingFrame")

    list.Name = "List"
    list.BackgroundTransparency = 1
    list.BorderSizePixel = 0
    list.Position = UDim2.fromOffset(0, 46)
    list.Size = UDim2.new(1, -RIGHT_GAP, 1, -46)
    list.CanvasSize = UDim2.new()
    list.AutomaticCanvasSize = Enum.AutomaticSize.Y
    list.ScrollBarThickness = 4
    list.ScrollBarImageColor3 = style.Outline
    list.Parent = root

    local listLayout = Instance.new("UIListLayout")

    listLayout.Padding = UDim.new(0, 6)
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Parent = list

    local empty = Instance.new("TextLabel")

    empty.Name = "Empty"
    empty.BackgroundTransparency = 1
    empty.Size = UDim2.new(1, 0, 0, 24)
    empty.Text = "No modules are on."
    empty.TextSize = 15
    empty.Font = Enum.Font.GothamMedium
    empty.TextColor3 = style.Text
    empty.TextTransparency = 0.35
    empty.TextXAlignment = Enum.TextXAlignment.Left
    empty.Parent = list

    local rows = {}

    local function ClearRows()
        for _, row in ipairs(rows) do
            pcall(function() row.Button:Destroy() end)
            row.Frame:Destroy()
        end

        table.clear(rows)
    end

    local function UpdateFilterOptions()
        local groups = {}
        local seen = {}

        for _, info in ipairs(modules.GetAll()) do
            if info.Group ~= "Universal" and not seen[info.Group] then
                seen[info.Group] = true
                table.insert(groups, info.Group)
            end
        end

        table.sort(groups)

        local options = {
            {Text = "All", Value = "All"},
            {Text = "Universal", Value = "Universal"}
        }

        for _, group in ipairs(groups) do
            table.insert(options, {Text = group, Value = group})
        end

        local current = filter:GetValue() or "All"

        filter:SetOptions(options, true)

        if current == "All" or current == "Universal" or seen[current] then
            filter:SetValue(current, true)
        else
            filter:SetValue("All", true)
        end
    end

    local function Refresh()
        if filter:IsDestroyed() then
            return
        end

        UpdateFilterOptions()
        ClearRows()

        local query = string.lower(search:GetText() or "")
        local group = filter:GetValue() or "All"
        local anyOn = false
        local order = 0

        for _, info in ipairs(modules.GetAll()) do
            if info.Enabled then
                anyOn = true

                local matchesGroup = group == "All" or info.Group == group
                local matchesSearch = query == ""
                    or string.find(string.lower(info.Name), query, 1, true) ~= nil
                    or string.find(string.lower(info.Group), query, 1, true) ~= nil

                if matchesGroup and matchesSearch then
                    order = order + 1

                    local frame = Instance.new("Frame")

                    frame.Name = "Active_" .. info.Id
                    frame.BackgroundTransparency = 1
                    frame.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
                    frame.LayoutOrder = order
                    frame.Parent = list

                    local label = Instance.new("TextLabel")

                    label.BackgroundTransparency = 1
                    label.Size = UDim2.new(1, -(OFF_WIDTH + 8), 1, 0)
                    label.Text = info.Name .. "   ·   " .. info.Group .. "   ·   " .. info.Mode
                    label.TextSize = 15
                    label.Font = Enum.Font.GothamMedium
                    label.TextColor3 = style.Text
                    label.TextXAlignment = Enum.TextXAlignment.Left
                    label.TextTruncate = Enum.TextTruncate.AtEnd
                    label.Parent = frame

                    local button = GUI.CreateWidget("Button", frame, {
                        Name = "TurnOff",
                        Text = "Turn off",
                        TextSize = 13,
                        Position = UDim2.new(1, -OFF_WIDTH, 0, 2),
                        Size = UDim2.fromOffset(OFF_WIDTH, ROW_HEIGHT - 4)
                    })

                    local id = info.Id

                    button.OnClick:Connect(function()
                        modules.SetEnabled(id, false)
                    end)

                    table.insert(rows, {Frame = frame, Button = button})
                end
            end
        end

        empty.Visible = order == 0
        empty.Text = anyOn and "No matches." or "No modules are on."
    end

    -- Several modules can change in one frame; refresh once.
    local pending = false

    local function QueueRefresh()
        if pending then
            return
        end

        pending = true

        task.defer(function()
            pending = false
            Refresh()
        end)
    end

    search.OnChanged:Connect(QueueRefresh)
    filter.OnChanged:Connect(QueueRefresh)
    modules.OnChanged(QueueRefresh)

    Refresh()

    return {
        Refresh = Refresh
    }
end
