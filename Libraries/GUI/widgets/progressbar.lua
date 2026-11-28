local ProgressBar = {}

function ProgressBar.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "ProgressBar",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local minimum = options.Min or 0
    local maximum = options.Max or 100

    local function isFinite(value)
        return type(value) == "number"
            and value == value
            and math.abs(value) < math.huge
    end

    assert(
        isFinite(minimum)
            and isFinite(maximum)
            and maximum > minimum,
        "Invalid progress range"
    )

    local initialValue = math.clamp(
        options.Value or minimum,
        minimum,
        maximum
    )

    local fillColor = options.FillColor
        or colors.Accent

    local trackColor = options.TrackColor
        or colors.Border

    local textColor = options.TextColor
        or colors.Text

    local direction = options.Direction
        or "LeftToRight"

    local indeterminate = options.Indeterminate == true
    local formatter = options.Formatter

    local showValue = options.ShowValue ~= false
    local showPercentage = options.ShowPercentage ~= false

    local animationDuration = options.AnimationDuration
        or theme.Animation.Normal

    local indeterminateDuration =
        options.IndeterminateDuration or 1.2

    local segmentSize = math.clamp(
        options.SegmentSize or 0.3,
        0.05,
        1
    )

    local validDirections = {
        LeftToRight = true,
        RightToLeft = true,
        BottomToTop = true,
        TopToBottom = true
    }

    assert(
        validDirections[direction],
        "Invalid fill direction"
    )

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnProgressBar",

        Size = options.Size
            or UDim2.fromOffset(220, 24),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = trackColor,

        BackgroundTransparency =
            options.BackgroundTransparency or 0,

        BorderSizePixel = 0,
        ClipsDescendants = true,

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
            return isFinite(value)
                and value >= minimum
                and value <= maximum
        end
    )

    cleanup:Add(state)

    local radius = options.CornerRadius

    if radius == nil then
        radius = dimensions.CornerRadius
    end

    if radius ~= false then
        renderer.Corner(instance, radius)
    end

    local stroke = renderer.Stroke(instance, {
        Color = options.BorderColor or colors.Border,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local fill = renderer.Box(instance, {
        Name = "Fill",

        Size = UDim2.fromScale(0, 1),

        BackgroundColor3 = fillColor,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 1
    })

    if radius ~= false then
        renderer.Corner(fill, radius)
    end

    local label = renderer.Text(instance, {
        Name = "Value",

        Size = UDim2.fromScale(1, 1),

        BackgroundTransparency = 1,

        Text = "",
        TextColor3 = textColor,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,

        TextStrokeTransparency =
            options.TextStrokeTransparency or 0.8,

        Visible = showValue,

        ZIndex = instance.ZIndex + 2
    })

    local eventNames = {
        "OnChanged",
        "OnCompleted",
        "OnEmptied",
        "OnModeChanged",
        "OnRangeChanged",
        "OnHoverEnter",
        "OnHoverExit",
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

    local function getPercentage()
        return math.clamp(
            (state:Get() - minimum)
                / (maximum - minimum),
            0,
            1
        )
    end

    local function formatValue()
        local value = state:Get()
        local percentage = getPercentage()

        if indeterminate then
            return options.IndeterminateText
                or "Loading..."
        end

        if formatter then
            return tostring(formatter(
                value,
                minimum,
                maximum,
                percentage
            ))
        end

        if showPercentage then
            return tostring(
                math.round(percentage * 100)
            ) .. "%"
        end

        return string.format(
            "%.10g / %.10g",
            value,
            maximum
        )
    end

    local function getFillGeometry(percentage)
        if direction == "LeftToRight" then
            return {
                AnchorPoint = Vector2.new(0, 0),
                Position = UDim2.fromScale(0, 0),
                Size = UDim2.fromScale(percentage, 1)
            }

        elseif direction == "RightToLeft" then
            return {
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(1, 0),
                Size = UDim2.fromScale(percentage, 1)
            }

        elseif direction == "BottomToTop" then
            return {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.fromScale(1, percentage)
            }

        else
            return {
                AnchorPoint = Vector2.new(0, 0),
                Position = UDim2.fromScale(0, 0),
                Size = UDim2.fromScale(1, percentage)
            }
        end
    end

    local function stopAnimations()
        systems.Animation.Cancel(
            fill,
            "ProgressBar"
        )

        systems.Animation.Cancel(
            fill,
            "Indeterminate"
        )
    end

    local function startIndeterminate()
        stopAnimations()

        fill.AnchorPoint = Vector2.zero

        local startPosition
        local endPosition

        if direction == "LeftToRight" then
            fill.Size = UDim2.fromScale(segmentSize, 1)

            startPosition = UDim2.fromScale(
                -segmentSize,
                0
            )

            endPosition = UDim2.fromScale(1, 0)

        elseif direction == "RightToLeft" then
            fill.Size = UDim2.fromScale(segmentSize, 1)

            startPosition = UDim2.fromScale(1, 0)

            endPosition = UDim2.fromScale(
                -segmentSize,
                0
            )

        elseif direction == "BottomToTop" then
            fill.Size = UDim2.fromScale(1, segmentSize)

            startPosition = UDim2.fromScale(0, 1)

            endPosition = UDim2.fromScale(
                0,
                -segmentSize
            )

        else
            fill.Size = UDim2.fromScale(1, segmentSize)

            startPosition = UDim2.fromScale(
                0,
                -segmentSize
            )

            endPosition = UDim2.fromScale(0, 1)
        end

        fill.Position = startPosition

        if not component:IsEnabled()
            or not instance.Visible
            or not theme.Animation.Enabled
            or not systems.Animation.IsEnabled() then

            if direction == "LeftToRight"
                or direction == "RightToLeft" then

                fill.Position = UDim2.fromScale(
                    (1 - segmentSize) / 2,
                    0
                )
            else
                fill.Position = UDim2.fromScale(
                    0,
                    (1 - segmentSize) / 2
                )
            end

            return
        end

        renderer.Animate(fill, {
            Position = endPosition
        }, {
            Channel = "Indeterminate",

            Duration = indeterminateDuration,

            EasingStyle = Enum.EasingStyle.Linear,
            EasingDirection = Enum.EasingDirection.InOut,

            RepeatCount = -1,
            Reverses = false
        })
    end

    local function updateAppearance(instant)
        if component:IsDestroyed()
            or component._destroying then

            return
        end

        local enabled = component:IsEnabled()

        instance.BackgroundColor3 = trackColor

        fill.BackgroundColor3 = fillColor

        fill.BackgroundTransparency =
            enabled and 0 or 0.4

        label.TextColor3 = enabled
            and textColor
            or colors.TextDisabled

        label.Visible = showValue
        label.Text = formatValue()

        if indeterminate then
            if not systems.Animation.IsPlaying(
                fill,
                "Indeterminate"
            ) then
                startIndeterminate()
            end

            return
        end

        systems.Animation.Cancel(
            fill,
            "Indeterminate"
        )

        local geometry = getFillGeometry(
            getPercentage()
        )

        fill.AnchorPoint = geometry.AnchorPoint
        fill.Position = geometry.Position

        if instant
            or not enabled
            or not instance.Visible
            or not theme.Animation.Enabled then

            systems.Animation.Cancel(
                fill,
                "ProgressBar"
            )

            fill.Size = geometry.Size
        else
            renderer.Animate(fill, {
                Size = geometry.Size
            }, {
                Channel = "ProgressBar",
                Duration = animationDuration
            })
        end
    end

    local function emitChanges(
        value,
        previous,
        wasComplete,
        wasEmpty,
        silent
    )
        if silent then
            return
        end

        if value ~= previous then
            component.OnChanged:Fire(
                value,
                previous,
                getPercentage()
            )
        end

        if not wasComplete and value >= maximum then
            component.OnCompleted:Fire(value)
        end

        if not wasEmpty and value <= minimum then
            component.OnEmptied:Fire(value)
        end
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetValue()
        return state:Get()
    end

    function component:SetValue(value, silent, instant)
        assert(
            isFinite(value),
            "Expected a finite numeric value"
        )

        local previous = state:Get()

        local wasComplete = previous >= maximum
        local wasEmpty = previous <= minimum

        value = math.clamp(value, minimum, maximum)

        local success, message = state:Set(value, true)

        if not success then
            return false, message
        end

        updateAppearance(instant)

        emitChanges(
            value,
            previous,
            wasComplete,
            wasEmpty,
            silent
        )

        return true
    end

    function component:Increment(amount, silent, instant)
        return self:SetValue(
            state:Get() + (amount or 1),
            silent,
            instant
        )
    end

    function component:Decrement(amount, silent, instant)
        return self:SetValue(
            state:Get() - (amount or 1),
            silent,
            instant
        )
    end

    function component:GetPercentage()
        return getPercentage()
    end

    function component:SetPercentage(
        percentage,
        silent,
        instant
    )
        assert(
            isFinite(percentage),
            "Expected a finite percentage"
        )

        return self:SetValue(
            minimum
                + math.clamp(percentage, 0, 1)
                * (maximum - minimum),
            silent,
            instant
        )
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

    function component:SetRange(
        newMin,
        newMax,
        silent
    )
        assert(
            isFinite(newMin)
                and isFinite(newMax)
                and newMax > newMin,
            "Invalid progress range"
        )

        local previousMin = minimum
        local previousMax = maximum
        local previousValue = state:Get()

        local wasComplete = previousValue >= maximum
        local wasEmpty = previousValue <= minimum

        minimum = newMin
        maximum = newMax

        local value = math.clamp(
            previousValue,
            minimum,
            maximum
        )

        state:SetDefault(math.clamp(
            initialValue,
            minimum,
            maximum
        ))

        state:Set(value, true)

        updateAppearance()

        if not silent then
            self.OnRangeChanged:Fire(
                minimum,
                maximum,
                previousMin,
                previousMax
            )
        end

        emitChanges(
            value,
            previousValue,
            wasComplete,
            wasEmpty,
            silent
        )

        return self
    end

    function component:SetMin(value, silent)
        return self:SetRange(
            value,
            maximum,
            silent
        )
    end

    function component:SetMax(value, silent)
        return self:SetRange(
            minimum,
            value,
            silent
        )
    end

    function component:Complete(silent, instant)
        return self:SetValue(
            maximum,
            silent,
            instant
        )
    end

    function component:Empty(silent, instant)
        return self:SetValue(
            minimum,
            silent,
            instant
        )
    end

    function component:IsComplete()
        return state:Get() >= maximum
    end

    function component:IsEmpty()
        return state:Get() <= minimum
    end

    function component:SetIndeterminate(enabled, silent)
        enabled = enabled == true

        if indeterminate == enabled then
            return self
        end

        indeterminate = enabled

        stopAnimations()

        updateAppearance(true)

        if not silent then
            self.OnModeChanged:Fire(indeterminate)
        end

        return self
    end

    function component:IsIndeterminate()
        return indeterminate
    end

    function component:SetDirection(newDirection)
        assert(
            validDirections[newDirection],
            "Invalid fill direction"
        )

        direction = newDirection

        stopAnimations()

        updateAppearance(true)

        return self
    end

    function component:GetDirection()
        return direction
    end

    function component:SetShowValue(enabled)
        showValue = enabled == true

        updateAppearance(true)

        return self
    end

    function component:SetShowPercentage(enabled)
        showPercentage = enabled == true

        updateAppearance(true)

        return self
    end

    function component:SetFormatter(callback)
        assert(
            callback == nil
                or type(callback) == "function",
            "Expected a formatter function or nil"
        )

        formatter = callback

        updateAppearance(true)

        return self
    end

    function component:SetFillColor(color)
        fillColor = color

        updateAppearance(true)

        return self
    end

    function component:SetTrackColor(color)
        trackColor = color

        updateAppearance(true)

        return self
    end

    function component:SetTextColor(color)
        textColor = color

        updateAppearance(true)

        return self
    end

    function component:SetBorderColor(color)
        stroke.Color = color

        return self
    end

    function component:SetBorderThickness(thickness)
        stroke.Thickness = thickness

        return self
    end

    function component:SetAnimationDuration(duration)
        assert(
            isFinite(duration) and duration >= 0,
            "Invalid animation duration"
        )

        animationDuration = duration

        return self
    end

    function component:SetIndeterminateDuration(duration)
        assert(
            isFinite(duration) and duration > 0,
            "Invalid indeterminate duration"
        )

        indeterminateDuration = duration

        if indeterminate then
            startIndeterminate()
        end

        return self
    end

    function component:SetSegmentSize(size)
        assert(
            isFinite(size) and size > 0 and size <= 1,
            "Invalid segment size"
        )

        segmentSize = size

        if indeterminate then
            startIndeterminate()
        end

        return self
    end

    function component:Enable()
        baseEnable(self)

        updateAppearance(true)

        return self
    end

    function component:Disable()
        baseDisable(self)

        stopAnimations()

        updateAppearance(true)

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

        self:SetIndeterminate(
            options.Indeterminate == true,
            silent
        )

        self:SetValue(
            initialValue,
            silent,
            true
        )

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        self.OnDestroy:Fire()

        stopAnimations()

        self:DisconnectAll()

        cleanup:Destroy()

        baseDestroy(self)
    end

    component:Connect(instance.MouseEnter, function()
        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(instance.MouseLeave, function()
        if component:IsEnabled() then
            component.OnHoverExit:Fire()
        end
    end)

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                updateAppearance(true)

                component.OnShow:Fire()
            else
                stopAnimations()

                component.OnHide:Fire()
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    updateAppearance(true)

    return component
end

return ProgressBar
