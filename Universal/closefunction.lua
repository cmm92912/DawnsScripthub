-- Dawn's Scriptbase
-- Universal/closefunction.lua

return function(GUI, GuiData)
    local button = Instance.new("TextButton")

    button.Name = "CloseButton"
    button.AnchorPoint = Vector2.new(1, 0)
    button.Position = UDim2.new(1, -12, 0, 12)
    button.Size = UDim2.fromOffset(28, 28)

    button.BackgroundTransparency = 1
    button.BorderSizePixel = 0
    button.AutoButtonColor = false

    button.Text = "×"
    button.TextSize = 26
    button.Font = Enum.Font.GothamMedium
    button.TextColor3 = Color3.fromHex("DEDaf5")
    button.TextTransparency = 0.35

    button.Parent = GuiData.Panel

    button.Activated:Connect(function()
        GuiData.Screen:Hide()
    end)

    return button
end
