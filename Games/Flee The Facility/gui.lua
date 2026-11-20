
return function(GUI)
    local screen = GUI.CreateScreen({
        Name = "DawnFTF",
    })

    local window = GUI.CreateRoundedBox(screen, {
        Name = "MainWindow",
        Size = UDim2.fromOffset(320, 200),
        Position = UDim2.new(0.5, -160, 0.5, -100),
        BackgroundColor3 = Color3.fromRGB(25, 25, 32),
        BorderSizePixel = 0,
    }, UDim.new(0, 12))

    GUI.CreateText(window, {
        Name = "Title",
        Size = UDim2.new(1, -24, 0, 40),
        Position = UDim2.fromOffset(12, 8),
        BackgroundTransparency = 1,
        Text = "Dawn | Flee The Facility",
        TextColor3 = Color3.fromRGB(240, 240, 245),
        TextSize = 18,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    })

    local clicked = false

    local button = GUI.CreateButton(window, {
        Name = "TestButton",
        Text = "Click Me!",
        Size = UDim2.fromOffset(160, 40),
        Position = UDim2.fromOffset(80, 90),

        OnClick = function()
            clicked = not clicked
            print("Dawn GUI button clicked!")
        end,
    })

    button.Instance.Activated:Connect(function()
        button:SetText(clicked and "It works!" or "Click Me!")
    end)

    return screen
end
