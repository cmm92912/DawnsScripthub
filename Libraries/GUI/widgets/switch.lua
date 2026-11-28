local Switch = {}

function Switch.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Switch",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local trackWidth = options.TrackWidth or 40
    local trackHeight = options.TrackHeight or 22
    local knobPadding = options.KnobPadding or 3

    local knobSize = trackHeight - knobPadding * 2

    local instance = renderer.TextButton(parent, {
        Name = options.Name or "DawnSwitch",

        Size = options.Size
            or UDim2.fromOffset(180, dimensions.WidgetHeight),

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
        options.Value == true,
        function(value)
            return type(value) == "boolean"
        end
    )

    cleanup:Add(state)

    local offColor = options.OffColor or colors.Border
    local onColor = options.OnColor or colors.Accent
    local knobColor = options.KnobColor or colors.Text
    local textColor = options.TextColor or colors.Text

    local track = renderer.RoundedBox(instance, {
        Name = "Track",

        Size = UDim2.fromOffset(
            trackWidth,
            trackHeight
        ),

        Position = UDim2.new(1, 0, 0.5, 0),
        AnchorPoint = Vector2.new(1, 0.5),

        BackgroundColor3 = offColor,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 1
    }, UDim.new(1, 0))

    local knob = renderer.RoundedBox(track, {
        Name = "Knob",

        Size = UDim2.fromOffset(knobSize, knobSize),

        Position = UDim2.fromOffset(
            knobPadding,
            knobPadding
        ),

        BackgroundColor3 = knobColor,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 2
    }, UDim.new(1, 0))

    local label = renderer.Text(instance, {
        Name = "Label",

        Size = UDim2.new(1, -(trackWidth + 10), 1, 0),

        BackgroundTransparency = 1,

        Text = options.Text or "Switch",
        TextColor3 = textColor,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Left,

        ZIndex = instance.ZIndex + 1
    })

    local hovered = false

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
            systems.Animation.Cancel(target, "Switch")

            renderer.ApplyProperties(target, properties)
        else
            renderer.Animate(target, properties, {
                Channel = "Switch",
                Duration = options.AnimationDuration
                    or theme.Animation.Normal,

                EasingStyle = Enum.EasingStyle.Quad,
                EasingDirection = Enum.EasingDirection.Out
            })
        end
    end

    local function updateAppearance(instant)
        if component:IsDestroyed() then
            return
        end

        local value = state:Get()
        local enabled = component:IsEnabled()

        local background = value and onColor or offColor

        if hovered and enabled then
            background = background:Lerp(
                Color3.new(1, 1, 1),
                0.12
            )
        end

        local knobX = value
            and (trackWidth - knobSize - knobPadding)
            or knobPadding

        animate(track, {
            BackgroundColor3 = background,
            BackgroundTransparency = enabled and 0 or 0.4
        }, instant)

        animate(knob, {
            Position = UDim2.fromOffset(
                knobX,
                knobPadding
            ),

            BackgroundColor3 = knobColor,
            BackgroundTransparency = enabled and 0 or 0.4
        }, instant)

        animate(label, {
            TextColor3 = enabled
                and textColor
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

    function component:GetValue()
        return state:Get()
    end

    function component:SetValue(value, silent)
        local success, message = state:Set(value, silent)

        if success then
            updateAppearance()
        end

        return success, message
    end

    function component:IsOn()
        return state:Get()
    end

    function component:TurnOn(silent)
        return self:SetValue(true, silent)
    end

    function component:TurnOff(silent)
        return self:SetValue(false, silent)
    end

    function component:Toggle(silent)
        return self:SetValue(not state:Get(), silent)
    end

    function component:SetText(text)
        label.Text = tostring(text)

        return self
    end

    function component:GetText()
        return label.Text
    end

    function component:SetOnColor(color)
        onColor = color

        updateAppearance()

        return self
    end

    function component:SetOffColor(color)
        offColor = color

        updateAppearance()

        return self
    end

    function component:SetKnobColor(color)
        knobColor = color

        updateAppearance()

        return self
    end

    function component:SetTextColor(color)
        textColor = color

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

        systems.Animation.CancelAll(track)
        systems.Animation.CancelAll(knob)
        systems.Animation.CancelAll(label)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(component)

    updateAppearance(true)

    return component
end

return Switch
