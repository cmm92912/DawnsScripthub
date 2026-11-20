
local Button = {}

function Button.Create(renderer, parent, options)
    options = options or {}

    local normalColor = options.BackgroundColor
        or Color3.fromRGB(45, 45, 55)

    local hoverColor = options.HoverColor
        or Color3.fromRGB(65, 65, 80)

    local instance = renderer.Create("TextButton", {
        Name = options.Name or "DawnButton",
        Size = options.Size or UDim2.fromOffset(140, 36),
        Position = options.Position or UDim2.fromOffset(0, 0),
        BackgroundColor3 = normalColor,
        BackgroundTransparency = options.Transparency or 0,
        BorderSizePixel = 0,
        Text = options.Text or "Button",
        TextColor3 = options.TextColor or Color3.new(1, 1, 1),
        TextSize = options.TextSize or 14,
        Font = options.Font or Enum.Font.Gotham,
        AutoButtonColor = false,
    }, parent)

    if options.CornerRadius ~= false then
        renderer.Create("UICorner", {
            CornerRadius = options.CornerRadius
                or UDim.new(0, 6),
        }, instance)
    end

    local connections = {}

    connections[#connections + 1] =
        instance.MouseEnter:Connect(function()
            instance.BackgroundColor3 = hoverColor
        end)

    connections[#connections + 1] =
        instance.MouseLeave:Connect(function()
            instance.BackgroundColor3 = normalColor
        end)

    if type(options.OnClick) == "function" then
        connections[#connections + 1] =
            instance.Activated:Connect(function()
                options.OnClick()
            end)
    end

    local controller = {
        Instance = instance,
    }

    function controller:SetText(text)
        instance.Text = tostring(text)
    end

    function controller:SetVisible(visible)
        instance.Visible = visible
    end

    function controller:SetEnabled(enabled)
        instance.Interactable = enabled

        if not enabled then
            instance.BackgroundColor3 = normalColor
        end
    end

    function controller:Destroy()
        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end

        instance:Destroy()
    end

    return controller
end

return Button
