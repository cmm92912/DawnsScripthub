local Button = {}

function Button.Create(renderer, parent, options)
    options = options or {}

    local theme = renderer.ResolveTheme(
        "Button",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local normalColor = options.BackgroundColor
        or colors.Surface

    local hoverColor = options.HoverColor
        or colors.SurfaceHover

    local pressedColor = options.PressedColor
        or colors.SurfacePressed

    local textColor = options.TextColor
        or colors.Text

    local instance = renderer.TextButton(parent, {
        Name = options.Name or "DawnButton",

        Size = options.Size
            or UDim2.fromOffset(140, dimensions.WidgetHeight),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = normalColor,

        BackgroundTransparency =
            options.BackgroundTransparency
            or options.Transparency
            or 0,

        BorderSizePixel = 0,

        Text = options.Text or "Button",
        TextColor3 = textColor,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0,

        AutoButtonColor = false
    })

    local component = renderer.Wrap(instance)

    local cleanup = renderer.CreateCleanup()

    local hovered = false
    local pressed = false

    local corner = nil
    local stroke = nil

    if options.CornerRadius ~= false then
        corner = renderer.Corner(
            instance,
            options.CornerRadius or dimensions.CornerRadius
        )
    end

    if options.BorderThickness ~= 0 then
        stroke = renderer.Stroke(instance, {
            Color = options.BorderColor or colors.Border,
            Thickness = options.BorderThickness
                or dimensions.BorderThickness
        })
    end

    component.OnClick = renderer.CreateEvent()
    component.OnRightClick = renderer.CreateEvent()
    component.OnHoverEnter = renderer.CreateEvent()
    component.OnHoverExit = renderer.CreateEvent()
    component.OnFocus = renderer.CreateEvent()
    component.OnFocusLost = renderer.CreateEvent()
    component.OnShow = renderer.CreateEvent()
    component.OnHide = renderer.CreateEvent()
    component.OnDestroy = renderer.CreateEvent()

    local eventNames = {
        "OnClick",
        "OnRightClick",
        "OnHoverEnter",
        "OnHoverExit",
        "OnFocus",
        "OnFocusLost",
        "OnShow",
        "OnHide",
        "OnDestroy"
    }

    for _, name in ipairs(eventNames) do
        cleanup:Add(component[name])

        if type(options[name]) == "function" then
            cleanup:Add(
                component[name]:Connect(options[name])
            )
        end
    end

    local function updateAppearance(instant)
        if component:IsDestroyed() then
            return
        end

        local background = normalColor
        local foreground = textColor

        if not component:IsEnabled() then
            foreground = colors.TextDisabled
        elseif pressed then
            background = pressedColor
        elseif hovered then
            background = hoverColor
        end

        local properties = {
            BackgroundColor3 = background,
            TextColor3 = foreground
        }

        if instant or not theme.Animation.Enabled then
            renderer.GetSystems().Animation.Cancel(
                instance,
                "ButtonAppearance"
            )

            renderer.ApplyProperties(instance, properties)
        else
            renderer.Animate(instance, properties, {
                Channel = "ButtonAppearance",
                Duration = theme.Animation.Fast,
                EasingStyle = theme.Animation.EasingStyle,
                EasingDirection = theme.Animation.EasingDirection
            })
        end
    end

    component:Connect(instance.MouseEnter, function()
        hovered = true

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(instance.MouseLeave, function()
        hovered = false
        pressed = false

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverExit:Fire()
        end
    end)

    component:Connect(instance.MouseButton1Down, function()
        if not component:IsEnabled() then
            return
        end

        pressed = true
        updateAppearance()
    end)

    component:Connect(instance.MouseButton1Up, function()
        pressed = false
        updateAppearance()
    end)

    component:Connect(instance.Activated, function()
        if not component:IsEnabled() then
            return
        end

        pressed = false
        updateAppearance()

        component.OnClick:Fire()
    end)

    component:Connect(instance.MouseButton2Click, function()
        if component:IsEnabled() then
            component.OnRightClick:Fire()
        end
    end)

    component:Connect(instance.SelectionGained, function()
        component.OnFocus:Fire()
    end)

    component:Connect(instance.SelectionLost, function()
        component.OnFocusLost:Fire()
    end)

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component.OnShow:Fire()
            else
                hovered = false
                pressed = false

                updateAppearance(true)

                component.OnHide:Fire()
            end
        end
    )

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseDestroy = component.Destroy

    function component:Enable()
        baseEnable(self)
        updateAppearance()

        return self
    end

    function component:Disable()
        hovered = false
        pressed = false

        baseDisable(self)
        updateAppearance()

        return self
    end

    function component:SetEnabled(enabled)
        if enabled then
            return self:Enable()
        end

        return self:Disable()
    end

    function component:SetVisible(visible)
        if visible then
            return self:Show()
        end

        return self:Hide()
    end

    function component:IsVisible()
        return not self:IsDestroyed()
            and instance.Visible
    end

    function component:SetText(text)
        return self:SetProperty("Text", tostring(text))
    end

    function component:GetText()
        return self:GetProperty("Text")
    end

    function component:SetBackgroundColor(color)
        normalColor = color
        updateAppearance()

        return self
    end

    function component:SetHoverColor(color)
        hoverColor = color
        updateAppearance()

        return self
    end

    function component:SetPressedColor(color)
        pressedColor = color
        updateAppearance()

        return self
    end

    function component:SetTextColor(color)
        textColor = color
        updateAppearance()

        return self
    end

    function component:SetCornerRadius(radius)
        if not corner then
            corner = renderer.Corner(instance, radius)
        else
            corner.CornerRadius = type(radius) == "number"
                and UDim.new(0, radius)
                or radius
        end

        return self
    end

    function component:SetBorderColor(color)
        if not stroke then
            stroke = renderer.Stroke(instance, {
                Thickness = dimensions.BorderThickness
            })
        end

        stroke.Color = color

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        self.OnDestroy:Fire()

        renderer.GetSystems().Focus.Unregister(self)
        renderer.GetSystems().Animation.CancelAll(instance)

        cleanup:Destroy()

        baseDestroy(self)
    end

    renderer.GetSystems().Focus.Register(component)

    component.Enabled = options.Enabled ~= false

    updateAppearance(true)

    return component
end

return Button
