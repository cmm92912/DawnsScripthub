local UserInputService = game:GetService("UserInputService")

local Slider = {}

function Slider.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Slider",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local minimum = options.Min or 0
    local maximum = options.Max or 100
    local step = options.Step or 1

    assert(maximum > minimum, "Max must exceed Min")
    assert(step >= 0, "Step cannot be negative")

    local trackHeight = options.TrackHeight or 6
    local knobSize = options.KnobSize or 14

    local dragging = false
    local dragInput = nil
    local hovered = false

    local trackColor = options.TrackColor or colors.Border
    local fillColor = options.FillColor or colors.Accent
    local knobColor = options.KnobColor or colors.Text
    local textColor = options.TextColor or colors.Text

    local formatter = options.Formatter

    -- Clicking the value lets you type one. Typed values can go past the
    -- slider (TypeMin / TypeMax, default = Min / Max); the knob just stays at
    -- the edge.
    local typeable = options.Typeable ~= false
    local typeMin = math.min(options.TypeMin or minimum, minimum)
    local typeMax = math.max(options.TypeMax or maximum, maximum)

    local function normalize(value)
        value = math.clamp(value, minimum, maximum)

        if step > 0 and value ~= maximum then
            value = minimum
                + math.round((value - minimum) / step) * step
        end

        return math.clamp(value, minimum, maximum)
    end

    local function normalizeTyped(value)
        return math.clamp(value, typeMin, typeMax)
    end

    local function normalizeAny(value)
        if value < minimum or value > maximum then
            return normalizeTyped(value)
        end

        return normalize(value)
    end

    local initialValue = normalizeAny(
        options.Value or minimum
    )

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnSlider",

        Size = options.Size
            or UDim2.fromOffset(220, 48),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    local state = renderer.CreateState(
        initialValue,
        function(value)
            return type(value) == "number"
                and value == value
                and value >= typeMin
                and value <= typeMax
        end
    )

    cleanup:Add(state)

    local label = renderer.Text(instance, {
        Name = "Label",

        Size = UDim2.new(0.65, 0, 0, 22),

        BackgroundTransparency = 1,

        Text = options.Text or "Slider",
        TextColor3 = textColor,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Left,

        ZIndex = instance.ZIndex + 1
    })

    local valueLabel = (typeable and renderer.TextBox or renderer.Text)(instance, {
        Name = "Value",

        Position = UDim2.fromScale(1, 0),
        AnchorPoint = Vector2.new(1, 0),

        Size = UDim2.new(0.35, 0, 0, 22),

        BackgroundTransparency = 1,

        Text = "",
        TextColor3 = colors.TextSecondary,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Right,

        Visible = options.ShowValue ~= false,

        ZIndex = instance.ZIndex + 1
    })

    local hitbox = renderer.TextButton(instance, {
        Name = "Hitbox",

        Position = UDim2.fromOffset(0, 22),
        Size = UDim2.new(1, 0, 1, -22),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Text = "",
        AutoButtonColor = false,

        Interactable = options.Enabled ~= false,

        ZIndex = instance.ZIndex + 1
    })

    local track = renderer.RoundedBox(hitbox, {
        Name = "Track",

        Position = UDim2.new(0, knobSize / 2, 0.5, 0),
        AnchorPoint = Vector2.new(0, 0.5),

        Size = UDim2.new(1, -knobSize, 0, trackHeight),

        BackgroundColor3 = trackColor,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 2
    }, UDim.new(1, 0))

    local fill = renderer.RoundedBox(track, {
        Name = "Fill",

        Size = UDim2.fromScale(0, 1),

        BackgroundColor3 = fillColor,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 3
    }, UDim.new(1, 0))

    local knob = renderer.RoundedBox(track, {
        Name = "Knob",

        Position = UDim2.fromScale(0, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),

        Size = UDim2.fromOffset(knobSize, knobSize),

        BackgroundColor3 = knobColor,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 4
    }, UDim.new(1, 0))

    local eventNames = {
        "OnChanged",
        "OnDragStarted",
        "OnDragEnded",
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

    local function formatValue(value)
        if formatter then
            return tostring(formatter(value))
        end

        return string.format("%.10g", value)
            .. (options.Suffix or "")
    end

    local function animate(target, properties, instant)
        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(target, "Slider")

            renderer.ApplyProperties(target, properties)
        else
            renderer.Animate(target, properties, {
                Channel = "Slider",
                Duration = theme.Animation.Fast
            })
        end
    end

    local function updateAppearance(instant)
        if component:IsDestroyed() then
            return
        end

        local value = state:Get()
        local enabled = component:IsEnabled()

        local alpha = math.clamp(
            (value - minimum) / (maximum - minimum),
            0,
            1
        )

        local currentKnobSize = knobSize

        if enabled and (hovered or dragging) then
            currentKnobSize = knobSize + 4
        end

        if not (typeable and valueLabel:IsFocused()) then
            valueLabel.Text = formatValue(value)
        end

        animate(track, {
            BackgroundColor3 = trackColor,
            BackgroundTransparency = enabled and 0 or 0.4
        }, instant)

        animate(fill, {
            Size = UDim2.fromScale(alpha, 1),
            BackgroundColor3 = fillColor,
            BackgroundTransparency = enabled and 0 or 0.4
        }, instant or dragging)

        animate(knob, {
            Position = UDim2.fromScale(alpha, 0.5),

            Size = UDim2.fromOffset(
                currentKnobSize,
                currentKnobSize
            ),

            BackgroundColor3 = knobColor,
            BackgroundTransparency = enabled and 0 or 0.4
        }, instant or dragging)

        label.TextColor3 = enabled
            and textColor
            or colors.TextDisabled

        valueLabel.TextColor3 = enabled
            and colors.TextSecondary
            or colors.TextDisabled
    end

    local function setFromPosition(x)
        local width = track.AbsoluteSize.X

        if width <= 0 then
            return
        end

        local alpha = math.clamp(
            (x - track.AbsolutePosition.X) / width,
            0,
            1
        )

        component:SetValue(
            minimum + alpha * (maximum - minimum)
        )
    end

    local function stopDragging()
        if not dragging then
            return
        end

        dragging = false
        dragInput = nil

        updateAppearance()

        component.OnDragEnded:Fire(state:Get())
    end

    cleanup:Add(state:Connect(function(value, previous)
        component.OnChanged:Fire(value, previous)
    end))

    if typeable then
        valueLabel.ClearTextOnFocus = false

        -- Show the plain number while typing; apply it on Enter or click-away.
        component:Connect(valueLabel.Focused, function()
            valueLabel.Text = string.format("%.10g", state:Get())
        end)

        component:Connect(valueLabel.FocusLost, function()
            local number = tonumber((valueLabel.Text:gsub("[^%d%.%-eE]", "")))

            if number and number == number and math.abs(number) < math.huge then
                state:Set(normalizeTyped(number))
            end

            updateAppearance()
        end)
    end

    component:Connect(hitbox.InputBegan, function(input)
        if not component:IsEnabled() or dragging then
            return
        end

        if not systems.Input.IsPrimary(input) then
            return
        end

        dragging = true
        dragInput = input

        component.OnDragStarted:Fire(state:Get())

        setFromPosition(input.Position.X)
    end)

    cleanup:Add(UserInputService.InputChanged:Connect(
        function(input)
            if not dragging or not component:IsEnabled() then
                return
            end

            if dragInput.UserInputType == Enum.UserInputType.Touch then
                if input ~= dragInput then
                    return
                end
            elseif input.UserInputType
                ~= Enum.UserInputType.MouseMovement then

                return
            end

            setFromPosition(input.Position.X)
        end
    ))

    cleanup:Add(UserInputService.InputEnded:Connect(
        function(input)
            if not dragging then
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

    cleanup:Add(UserInputService.WindowFocusReleased:Connect(
        stopDragging
    ))

    cleanup:Add(UserInputService.InputBegan:Connect(
        function(input, processed)
            if processed
                or not component:IsEnabled()
                or not instance.Visible
                or systems.Input.IsTyping() then

                return
            end

            local GuiService = game:GetService("GuiService")

            if GuiService.SelectedObject ~= hitbox then
                return
            end

            local increment = step > 0
                and step
                or (maximum - minimum) / 100

            if input.KeyCode == Enum.KeyCode.Left then
                component:SetValue(state:Get() - increment)
            elseif input.KeyCode == Enum.KeyCode.Right then
                component:SetValue(state:Get() + increment)
            elseif input.KeyCode == Enum.KeyCode.Home then
                component:SetValue(minimum)
            elseif input.KeyCode == Enum.KeyCode.End then
                component:SetValue(maximum)
            end
        end
    ))

    component:Connect(hitbox.MouseEnter, function()
        hovered = true

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(hitbox.MouseLeave, function()
        hovered = false

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverExit:Fire()
        end
    end)

    component:Connect(hitbox.SelectionGained, function()
        component.OnFocus:Fire()
    end)

    component:Connect(hitbox.SelectionLost, function()
        component.OnFocusLost:Fire()
    end)

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component.OnShow:Fire()
            else
                stopDragging()

                hovered = false

                updateAppearance(true)

                component.OnHide:Fire()
            end
        end
    )

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetValue()
        return state:Get()
    end

    function component:SetValue(value, silent)
        assert(
            type(value) == "number"
                and value == value
                and math.abs(value) < math.huge,
            "Expected a finite numeric value"
        )

        local success, message = state:Set(
            normalizeAny(value),
            silent
        )

        if success then
            updateAppearance()
        end

        return success, message
    end

    function component:GetMin()
        return minimum
    end

    function component:GetMax()
        return maximum
    end

    function component:GetRange()
        return minimum, maximum
    end

    -- What typing allows (wider than the slider).
    function component:GetTypeRange()
        return typeMin, typeMax
    end

    function component:SetRange(minValue, maxValue, silent)
        assert(
            type(minValue) == "number"
                and type(maxValue) == "number"
                and maxValue > minValue,
            "Invalid slider range"
        )

        minimum = minValue
        maximum = maxValue

        state:SetDefault(normalize(initialValue))

        self:SetValue(state:Get(), silent)

        return self
    end

    function component:SetMin(value, silent)
        return self:SetRange(value, maximum, silent)
    end

    function component:SetMax(value, silent)
        return self:SetRange(minimum, value, silent)
    end

    function component:GetStep()
        return step
    end

    function component:SetStep(value, silent)
        assert(
            type(value) == "number"
                and value >= 0
                and value < math.huge,
            "Invalid slider step"
        )

        step = value

        state:SetDefault(normalize(initialValue))

        self:SetValue(state:Get(), silent)

        return self
    end

    function component:GetPercentage()
        return (state:Get() - minimum)
            / (maximum - minimum)
    end

    function component:SetPercentage(value, silent)
        return self:SetValue(
            minimum
                + math.clamp(value, 0, 1)
                * (maximum - minimum),
            silent
        )
    end

    function component:IsDragging()
        return dragging
    end

    function component:SetText(text)
        label.Text = tostring(text)

        return self
    end

    function component:GetText()
        return label.Text
    end

    function component:SetShowValue(enabled)
        valueLabel.Visible = enabled == true

        return self
    end

    function component:SetFormatter(callback)
        assert(
            callback == nil or type(callback) == "function",
            "Expected a formatter function or nil"
        )

        formatter = callback

        updateAppearance(true)

        return self
    end

    function component:SetTrackColor(color)
        trackColor = color

        updateAppearance()

        return self
    end

    function component:SetFillColor(color)
        fillColor = color

        updateAppearance()

        return self
    end

    function component:SetKnobColor(color)
        knobColor = color

        updateAppearance()

        return self
    end

    function component:Enable()
        baseEnable(self)

        hitbox.Interactable = true

        updateAppearance()

        return self
    end

    function component:Disable()
        baseDisable(self)

        hitbox.Interactable = false

        hovered = false

        stopDragging()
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

        self:SetValue(initialValue, silent)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        stopDragging()

        self.OnDestroy:Fire()

        systems.Focus.Unregister(hitbox)

        systems.Animation.CancelAll(track)
        systems.Animation.CancelAll(fill)
        systems.Animation.CancelAll(knob)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(hitbox)

    updateAppearance(true)

    return component
end

return Slider
