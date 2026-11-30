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

    -- Shows up in Universal > Keybinds as "Flee The Facility: Click the test button".
    -- No default key, so it does nothing until you set one.
    tab:AddKeybind("TestClick", {
        Text = "Click the test button",
        OnPress = Click
    })

    local esp = tab:AddTop("ESP", "ESP")

    local placeholder = title:Clone()

    placeholder.Text = "ESP tools will go here."
    placeholder.TextSize = 15
    placeholder.Font = Enum.Font.GothamMedium
    placeholder.TextTransparency = 0.35
    placeholder.Parent = esp.Frame
end
