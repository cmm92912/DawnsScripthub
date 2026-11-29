-- Dawn's Scriptbase
-- Universal/main.lua

return function(GUI, DrawGUI, CreateCloseButton)
    -- Draw the main GUI
    local GuiData = DrawGUI(GUI)

    -- Create the close button
    GuiData.CloseButton = CreateCloseButton(GUI, GuiData)

    -- Draw the temporary test text
    local label = Instance.new("TextLabel")

    label.Name = "TestLabel"
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = UDim2.fromScale(0.5, 0.5)
    label.Size = UDim2.fromScale(0.8, 0.2)

    label.BackgroundTransparency = 1
    label.BorderSizePixel = 0

    label.Text = "It worked :D"
    label.TextSize = 24
    label.Font = Enum.Font.GothamMedium
    label.TextColor3 = Color3.fromHex("DEDAF5")
    label.TextTransparency = 0.35

    label.Parent = GuiData.Panel

    GuiData.TestLabel = label

    return GuiData
end
