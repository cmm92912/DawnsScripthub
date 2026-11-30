-- Dawn's Scriptbase
-- Universal/nativetab.lua
-- Other > Dawn native: every game script in Universal/gamelist.lua, each with a
-- Load button. Loading one adds its tab; loading it again reloads it.

local ROW_HEIGHT = 40
local BUTTON_WIDTH = 110
local RIGHT_GAP = 40

return function(GUI, GuiData, page, Options)
    Options = Options or {}

    local style = Options.Style
    local games = Options.Games or {}
    local frame = page.Frame

    local rows = {}

    local function NewLabel(parent, text, size)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.Text = text
        label.TextSize = size or 15
        label.Font = Enum.Font.GothamMedium
        label.TextColor3 = style.Text
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.Parent = parent

        return label
    end

    local intro = NewLabel(frame, "Load one of Dawn's game scripts. Its tab shows up on the right.", 14)

    intro.Size = UDim2.new(1, -RIGHT_GAP, 0, 20)
    intro.LayoutOrder = 0
    intro.TextTransparency = 0.35

    local status = NewLabel(frame, "", 14)

    status.Size = UDim2.new(1, -RIGHT_GAP, 0, 40)
    status.LayoutOrder = 100000
    status.TextTransparency = 0.25
    status.TextWrapped = true
    status.TextTruncate = Enum.TextTruncate.None
    status.TextYAlignment = Enum.TextYAlignment.Top

    if #games == 0 then
        local empty = NewLabel(frame, "No game scripts yet. Add them to Universal/gamelist.lua.", 15)

        empty.Size = UDim2.new(1, -RIGHT_GAP, 0, ROW_HEIGHT)
        empty.LayoutOrder = 1
    end

    local Refresh

    local function DisplayName(entry)
        local name = tostring(entry.Name or entry.Id)

        if Options.IsCurrentGame and Options.IsCurrentGame(entry) then
            name = name .. "  (this game)"
        end

        return name
    end

    for index, entry in ipairs(games) do
        local row = Instance.new("Frame")

        row.Name = "Game_" .. tostring(entry.Id)
        row.BackgroundTransparency = 1
        row.BorderSizePixel = 0
        row.Size = UDim2.new(1, -RIGHT_GAP, 0, ROW_HEIGHT)
        row.LayoutOrder = index
        row.Parent = frame

        local name = NewLabel(row, DisplayName(entry), 15)

        name.Size = UDim2.new(1, -(BUTTON_WIDTH + 12), 1, 0)

        local button = GUI.CreateWidget("Button", row, {
            Name = "Load",
            Text = "Load",
            Position = UDim2.new(1, -BUTTON_WIDTH, 0, 2),
            Size = UDim2.fromOffset(BUTTON_WIDTH, ROW_HEIGHT - 4)
        })

        local loading = false

        button.OnClick:Connect(function()
            if loading then
                return
            end

            loading = true

            local gameName = tostring(entry.Name or entry.Id)

            status.Text = "Loading " .. gameName .. "..."
            pcall(function() button:SetEnabled(false) end)

            local ok, err = pcall(Options.Load, entry)

            loading = false

            -- Loading can update Universal and remove this tab, so check first.
            if button:IsDestroyed() then
                return
            end

            if ok then
                status.Text = "Loaded " .. gameName .. "."
            else
                status.Text = "Couldn't load " .. gameName .. ": " .. tostring(err)
                warn("[Scriptbase] " .. tostring(err))
            end

            button:SetEnabled(true)
            Refresh()
        end)

        rows[index] = {
            Entry = entry,
            Button = button
        }
    end

    Refresh = function()
        for _, row in ipairs(rows) do
            if not row.Button:IsDestroyed() then
                local loaded = Options.IsLoaded and Options.IsLoaded(row.Entry)

                row.Button:SetText(loaded and "Reload" or "Load")
            end
        end
    end

    Refresh()

    return {
        Refresh = Refresh
    }
end
