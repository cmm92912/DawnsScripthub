-- Dawn's Scriptbase
-- Universal/guidraw.lua

return function(GUI)
    local screen = GUI.CreateManagedScreen({
        Name = "DawnsUniversal",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        Overlay = true
    })

    local panel = GUI.CreateRoundedBox(screen:GetRoot(), {
        Name = "MainPanel",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(700, 450),

        BackgroundColor3 = Color3.fromHex("1E1E4E"),
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0
    }, 20)

    local outline = GUI.CreateStroke(panel, {
        Color = Color3.fromHex("1971C2"),
        Thickness = 3,
        Transparency = 0.35,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    return {
        Screen = screen,
        Panel = panel,
        Outline = outline
    }
end
