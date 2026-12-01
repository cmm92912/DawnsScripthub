local UserInputService = game:GetService("UserInputService")

local ColorPicker = {}

function ColorPicker.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "ColorPicker",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local initialColor = options.Value
        or Color3.fromRGB(110, 125, 255)

    assert(
        typeof(initialColor) == "Color3",
        "Expected a Color3 value"
    )

    local hue, saturation, value = initialColor:ToHSV()

    local opened = false
    local dragging = nil
    local dragInput = nil
    local hovered = false

    local popupHeight = 230

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnColorPicker",

        Size = options.Size
            or UDim2.fromOffset(220, dimensions.WidgetHeight),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = false,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local baseZIndex = instance.ZIndex
    local cleanup = renderer.CreateCleanup()

    local state = renderer.CreateState(
        initialColor,
        function(color)
            return typeof(color) == "Color3"
        end
    )

    cleanup:Add(state)

    local header = renderer.TextButton(instance, {
        Name = "Header",

        Size = UDim2.fromScale(1, 1),

        BackgroundColor3 = colors.Surface,
        BorderSizePixel = 0,

        Text = "",
        AutoButtonColor = false,

        Interactable = options.Enabled ~= false,

        ZIndex = instance.ZIndex + 1
    })

    renderer.Corner(
        header,
        options.CornerRadius or dimensions.CornerRadius
    )

    local headerStroke = renderer.Stroke(header, {
        Color = options.BorderColor or colors.Border,
        Thickness = dimensions.BorderThickness
    })

    local label = renderer.Text(header, {
        Name = "Label",

        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -60, 1, 0),

        BackgroundTransparency = 1,

        Text = options.Text or "Color",
        TextColor3 = options.TextColor or colors.Text,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,

        ZIndex = instance.ZIndex + 2
    })

    local preview = renderer.RoundedBox(header, {
        Name = "Preview",

        Position = UDim2.new(1, -8, 0.5, 0),
        AnchorPoint = Vector2.new(1, 0.5),

        Size = UDim2.fromOffset(36, 20),

        BackgroundColor3 = initialColor,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 2
    }, 4)

    renderer.Stroke(preview, {
        Color = colors.Border,
        Thickness = 1
    })

    local popup = renderer.RoundedBox(instance, {
        Name = "Picker",

        Position = UDim2.new(0, 0, 1, 4),
        Size = UDim2.new(1, 0, 0, 0),

        BackgroundColor3 = colors.Surface,
        BorderSizePixel = 0,

        ClipsDescendants = true,
        Visible = false,

        ZIndex = instance.ZIndex + 20
    }, dimensions.CornerRadius)

    renderer.Stroke(popup, {
        Color = colors.Border,
        Thickness = dimensions.BorderThickness
    })

    local z = popup.ZIndex

    local saturationBox = renderer.Box(popup, {
        Name = "SaturationValue",

        Position = UDim2.fromOffset(10, 10),
        Size = UDim2.new(1, -20, 0, 150),

        BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
        BorderSizePixel = 0,

        Active = true,
        ZIndex = z + 1
    })

    local whiteOverlay = renderer.Box(saturationBox, {
        Name = "WhiteOverlay",

        Size = UDim2.fromScale(1, 1),

        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,

        ZIndex = z + 2
    })

    renderer.Gradient(whiteOverlay, {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1)
        })
    })

    local blackOverlay = renderer.Box(saturationBox, {
        Name = "BlackOverlay",

        Size = UDim2.fromScale(1, 1),

        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,

        ZIndex = z + 3
    })

    renderer.Gradient(blackOverlay, {
        Rotation = 90,

        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(1, 0)
        })
    })

    local cursor = renderer.RoundedBox(saturationBox, {
        Name = "Cursor",

        Size = UDim2.fromOffset(12, 12),

        Position = UDim2.fromScale(
            saturation,
            1 - value
        ),

        AnchorPoint = Vector2.new(0.5, 0.5),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        ZIndex = z + 4
    }, UDim.new(1, 0))

    renderer.Stroke(cursor, {
        Color = Color3.new(1, 1, 1),
        Thickness = 2
    })

    local saturationHitbox = renderer.TextButton(
        saturationBox,
        {
            Name = "Hitbox",

            Size = UDim2.fromScale(1, 1),

            BackgroundTransparency = 1,
            BorderSizePixel = 0,

            Text = "",
            AutoButtonColor = false,

            ZIndex = z + 5
        }
    )

    local hueBar = renderer.Box(popup, {
        Name = "Hue",

        Position = UDim2.fromOffset(10, 172),
        Size = UDim2.new(1, -20, 0, 14),

        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,

        Active = true,

        ZIndex = z + 1
    })

    local huePoints = {}

    for index = 0, 6 do
        table.insert(
            huePoints,
            ColorSequenceKeypoint.new(
                index / 6,
                Color3.fromHSV(index / 6, 1, 1)
            )
        )
    end

    renderer.Gradient(hueBar, {
        Color = ColorSequence.new(huePoints)
    })

    local hueCursor = renderer.RoundedBox(hueBar, {
        Name = "Cursor",

        Position = UDim2.fromScale(hue, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),

        Size = UDim2.fromOffset(6, 20),

        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,

        ZIndex = z + 2
    }, 2)

    renderer.Stroke(hueCursor, {
        Color = Color3.fromRGB(30, 30, 36),
        Thickness = 1
    })

    local hueHitbox = renderer.TextButton(hueBar, {
        Name = "Hitbox",

        Size = UDim2.fromScale(1, 1),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Text = "",
        AutoButtonColor = false,

        ZIndex = z + 3
    })

    local hexBox = renderer.TextBox(popup, {
        Name = "Hex",

        Position = UDim2.fromOffset(10, 196),
        Size = UDim2.new(1, -60, 0, 26),

        BackgroundColor3 = colors.Background,
        BorderSizePixel = 0,

        Text = "#" .. initialColor:ToHex(),
        TextColor3 = colors.Text,
        TextSize = typography.Normal,
        Font = typography.Font,

        ClearTextOnFocus = false,

        ZIndex = z + 1
    })

    renderer.Corner(hexBox, 4)

    local hexStroke = renderer.Stroke(hexBox, {
        Color = colors.Border,
        Thickness = 1
    })

    local popupPreview = renderer.RoundedBox(popup, {
        Name = "Preview",

        Position = UDim2.new(1, -10, 0, 196),
        AnchorPoint = Vector2.new(1, 0),

        Size = UDim2.fromOffset(40, 26),

        BackgroundColor3 = initialColor,
        BorderSizePixel = 0,

        ZIndex = z + 1
    }, 4)

    local eventNames = {
        "OnClick",
        "OnChanged",
        "OnOpened",
        "OnClosed",
        "OnDragStarted",
        "OnDragEnded",
        "OnValidationFailed",
        "OnHoverEnter",
        "OnHoverExit",
        "OnFocus",
        "OnFocusLost",
        "OnShow",
        "OnHide",
        "OnDestroy"
    }

    for _, name in ipairs(eventNames) do
        local event = renderer.CreateEvent()

        component[name] = event

        cleanup:Add(event)

        if type(options[name]) == "function" then
            cleanup:Add(event:Connect(options[name]))
        end
    end

    local function updateAppearance()
        if component:IsDestroyed() then
            return
        end

        local color = state:Get()
        local enabled = component:IsEnabled()

        preview.BackgroundColor3 = color
        popupPreview.BackgroundColor3 = color

        saturationBox.BackgroundColor3 =
            Color3.fromHSV(hue, 1, 1)

        cursor.Position = UDim2.fromScale(
            saturation,
            1 - value
        )

        hueCursor.Position = UDim2.fromScale(hue, 0.5)

        if not hexBox:IsFocused() then
            hexBox.Text = "#" .. color:ToHex()
        end

        label.TextColor3 = enabled
            and (options.TextColor or colors.Text)
            or colors.TextDisabled

        header.BackgroundColor3 = hovered and enabled
            and colors.SurfaceHover
            or colors.Surface

        headerStroke.Color = opened
            and colors.Accent
            or (options.BorderColor or colors.Border)
    end

    local function applyHSV(silent)
        local success, message = state:Set(
            Color3.fromHSV(hue, saturation, value),
            silent
        )

        if success then
            updateAppearance()
        end

        return success, message
    end

    local function updateFromPosition(position)
        if dragging == "SaturationValue" then
            local origin = saturationBox.AbsolutePosition
            local size = saturationBox.AbsoluteSize

            if size.X <= 0 or size.Y <= 0 then
                return
            end

            saturation = math.clamp(
                (position.X - origin.X) / size.X,
                0,
                1
            )

            value = 1 - math.clamp(
                (position.Y - origin.Y) / size.Y,
                0,
                1
            )

        elseif dragging == "Hue" then
            local width = hueBar.AbsoluteSize.X

            if width <= 0 then
                return
            end

            hue = math.clamp(
                (position.X - hueBar.AbsolutePosition.X)
                    / width,
                0,
                1
            )
        else
            return
        end

        applyHSV()
    end

    local function stopDragging()
        if not dragging then
            return
        end

        local previous = dragging

        dragging = nil
        dragInput = nil

        component.OnDragEnded:Fire(
            state:Get(),
            previous
        )
    end

    local function startDragging(input, mode)
        if not component:IsEnabled()
            or not opened
            or dragging
            or not systems.Input.IsPrimary(input) then

            return
        end

        dragging = mode
        dragInput = input

        component.OnDragStarted:Fire(
            state:Get(),
            mode
        )

        updateFromPosition(
            systems.Input.GetPosition(input)
        )
    end

    component:Connect(
        saturationHitbox.InputBegan,
        function(input)
            startDragging(input, "SaturationValue")
        end
    )

    component:Connect(
        hueHitbox.InputBegan,
        function(input)
            startDragging(input, "Hue")
        end
    )

    cleanup:Add(UserInputService.InputChanged:Connect(
        function(input)
            if not dragging or not dragInput then
                return
            end

            if dragInput.UserInputType
                == Enum.UserInputType.Touch then

                if input ~= dragInput then
                    return
                end

            elseif input.UserInputType
                ~= Enum.UserInputType.MouseMovement then

                return
            end

            updateFromPosition(
                systems.Input.GetPosition(input)
            )
        end
    ))

    cleanup:Add(UserInputService.InputEnded:Connect(
        function(input)
            if not dragging or not dragInput then
                return
            end

            if input == dragInput
                or (
                    dragInput.UserInputType
                        == Enum.UserInputType.MouseButton1
                    and input.UserInputType
                        == Enum.UserInputType.MouseButton1
                ) then

                stopDragging()
            end
        end
    ))

    cleanup:Add(
        UserInputService.WindowFocusReleased:Connect(
            stopDragging
        )
    )

    cleanup:Add(state:Connect(function(color, previous)
        component.OnChanged:Fire(color, previous)
    end))

    component:Connect(header.Activated, function()
        if not component:IsEnabled() then
            return
        end

        component:Toggle()

        component.OnClick:Fire()
    end)

    component:Connect(header.MouseEnter, function()
        hovered = true

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(header.MouseLeave, function()
        hovered = false

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverExit:Fire()
        end
    end)

    component:Connect(header.SelectionGained, function()
        component.OnFocus:Fire()
    end)

    component:Connect(header.SelectionLost, function()
        component.OnFocusLost:Fire()
    end)

    component:Connect(hexBox.Focused, function()
        hexStroke.Color = colors.Accent
    end)

    component:Connect(hexBox.FocusLost, function()
        local success, message = component:SetHex(
            hexBox.Text
        )

        if not success then
            component.OnValidationFailed:Fire(
                hexBox.Text,
                message
            )
        end

        hexStroke.Color = colors.Border

        hexBox.Text = "#" .. state:Get():ToHex()
    end)

    cleanup:Add(UserInputService.InputBegan:Connect(
        function(input)
            if not opened then
                return
            end

            if input.KeyCode == Enum.KeyCode.Escape then
                component:Close()

                return
            end

            if not systems.Input.IsPrimary(input) then
                return
            end

            local position = systems.Input.GetPosition(input)

            if not systems.Input.IsPointerInside(
                header,
                position
            ) and not systems.Input.IsPointerInside(
                popup,
                position
            ) then

                component:Close()
            end
        end
    ))

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component.OnShow:Fire()
            else
                component:Close(true)

                component.OnHide:Fire()
            end
        end
    )

    local function animatePopup(height, instant, callback)
        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(
                popup,
                "ColorPicker"
            )

            popup.Size = UDim2.new(1, 0, 0, height)

            if callback then
                callback()
            end
        else
            renderer.Animate(popup, {
                Size = UDim2.new(1, 0, 0, height)
            }, {
                Channel = "ColorPicker",
                Duration = theme.Animation.Fast,
                OnComplete = callback
            })
        end
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    -- The popup hangs below the picker, so it has to draw over whatever comes after
    -- it. Raising only this picker isn't enough when it sits inside a container (like
    -- the ESP team list): the container's later siblings would still cover it. So raise
    -- every container up to the scrolling page / ScreenGui too, and put them back on close.
    local raisedAncestors = {}

    local function raiseAncestors()
        local node = instance.Parent

        while node and node:IsA("GuiObject") and not node:IsA("ScrollingFrame") do
            if raisedAncestors[node] == nil then
                raisedAncestors[node] = node.ZIndex
                node.ZIndex = node.ZIndex + 100
            end

            node = node.Parent
        end
    end

    local function restoreAncestors()
        for node, zIndex in pairs(raisedAncestors) do
            if node.Parent then
                node.ZIndex = zIndex
            end
        end

        table.clear(raisedAncestors)
    end

    function component:Open(instant)
        if opened
            or not self:IsEnabled()
            or not instance.Visible then

            return self
        end

        opened = true
        instance.ZIndex = baseZIndex + 100
        raiseAncestors()
        popup.Visible = true

        animatePopup(popupHeight, instant)

        updateAppearance()

        self.OnOpened:Fire()

        return self
    end

    function component:Close(instant)
        if not opened then
            return self
        end

        opened = false

        stopDragging()

        hexBox:ReleaseFocus()

        animatePopup(0, instant, function()
            if not opened and not self:IsDestroyed() then
                popup.Visible = false
                instance.ZIndex = baseZIndex
                restoreAncestors()
            end
        end)

        updateAppearance()

        self.OnClosed:Fire()

        return self
    end

    function component:Toggle()
        if opened then
            return self:Close()
        end

        return self:Open()
    end

    function component:IsOpen()
        return opened
    end

    function component:GetValue()
        return state:Get()
    end

    function component:GetColor()
        return state:Get()
    end

    function component:SetColor(color, silent)
        assert(
            typeof(color) == "Color3",
            "Expected a Color3 value"
        )

        local newHue, newSaturation, newValue =
            color:ToHSV()

        if newSaturation > 0 and newValue > 0 then
            hue = newHue
        end

        if newValue > 0 then
            saturation = newSaturation
        end

        value = newValue

        local success, message = state:Set(color, silent)

        if success then
            updateAppearance()
        end

        return success, message
    end

    function component:SetValue(color, silent)
        return self:SetColor(color, silent)
    end

    function component:GetHSV()
        return hue, saturation, value
    end

    function component:SetHSV(h, s, v, silent)
        assert(
            type(h) == "number"
                and type(s) == "number"
                and type(v) == "number"
                and h == h
                and s == s
                and v == v,
            "Expected numeric HSV values"
        )

        hue = math.clamp(h, 0, 1)
        saturation = math.clamp(s, 0, 1)
        value = math.clamp(v, 0, 1)

        return applyHSV(silent)
    end

    function component:GetRGB()
        local color = state:Get()

        return math.round(color.R * 255),
            math.round(color.G * 255),
            math.round(color.B * 255)
    end

    function component:SetRGB(r, g, b, silent)
        return self:SetColor(
            Color3.fromRGB(
                math.clamp(r, 0, 255),
                math.clamp(g, 0, 255),
                math.clamp(b, 0, 255)
            ),
            silent
        )
    end

    function component:GetHex()
        return "#" .. state:Get():ToHex()
    end

    function component:SetHex(hex, silent)
        hex = tostring(hex)
            :gsub("%s", "")
            :gsub("^#", "")

        if #hex == 3 and hex:match("^%x+$") then
            hex = hex:gsub(".", function(character)
                return character .. character
            end)
        end

        if #hex ~= 6 or not hex:match("^%x+$") then
            return false, "Invalid hexadecimal color"
        end

        return self:SetColor(
            Color3.fromHex(hex),
            silent
        )
    end

    function component:SetText(text)
        label.Text = tostring(text)

        return self
    end

    function component:GetText()
        return label.Text
    end

    function component:IsDragging()
        return dragging ~= nil
    end

    function component:Enable()
        baseEnable(self)

        header.Interactable = true
        saturationHitbox.Interactable = true
        hueHitbox.Interactable = true
        hexBox.TextEditable = true

        updateAppearance()

        return self
    end

    function component:Disable()
        baseDisable(self)

        header.Interactable = false
        saturationHitbox.Interactable = false
        hueHitbox.Interactable = false
        hexBox.TextEditable = false

        hovered = false

        self:Close(true)

        updateAppearance()

        return self
    end

    function component:SetEnabled(enabled)
        if enabled then
            return self:Enable()
        end

        return self:Disable()
    end

    function component:IsVisible()
        return not self:IsDestroyed()
            and instance.Visible
    end

    function component:Reset(silent)
        baseReset(self)

        self:Close(true)

        hue, saturation, value = initialColor:ToHSV()

        state:Reset(silent)

        updateAppearance()

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        stopDragging()

        self.OnDestroy:Fire()

        systems.Focus.Unregister(header)
        systems.Focus.Unregister(hexBox)

        systems.Animation.CancelAll(popup)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(header)
    systems.Focus.Register(hexBox)

    updateAppearance()

    return component
end

return ColorPicker
