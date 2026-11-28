local NumberField = {}

function NumberField.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "NumberField",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local minimum = options.Min or -math.huge
    local maximum = options.Max or math.huge

    local step = options.Step or 1
    local precision = options.Precision or 2

    local readOnly = options.ReadOnly == true
    local showButtons = options.ShowButtons ~= false

    local validator = options.Validator

    local focused = false
    local hovered = false
    local synchronizing = false

    local function isFinite(value)
        return type(value) == "number"
            and value == value
            and math.abs(value) < math.huge
    end

    assert(
        type(minimum) == "number"
            and type(maximum) == "number"
            and minimum <= maximum
            and minimum < math.huge
            and maximum > -math.huge,
        "Invalid numeric range"
    )

    assert(
        isFinite(step) and step > 0,
        "Step must be a positive number"
    )

    assert(
        isFinite(precision)
            and precision >= 0
            and precision <= 10
            and precision % 1 == 0,
        "Precision must be an integer from 0 to 10"
    )

    local function normalize(value)
        if not isFinite(value) then
            return nil, "Expected a finite number"
        end

        value = math.clamp(value, minimum, maximum)

        if options.SnapToStep then
            local origin = isFinite(minimum)
                and minimum
                or 0

            value = origin
                + math.round((value - origin) / step)
                * step
        end

        local multiplier = 10 ^ precision

        if math.abs(value) < math.huge / multiplier then
            value = math.round(value * multiplier)
                / multiplier
        end

        value = math.clamp(value, minimum, maximum)

        if value == 0 then
            value = 0
        end

        return value
    end

    local initialValue = normalize(options.Value or 0)

    assert(initialValue ~= nil, "Invalid initial value")

    local function validate(value)
        if not isFinite(value)
            or value < minimum
            or value > maximum then

            return false
        end

        if validator then
            local success, result = pcall(
                validator,
                value
            )

            return success and result == true
        end

        return true
    end

    assert(
        validate(initialValue),
        "Initial value failed validation"
    )

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnNumberField",

        Size = options.Size
            or UDim2.fromOffset(
                200,
                dimensions.WidgetHeight
            ),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = options.BackgroundColor
            or colors.Surface,

        BackgroundTransparency =
            options.BackgroundTransparency or 0,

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
        validate
    )

    cleanup:Add(state)

    if options.CornerRadius ~= false then
        renderer.Corner(
            instance,
            options.CornerRadius
                or dimensions.CornerRadius
        )
    end

    local borderColor = options.BorderColor
        or colors.Border

    local focusColor = options.FocusColor
        or colors.Accent

    local invalidColor = options.InvalidColor
        or colors.Error

    local stroke = renderer.Stroke(instance, {
        Color = borderColor,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local buttonWidth = options.ButtonWidth or 28
    local padding = options.Padding or 6

    local textColor = options.TextColor or colors.Text

    local textBox = renderer.TextBox(instance, {
        Name = "Input",

        Position = UDim2.fromOffset(
            buttonWidth + padding,
            0
        ),

        Size = UDim2.new(
            1, -(buttonWidth + padding) * 2,
            1, 0
        ),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Text = "",
        TextColor3 = textColor,

        TextSize = options.TextSize
            or typography.Normal,

        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Center,

        ClearTextOnFocus =
            options.ClearTextOnFocus == true,

        MultiLine = false,

        TextEditable = not readOnly
            and options.Enabled ~= false,

        ZIndex = instance.ZIndex + 1
    })

    local decrementButton = renderer.TextButton(instance, {
        Name = "Decrement",

        Position = UDim2.fromOffset(3, 3),

        Size = UDim2.new(
            0, buttonWidth,
            1, -6
        ),

        BackgroundColor3 = colors.Background,
        BorderSizePixel = 0,

        Text = "−",
        TextColor3 = colors.Text,
        TextSize = 18,
        Font = Enum.Font.GothamBold,

        AutoButtonColor = false,

        ZIndex = instance.ZIndex + 1
    })

    renderer.Corner(decrementButton, 4)

    local incrementButton = renderer.TextButton(instance, {
        Name = "Increment",

        Position = UDim2.new(1, -3, 0, 3),
        AnchorPoint = Vector2.new(1, 0),

        Size = UDim2.new(
            0, buttonWidth,
            1, -6
        ),

        BackgroundColor3 = colors.Background,
        BorderSizePixel = 0,

        Text = "+",
        TextColor3 = colors.Text,
        TextSize = 18,
        Font = Enum.Font.GothamBold,

        AutoButtonColor = false,

        ZIndex = instance.ZIndex + 1
    })

    renderer.Corner(incrementButton, 4)

    local eventNames = {
        "OnChanged",
        "OnSubmitted",
        "OnIncremented",
        "OnDecremented",
        "OnValidationFailed",
        "OnRangeChanged",
        "OnFocus",
        "OnFocusLost",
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

    local function formatValue(value)
        local text = string.format(
            "%." .. precision .. "f",
            value
        )

        if options.TrimZeros ~= false
            and precision > 0 then

            text = text:gsub("0+$", "")
            text = text:gsub("%.$", "")
        end

        return text
    end

    local function parseText(text)
        text = text:match("^%s*(.-)%s*$")

        if text == "" then
            return nil, "Value cannot be empty"
        end

        if not options.AllowScientificNotation then
            if not text:match("^[%+%-]?%d*%.?%d+$")
                and not text:match("^[%+%-]?%d+%.$") then

                return nil, "Invalid numeric input"
            end
        end

        local value = tonumber(text)

        if not isFinite(value) then
            return nil, "Invalid numeric input"
        end

        if options.ClampInput == false
            and (value < minimum or value > maximum) then

            return nil, "Value is outside the allowed range"
        end

        local normalized, message = normalize(value)

        if normalized == nil then
            return nil, message
        end

        if not validate(normalized) then
            return nil, "Value failed validation"
        end

        return normalized
    end

    local function synchronizeText()
        synchronizing = true

        textBox.Text = formatValue(state:Get())

        synchronizing = false
    end

    local function canEdit()
        return component:IsEnabled()
            and not readOnly
    end

    local function updateLayout()
        decrementButton.Visible = showButtons
        incrementButton.Visible = showButtons

        local inset = showButtons
            and buttonWidth + padding
            or padding

        textBox.Position = UDim2.fromOffset(
            inset,
            0
        )

        textBox.Size = UDim2.new(
            1, -inset * 2,
            1, 0
        )
    end

    local function updateAppearance(instant)
        if component:IsDestroyed()
            or component._destroying then

            return
        end

        local enabled = component:IsEnabled()
        local editable = canEdit()

        local value = state:Get()

        textBox.TextEditable = editable

        textBox.TextColor3 = enabled
            and textColor
            or colors.TextDisabled

        local canDecrement = editable
            and showButtons
            and value > minimum

        local canIncrement = editable
            and showButtons
            and value < maximum

        decrementButton.Interactable = canDecrement
        incrementButton.Interactable = canIncrement

        decrementButton.TextColor3 = canDecrement
            and colors.Text
            or colors.TextDisabled

        incrementButton.TextColor3 = canIncrement
            and colors.Text
            or colors.TextDisabled

        local color = borderColor

        if focused then
            local parsed = parseText(textBox.Text)

            color = parsed ~= nil
                and focusColor
                or invalidColor

        elseif hovered and enabled then
            color = borderColor:Lerp(
                colors.TextSecondary,
                0.25
            )
        end

        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(
                stroke,
                "NumberField"
            )

            stroke.Color = color
        else
            renderer.Animate(stroke, {
                Color = color
            }, {
                Channel = "NumberField",
                Duration = theme.Animation.Fast
            })
        end
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetValue()
        return state:Get()
    end

    function component:SetValue(value, silent)
        local normalized, message = normalize(value)

        if normalized == nil then
            return false, message
        end

        if not validate(normalized) then
            return false, "Value failed validation"
        end

        local previous = state:Get()

        local success, stateMessage = state:Set(
            normalized,
            true
        )

        if not success then
            return false, stateMessage
        end

        synchronizeText()

        updateAppearance()

        if not silent and normalized ~= previous then
            self.OnChanged:Fire(
                normalized,
                previous
            )
        end

        return true
    end

    function component:GetText()
        return textBox.Text
    end

    function component:SetText(text, silent)
        local value, message = parseText(
            tostring(text)
        )

        if value == nil then
            return false, message
        end

        return self:SetValue(value, silent)
    end

    function component:Validate()
        local value, message = parseText(
            textBox.Text
        )

        return value ~= nil, message
    end

    function component:IsValid()
        local valid = self:Validate()

        return valid
    end

    function component:Commit(silent)
        local rawText = textBox.Text

        local value, message = parseText(rawText)

        if value == nil then
            synchronizeText()

            updateAppearance()

            if not silent then
                self.OnValidationFailed:Fire(
                    rawText,
                    message
                )
            end

            return false, message
        end

        return self:SetValue(value, silent)
    end

    function component:Submit(silent)
        local success, message = self:Commit(silent)

        if success and not silent then
            self.OnSubmitted:Fire(state:Get())
        end

        return success, message
    end

    function component:Increment(amount, silent)
        amount = amount or step

        assert(
            isFinite(amount) and amount >= 0,
            "Invalid increment amount"
        )

        local previous = state:Get()

        local success, message = self:SetValue(
            previous + amount,
            silent
        )

        if success
            and not silent
            and state:Get() ~= previous then

            self.OnIncremented:Fire(
                state:Get(),
                previous
            )
        end

        return success, message
    end

    function component:Decrement(amount, silent)
        amount = amount or step

        assert(
            isFinite(amount) and amount >= 0,
            "Invalid decrement amount"
        )

        local previous = state:Get()

        local success, message = self:SetValue(
            previous - amount,
            silent
        )

        if success
            and not silent
            and state:Get() ~= previous then

            self.OnDecremented:Fire(
                state:Get(),
                previous
            )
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

    function component:SetRange(newMin, newMax, silent)
        assert(
            type(newMin) == "number"
                and type(newMax) == "number"
                and newMin <= newMax
                and newMin < math.huge
                and newMax > -math.huge,
            "Invalid numeric range"
        )

        local previousMin = minimum
        local previousMax = maximum
        local previousValue = state:Get()

        minimum = newMin
        maximum = newMax

        local normalized = normalize(previousValue)

        if normalized == nil
            or not validate(normalized) then

            minimum = previousMin
            maximum = previousMax

            return false, "Range failed validation"
        end

        local success, message = self:SetValue(
            normalized,
            silent
        )

        if not success then
            minimum = previousMin
            maximum = previousMax

            return false, message
        end

        local default = normalize(initialValue)

        if default ~= nil and validate(default) then
            state:SetDefault(default)
        else
            state:SetDefault(state:Get())
        end

        if not silent then
            self.OnRangeChanged:Fire(
                minimum,
                maximum,
                previousMin,
                previousMax
            )
        end

        return true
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

    function component:GetStep()
        return step
    end

    function component:SetStep(value, silent)
        assert(
            isFinite(value) and value > 0,
            "Invalid step size"
        )

        local previous = step

        step = value

        local success, message = self:SetValue(
            state:Get(),
            silent
        )

        if not success then
            step = previous
        end

        return success, message
    end

    function component:GetPrecision()
        return precision
    end

    function component:SetPrecision(value, silent)
        assert(
            isFinite(value)
                and value >= 0
                and value <= 10
                and value % 1 == 0,
            "Invalid decimal precision"
        )

        local previous = precision

        precision = value

        local success, message = self:SetValue(
            state:Get(),
            silent
        )

        if not success then
            precision = previous

            synchronizeText()
        end

        return success, message
    end

    function component:SetValidator(callback)
        assert(
            callback == nil
                or type(callback) == "function",
            "Expected a validator function or nil"
        )

        local previous = validator

        validator = callback

        if not validate(state:Get()) then
            validator = previous

            return false, "Current value failed validation"
        end

        updateAppearance()

        return true
    end

    function component:SetReadOnly(enabled)
        readOnly = enabled == true

        if readOnly and textBox:IsFocused() then
            synchronizeText()

            textBox:ReleaseFocus()
        end

        updateAppearance(true)

        return self
    end

    function component:IsReadOnly()
        return readOnly
    end

    function component:SetShowButtons(enabled)
        showButtons = enabled == true

        updateLayout()
        updateAppearance(true)

        return self
    end

    function component:AreButtonsVisible()
        return showButtons
    end

    function component:Focus()
        if canEdit() then
            textBox:CaptureFocus()
        end

        return self
    end

    function component:Blur()
        textBox:ReleaseFocus()

        return self
    end

    function component:IsFocused()
        return textBox:IsFocused()
    end

    function component:SetTextColor(color)
        textColor = color

        updateAppearance(true)

        return self
    end

    function component:SetBorderColor(color)
        borderColor = color

        updateAppearance(true)

        return self
    end

    function component:SetFocusColor(color)
        focusColor = color

        updateAppearance(true)

        return self
    end

    function component:SetInvalidColor(color)
        invalidColor = color

        updateAppearance(true)

        return self
    end

    function component:Enable()
        baseEnable(self)

        updateAppearance(true)

        return self
    end

    function component:Disable()
        baseDisable(self)

        hovered = false

        if textBox:IsFocused() then
            synchronizeText()

            textBox:ReleaseFocus()
        end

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

        local success = self:SetValue(
            initialValue,
            silent
        )

        if not success then
            self:SetValue(
                state:GetDefault(),
                silent
            )
        end

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        self.OnDestroy:Fire()

        systems.Focus.Unregister(textBox)
        systems.Focus.Unregister(decrementButton)
        systems.Focus.Unregister(incrementButton)

        systems.Animation.CancelAll(stroke)

        self:DisconnectAll()

        cleanup:Destroy()

        baseDestroy(self)
    end

    component:Connect(textBox.Focused, function()
        focused = true

        updateAppearance()

        component.OnFocus:Fire()
    end)

    component:Connect(textBox.FocusLost, function(enterPressed)
        focused = false

        if canEdit() then
            if enterPressed then
                component:Submit()
            else
                component:Commit()
            end
        else
            synchronizeText()
        end

        updateAppearance()

        component.OnFocusLost:Fire(enterPressed)
    end)

    component:Connect(
        textBox:GetPropertyChangedSignal("Text"),
        function()
            if synchronizing then
                return
            end

            updateAppearance(true)
        end
    )

    component:Connect(textBox.InputBegan, function(input)
        if not canEdit() or not focused then
            return
        end

        if input.KeyCode == Enum.KeyCode.Up then
            component:Commit()

            component:Increment()

        elseif input.KeyCode == Enum.KeyCode.Down then
            component:Commit()

            component:Decrement()

        elseif input.KeyCode == Enum.KeyCode.Escape then
            synchronizeText()

            textBox:ReleaseFocus()
        end
    end)

    component:Connect(
        decrementButton.Activated,
        function()
            if not canEdit() then
                return
            end

            component:Commit()

            component:Decrement()
        end
    )

    component:Connect(
        incrementButton.Activated,
        function()
            if not canEdit() then
                return
            end

            component:Commit()

            component:Increment()
        end
    )

    local function bindButtonHover(button)
        component:Connect(button.MouseEnter, function()
            if button.Interactable then
                button.BackgroundColor3 =
                    colors.SurfaceHover
            end
        end)

        component:Connect(button.MouseLeave, function()
            button.BackgroundColor3 =
                colors.Background
        end)
    end

    bindButtonHover(decrementButton)
    bindButtonHover(incrementButton)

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

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component.OnShow:Fire()
            else
                if textBox:IsFocused() then
                    textBox:ReleaseFocus()
                end

                component.OnHide:Fire()
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(textBox)
    systems.Focus.Register(decrementButton)
    systems.Focus.Register(incrementButton)

    synchronizeText()

    updateLayout()
    updateAppearance(true)

    return component
end

return NumberField
