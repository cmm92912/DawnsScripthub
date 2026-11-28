local TextField = {}

function TextField.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "TextField",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local backgroundColor = options.BackgroundColor
        or colors.Surface

    local borderColor = options.BorderColor
        or colors.Border

    local focusColor = options.FocusColor
        or colors.Accent

    local textColor = options.TextColor
        or colors.Text

    local maxLength = options.MaxLength
    local validator = options.Validator

    local readOnly = options.ReadOnly == true
    local focused = false
    local hovered = false

    local function normalize(value)
        value = tostring(value)

        if maxLength then
            local cutoff = utf8.offset(
                value,
                maxLength + 1
            )

            if cutoff then
                value = string.sub(value, 1, cutoff - 1)
            end
        end

        return value
    end

    local initialText = normalize(options.Text or "")

    local instance = renderer.TextBox(parent, {
        Name = options.Name or "DawnTextField",

        Size = options.Size
            or UDim2.fromOffset(
                200,
                dimensions.WidgetHeight
            ),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = backgroundColor,
        BackgroundTransparency =
            options.BackgroundTransparency or 0,

        BorderSizePixel = 0,

        Text = initialText,
        TextColor3 = textColor,
        TextSize = options.TextSize or typography.Normal,

        PlaceholderText = options.Placeholder
            or "Enter text...",

        PlaceholderColor3 = options.PlaceholderColor
            or colors.TextSecondary,

        Font = options.Font or typography.Font,

        TextXAlignment = options.TextXAlignment
            or Enum.TextXAlignment.Left,

        TextYAlignment = options.TextYAlignment
            or Enum.TextYAlignment.Center,

        ClearTextOnFocus =
            options.ClearTextOnFocus == true,

        MultiLine = options.MultiLine == true,
        TextWrapped = options.TextWrapped == true,

        TextEditable = not readOnly
            and options.Enabled ~= false,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    local state = renderer.CreateState(
        initialText,
        function(value)
            return type(value) == "string"
        end
    )

    cleanup:Add(state)

    renderer.Corner(
        instance,
        options.CornerRadius or dimensions.CornerRadius
    )

    local stroke = renderer.Stroke(instance, {
        Color = borderColor,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local padding = options.Padding or dimensions.Padding

    renderer.Padding(instance, {
        PaddingLeft = UDim.new(0, padding),
        PaddingRight = UDim.new(0, padding),
        PaddingTop = UDim.new(0, 2),
        PaddingBottom = UDim.new(0, 2)
    })

    local eventNames = {
        "OnChanged",
        "OnSubmitted",
        "OnValidationFailed",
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

    local function validate(value)
        if not validator then
            return true
        end

        local success, valid, message = pcall(
            validator,
            value
        )

        if not success then
            return false, tostring(valid)
        end

        if valid ~= true then
            return false, message or "Invalid input"
        end

        return true
    end

    local function animate(target, properties, instant)
        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(
                target,
                "TextField"
            )

            renderer.ApplyProperties(target, properties)
        else
            renderer.Animate(target, properties, {
                Channel = "TextField",
                Duration = theme.Animation.Fast
            })
        end
    end

    local function updateAppearance(instant)
        if component:IsDestroyed() then
            return
        end

        local enabled = component:IsEnabled()
        local valid = validate(state:Get())

        local currentBorder = borderColor
        local currentBackground = backgroundColor

        if not enabled then
            currentBorder = colors.Border
        elseif not valid then
            currentBorder = colors.Error
        elseif focused then
            currentBorder = focusColor
        elseif hovered then
            currentBorder = borderColor:Lerp(
                colors.Text,
                0.2
            )
        end

        if hovered and enabled then
            currentBackground = backgroundColor:Lerp(
                colors.SurfaceHover,
                0.5
            )
        end

        animate(instance, {
            BackgroundColor3 = currentBackground,

            TextColor3 = enabled
                and textColor
                or colors.TextDisabled
        }, instant)

        animate(stroke, {
            Color = currentBorder
        }, instant)
    end

    local function synchronize()
        local value = normalize(instance.Text)

        if instance.Text ~= value then
            instance.Text = value
        end

        local previous = state:Get()

        if value ~= previous then
            state:Set(value, true)

            updateAppearance()

            component.OnChanged:Fire(value, previous)
        end
    end

    component:Connect(
        instance:GetPropertyChangedSignal("Text"),
        synchronize
    )

    component:Connect(instance.Focused, function()
        focused = true

        updateAppearance()

        component.OnFocus:Fire()
    end)

    component:Connect(
        instance.FocusLost,
        function(enterPressed, input)
            focused = false

            synchronize()
            updateAppearance()

            component.OnFocusLost:Fire(
                enterPressed,
                input
            )

            if enterPressed then
                component:Submit()
            end
        end
    )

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
                instance:ReleaseFocus()

                hovered = false
                focused = false

                updateAppearance(true)

                component.OnHide:Fire()
            end
        end
    )

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetText()
        return state:Get()
    end

    function component:SetText(value, silent)
        assert(not self:IsDestroyed(), "Text field is destroyed")

        value = normalize(value)

        local previous = state:Get()

        state:Set(value, true)

        instance.Text = value

        updateAppearance()

        if not silent and value ~= previous then
            self.OnChanged:Fire(value, previous)
        end

        return self
    end

    function component:GetValue()
        return self:GetText()
    end

    function component:SetValue(value, silent)
        return self:SetText(value, silent)
    end

    function component:Clear(silent)
        return self:SetText("", silent)
    end

    function component:AppendText(value, silent)
        return self:SetText(
            self:GetText() .. tostring(value),
            silent
        )
    end

    function component:SetPlaceholder(text)
        instance.PlaceholderText = tostring(text)

        return self
    end

    function component:GetPlaceholder()
        return instance.PlaceholderText
    end

    function component:SetMaxLength(length)
        assert(
            length == nil
                or (
                    type(length) == "number"
                    and length >= 0
                    and length % 1 == 0
                ),
            "Expected a nonnegative integer or nil"
        )

        maxLength = length

        self:SetText(self:GetText())

        return self
    end

    function component:GetMaxLength()
        return maxLength
    end

    function component:SetValidator(callback)
        assert(
            callback == nil
                or type(callback) == "function",
            "Expected a function or nil"
        )

        validator = callback

        updateAppearance()

        return self
    end

    function component:Validate()
        return validate(state:Get())
    end

    function component:IsValid()
        local valid = self:Validate()

        return valid
    end

    function component:Submit()
        if not self:IsEnabled() then
            return false, "Text field is disabled"
        end

        local valid, message = self:Validate()

        if not valid then
            self.OnValidationFailed:Fire(
                state:Get(),
                message
            )

            return false, message
        end

        self.OnSubmitted:Fire(state:Get())

        return true
    end

    function component:Focus()
        if not self:IsEnabled()
            or readOnly
            or not instance.Visible then

            return false
        end

        instance:CaptureFocus()

        return true
    end

    function component:Blur()
        instance:ReleaseFocus()

        return self
    end

    function component:IsFocused()
        return instance:IsFocused()
    end

    function component:SetReadOnly(enabled)
        readOnly = enabled == true

        instance.TextEditable = not readOnly
            and self:IsEnabled()

        if readOnly then
            instance:ReleaseFocus()
        end

        return self
    end

    function component:IsReadOnly()
        return readOnly
    end

    function component:SetMultiLine(enabled)
        instance.MultiLine = enabled == true

        return self
    end

    function component:SetTextColor(color)
        textColor = color

        updateAppearance()

        return self
    end

    function component:SetBackgroundColor(color)
        backgroundColor = color

        updateAppearance()

        return self
    end

    function component:SetBorderColor(color)
        borderColor = color

        updateAppearance()

        return self
    end

    function component:SetFocusColor(color)
        focusColor = color

        updateAppearance()

        return self
    end

    function component:Enable()
        baseEnable(self)

        instance.TextEditable = not readOnly

        updateAppearance()

        return self
    end

    function component:Disable()
        baseDisable(self)

        instance.TextEditable = false

        instance:ReleaseFocus()

        hovered = false
        focused = false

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

        self:SetText(initialText, silent)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        instance:ReleaseFocus()

        self.OnDestroy:Fire()

        systems.Focus.Unregister(self)

        systems.Animation.CancelAll(instance)
        systems.Animation.CancelAll(stroke)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(component)

    updateAppearance(true)

    return component
end

return TextField
