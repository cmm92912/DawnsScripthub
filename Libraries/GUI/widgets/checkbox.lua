local Checkbox = {}

function Checkbox.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Checkbox",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local boxSize = options.BoxSize or 20

    local instance = renderer.TextButton(parent, {
        Name = options.Name or "DawnCheckbox",

        Size = options.Size
            or UDim2.fromOffset(160, dimensions.WidgetHeight),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Text = "",
        AutoButtonColor = false,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    local state = renderer.CreateState(
        options.Checked == true,
        function(value)
            return type(value) == "boolean"
        end
    )

    local box = renderer.RoundedBox(instance, {
        Name = "Checkbox",

        Size = UDim2.fromOffset(boxSize, boxSize),

        Position = UDim2.new(0, 0, 0.5, 0),
        AnchorPoint = Vector2.new(0, 0.5),

        BackgroundColor3 = colors.Surface,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 1
    }, options.CornerRadius or 4)

    local stroke = renderer.Stroke(box, {
        Color = options.BorderColor or colors.Border,
        Thickness = options.BorderThickness or 1
    })

    local checkmark = renderer.Text(box, {
        Name = "Checkmark",

        Size = UDim2.fromScale(1, 1),

        BackgroundTransparency = 1,

        Text = "✓",
        TextColor3 = options.CheckmarkColor or colors.Text,
        TextSize = boxSize * 0.8,
        Font = Enum.Font.GothamBold,

        TextTransparency = 1,

        ZIndex = instance.ZIndex + 2
    })

    local label = renderer.Text(instance, {
        Name = "Label",

        Position = UDim2.fromOffset(boxSize + 8, 0),
        Size = UDim2.new(1, -(boxSize + 8), 1, 0),

        BackgroundTransparency = 1,

        Text = options.Text or "Checkbox",
        TextColor3 = options.TextColor or colors.Text,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Left,

        ZIndex = instance.ZIndex + 1
    })

    local hovered = false

    local checkedColor = options.CheckedColor
        or colors.Accent

    local uncheckedColor = options.UncheckedColor
        or colors.Surface

    local hoverColor = options.HoverColor
        or colors.SurfaceHover

    local eventNames = {
        "OnClick",
        "OnRightClick",
        "OnChanged",
        "OnHoverEnter",
        "OnHoverExit",
        "OnFocus",
        "OnFocusLost",
        "OnShow",
        "OnHide",
        "OnDestroy"
    }

    cleanup:Add(state)

    for _, name in ipairs(eventNames) do
        local event = renderer.CreateEvent()

        component[name] = event

        cleanup:Add(event)

        if type(options[name]) == "function" then
            cleanup:Add(event:Connect(options[name]))
        end
    end

    local function animate(target, properties, instant)
        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(target, "Checkbox")

            renderer.ApplyProperties(target, properties)
        else
            renderer.Animate(target, properties, {
                Channel = "Checkbox",
                Duration = theme.Animation.Fast
            })
        end
    end

    local function updateAppearance(instant)
        if component:IsDestroyed() then
            return
        end

        local checked = state:Get()
        local enabled = component:IsEnabled()

        local background = uncheckedColor

        if checked then
            background = checkedColor
        elseif hovered and enabled then
            background = hoverColor
        end

        local borderColor = options.BorderColor
            or colors.Border

        if checked then
            borderColor = checkedColor
        end

        animate(box, {
            BackgroundColor3 = background,
            BackgroundTransparency = enabled and 0 or 0.4
        }, instant)

        animate(stroke, {
            Color = borderColor
        }, instant)

        animate(checkmark, {
            TextTransparency = checked and 0 or 1
        }, instant)

        animate(label, {
            TextColor3 = enabled
                and (options.TextColor or colors.Text)
                or colors.TextDisabled
        }, instant)
    end

    cleanup:Add(state:Connect(function(value, previous)
        updateAppearance()

        component.OnChanged:Fire(value, previous)
    end))

    component:Connect(instance.Activated, function()
        if not component:IsEnabled() then
            return
        end

        component:Toggle()

        component.OnClick:Fire()
    end)

    component:Connect(instance.MouseButton2Click, function()
        if component:IsEnabled() then
            component.OnRightClick:Fire()
        end
    end)

    component:Connect(instance.MouseEnter, function()
        hovered = true

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(instance.MouseLeave, function()
        hovered = false

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverExit:Fire()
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

                updateAppearance(true)

                component.OnHide:Fire()
            end
        end
    )

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseDestroy = component.Destroy
    local baseReset = component.Reset

    function component:GetChecked()
        return state:Get()
    end

    function component:IsChecked()
        return state:Get()
    end

    function component:SetChecked(value, silent)
        local success, message = state:Set(value, silent)

        if success then
            updateAppearance()
        end

        return success, message
    end

    function component:Check(silent)
        return self:SetChecked(true, silent)
    end

    function component:Uncheck(silent)
        return self:SetChecked(false, silent)
    end

    function component:Toggle(silent)
        return self:SetChecked(not state:Get(), silent)
    end

    function component:GetValue()
        return self:GetChecked()
    end

    function component:SetValue(value, silent)
        return self:SetChecked(value, silent)
    end

    function component:SetText(text)
        label.Text = tostring(text)

        return self
    end

    function component:GetText()
        return label.Text
    end

    function component:SetCheckedColor(color)
        checkedColor = color

        updateAppearance()

        return self
    end

    function component:SetUncheckedColor(color)
        uncheckedColor = color

        updateAppearance()

        return self
    end

    function component:Enable()
        baseEnable(self)

        updateAppearance()

        return self
    end

    function component:Disable()
        hovered = false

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

    function component:IsVisible()
        return not self:IsDestroyed()
            and instance.Visible
    end

    function component:Reset(silent)
        baseReset(self)

        state:Reset(silent)

        updateAppearance()

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        self.OnDestroy:Fire()

        systems.Focus.Unregister(self)

        systems.Animation.CancelAll(box)
        systems.Animation.CancelAll(stroke)
        systems.Animation.CancelAll(checkmark)
        systems.Animation.CancelAll(label)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(component)

    updateAppearance(true)

    return component
end

return Checkbox
