-- Dawn's Scriptbase
-- Games/Flee The Facility/gui.lua
--
-- Builds the Flee The Facility tab. Universal calls this again every time it
-- updates, so it should only build the tab. Anything it starts (connections,
-- loops) goes to tab:Add(...) so it's stopped before the rebuild.
-- tab.Data keeps values across rebuilds.

return function(tab)
    local GUI = tab.GUI
    local style = tab.Style

    local main = tab:AddTop("Main", "Main")

    local title = Instance.new("TextLabel")

    title.Name = "Title"
    title.BackgroundTransparency = 1
    title.BorderSizePixel = 0
    title.Size = UDim2.new(1, -40, 0, 28)
    title.LayoutOrder = 1
    title.Text = "Dawn | Flee The Facility"
    title.TextSize = 18
    title.Font = Enum.Font.GothamBold
    title.TextColor3 = style.Text
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = main.Frame

    tab.Data.Clicks = tab.Data.Clicks or 0

    local button = GUI.CreateWidget("Button", main.Frame, {
        Name = "TestButton",
        Text = "Clicks: " .. tab.Data.Clicks,
        Size = UDim2.fromOffset(160, 36),
        LayoutOrder = 2
    })

    local function Click()
        tab.Data.Clicks = tab.Data.Clicks + 1
        button:SetText("Clicks: " .. tab.Data.Clicks)
    end

    button.OnClick:Connect(Click)

    -- Shows up in Settings > Main (keybinds) as "Flee The Facility: Click the test button".
    -- No default key, so it does nothing until you set one.
    tab:AddKeybind("TestClick", {
        Text = "Click the test button",
        OnPress = Click
    })

    -- Tools: game dumps (so FTF features can use the game's real object names)

    local tools = tab:AddTop("Tools", "Tools")

    local function ToolLabel(text, order, faded)
        local label = title:Clone()

        label.Text = text
        label.TextSize = faded and 13 or 16
        label.Font = faded and Enum.Font.GothamMedium or Enum.Font.GothamBold
        label.TextTransparency = faded and 0.3 or 0
        label.TextWrapped = true
        label.Size = UDim2.new(1, -40, 0, faded and 34 or 26)
        label.LayoutOrder = order
        label.Parent = tools.Frame

        return label
    end

    ToolLabel("Dump game info", 1)
    ToolLabel("Saves FTF's structure to Dawn's Scripthub/Dumps/. Do one as a survivor and one as the beast "
        .. "during a round (and one in the lobby if you can), then send the files over.", 2, true)

    local status = ToolLabel("", 10, true)

    local KEYWORDS = {
        "Computer", "PC", "Hack", "Freeze", "Pod", "Capsule", "Tube", "Exit", "Door", "Gate",
        "Vent", "Crawl", "Beast", "Hammer", "Rope", "Gem", "Skill", "Check", "Jump", "Double",
        "Cooldown", "Rescue", "Captured", "Frozen", "Map", "Round", "Timer", "Status", "Survivor"
    }

    local dumping = false

    local function Dump(label)
        if dumping then
            return
        end

        dumping = true
        status.Text = "Dumping (" .. label .. ")... this can take a few seconds."

        local Dumper = tab.Dawn.Fetch("Universal/dumper.lua")
        local ok, path, lineCount, text = pcall(Dumper, tab.Dawn, {
            Label = "FTF " .. label,
            Keywords = KEYWORDS
        })

        dumping = false

        if not ok then
            status.Text = "Dump failed: " .. tostring(path)
        elseif path then
            status.Text = "Saved " .. lineCount .. " lines to " .. path
        elseif type(setclipboard) == "function" then
            setclipboard(text)
            status.Text = "Your executor can't save files, so the dump (" .. lineCount .. " lines) was copied to your clipboard."
        else
            status.Text = "Your executor can't save files or copy to the clipboard."
        end
    end

    for index, label in ipairs({"Survivor", "Beast", "Lobby"}) do
        local button = GUI.CreateWidget("Button", tools.Frame, {
            Name = "Dump" .. label,
            Text = "Dump (" .. string.lower(label) .. ")",
            Size = UDim2.fromOffset(180, 34),
            LayoutOrder = 2 + index
        })

        button.OnClick:Connect(function()
            Dump(label)
        end)
    end

    local esp = tab:AddTop("ESP", "ESP")

    local placeholder = title:Clone()

    placeholder.Text = "ESP tools will go here."
    placeholder.TextSize = 15
    placeholder.Font = Enum.Font.GothamMedium
    placeholder.TextTransparency = 0.35
    placeholder.Parent = esp.Frame
end
