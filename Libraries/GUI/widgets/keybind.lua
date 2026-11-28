local UserInputService = game:GetService("UserInputService")

local Keybind = {}

local activeCapture = nil

function Keybind.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Keybind",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local allowKeyboard = options.AllowKeyboard ~= false
    local allowMouse = options.AllowMouse ~= false
    local allowGamepad = options.AllowGamepad ~= false
    local allowModifiers = options.AllowModifiers ~= false
    local allowClear = options.AllowClear ~= false

    local allowModifierOnly =
        options.AllowModifierOnly == true

    local captureTimeout = options.CaptureTimeout or 0

    local cancelKey = options.CancelKey
        or Enum.KeyCode.Escape

    local clearKey = options.ClearKey
        or Enum.KeyCode.Backspace

    local validator = options.Validator
    local formatter = options.Formatter

    local capturing = false
    local hovered = false
    local focused = false

    local captureGeneration = 0
    local captureConnection = nil

    local modifierKeys = {
        [Enum.KeyCode.LeftControl] = "Control",
        [Enum.KeyCode.RightControl] = "Control",
        [Enum.KeyCode.LeftShift] = "Shift",
        [Enum.KeyCode.RightShift] = "Shift",
        [Enum.KeyCode.LeftAlt] = "Alt",
        [Enum.KeyCode.RightAlt] = "Alt"
    }

    local mouseInputs = {
        [Enum.UserInputType.MouseButton1] = true,
        [Enum.UserInputType.MouseButton2] = true,
        [Enum.UserInputType.MouseButton3] = true
    }

    local gamepadInputs = {}

    for _, inputType in ipairs(
        Enum.UserInputType:GetEnumItems()
    ) do
        if inputType.Name:match("^Gamepad%d+$") then
            gamepadInputs[inputType] = true
        end
    end

    local function copyBinding(binding)
        if not binding then
            return nil
        end

        return {
            Key = binding.Key,

            Control = binding.Control == true,
            Shift = binding.Shift == true,
            Alt = binding.Alt == true
        }
    end

    local function normalize(binding)
        if binding == nil then
            return nil
        end

        if typeof(binding) == "EnumItem" then
            binding = {
                Key = binding
            }
        end

        if type(binding) ~= "table"
            or typeof(binding.Key) ~= "EnumItem" then

            return nil, "Invalid binding"
        end

        local key = binding.Key

        if key.EnumType == Enum.KeyCode then
            if key == Enum.KeyCode.Unknown then
                return nil, "Unknown key"
            end

        elseif key.EnumType == Enum.UserInputType then
            if not mouseInputs[key] then
                return nil, "Unsupported input type"
            end

        else
            return nil, "Unsupported key enumeration"
        end

        local normalized = copyBinding(binding)

        if not allowModifiers then
            normalized.Control = false
            normalized.Shift = false
            normalized.Alt = false
        end

        local modifier = modifierKeys[key]

        if modifier then
            normalized[modifier] = false
        end

        return normalized
    end

    local function bindingsEqual(first, second)
        if first == nil or second == nil then
            return first == second
        end

        return first.Key == second.Key
            and first.Control == second.Control
            and first.Shift == second.Shift
            and first.Alt == second.Alt
    end

    local function validate(binding)
        if binding == nil then
            return allowClear, "Empty binding is not allowed"
        end

        local key = binding.Key

        if key.EnumType == Enum.UserInputType then
            if not allowMouse then
                return false, "Mouse bindings are disabled"
            end

        elseif key.EnumType == Enum.KeyCode then
            local isGamepadKey =
                key.Name:match("^Button") ~= nil
                or key.Name:match("^DPad") ~= nil
                or key.Name:match("^Thumbstick") ~= nil

            if isGamepadKey then
                if not allowGamepad then
                    return false, "Gamepad bindings are disabled"
                end
            elseif not allowKeyboard then
                return false, "Keyboard bindings are disabled"
            end
        end

        if modifierKeys[key]
            and not allowModifierOnly then

            return false, "Modifier-only bindings are disabled"
        end

        if options.BlockedKeys then
            if table.find(options.BlockedKeys, key) then
                return false, "This key is blocked"
            end
        end

        if validator then
            local success, result, message = pcall(
                validator,
                copyBinding(binding)
            )

            if not success then
                return false, tostring(result)
            end

            if result ~= true then
                return false, message
                    or "Binding failed validation"
            end
        end

        return true
    end

    local initialBinding, initialError = normalize(
        options.Value
    )

    assert(not initialError, initialError)

    if initialBinding then
        local valid, message = validate(initialBinding)

        assert(valid, message)
    end

    local binding = copyBinding(initialBinding)

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnKeybind",

        Size = options.Size
            or UDim2.fromOffset(
                240,
                dimensions.WidgetHeight
            ),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = options.BackgroundColor
            or colors.Background,

        BackgroundTransparency =
            options.BackgroundTransparency or 1,

        BorderSizePixel = 0,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    local bindingWidth = options.BindingWidth or 110

    local textColor = options.TextColor
        or colors.Text

    local buttonColor = options.ButtonColor
        or colors.Surface

    local captureColor = options.CaptureColor
        or colors.Accent

    local borderColor = options.BorderColor
        or colors.Border

    local label = renderer.Text(instance, {
        Name = "Label",

        Size = UDim2.new(
            1, -(bindingWidth + 8),
            1, 0
        ),

        BackgroundTransparency = 1,

        Text = options.Text or "Keybind",
        TextColor3 = textColor,

        TextSize = options.TextSize
            or typography.Normal,

        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,

        ZIndex = instance.ZIndex + 1
    })

    local button = renderer.TextButton(instance, {
        Name = "Binding",

        Position = UDim2.fromScale(1, 0),
        AnchorPoint = Vector2.new(1, 0),

        Size = UDim2.new(
            0, bindingWidth,
            1, 0
        ),

        BackgroundColor3 = buttonColor,

        BorderSizePixel = 0,

        Text = "",
        TextColor3 = colors.Text,

        TextSize = options.BindingTextSize
            or typography.Normal,

        Font = options.Font or typography.Font,

        TextTruncate = Enum.TextTruncate.AtEnd,

        AutoButtonColor = false,

        ZIndex = instance.ZIndex + 1
    })

    if options.CornerRadius ~= false then
        renderer.Corner(
            button,
            options.CornerRadius
                or dimensions.CornerRadius
        )
    end

    local stroke = renderer.Stroke(button, {
        Color = borderColor,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local eventNames = {
        "OnClick",
        "OnRightClick",
        "OnChanged",
        "OnCaptureStarted",
        "OnCaptureEnded",
        "OnCaptureCancelled",
        "OnCaptureTimeout",
        "OnValidationFailed",
        "OnCleared",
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

    local function formatBinding(value)
        if not value then
            return options.EmptyText or "None"
        end

        if formatter then
            local success, result = pcall(
                formatter,
                copyBinding(value)
            )

            if success and result ~= nil then
                return tostring(result)
            end
        end

        local parts = {}

        if value.Control then
            table.insert(parts, "Ctrl")
        end

        if value.Shift then
            table.insert(parts, "Shift")
        end

        if value.Alt then
            table.insert(parts, "Alt")
        end

        local keyName = systems.Input.GetDisplayName(
            value.Key
        )

        table.insert(
            parts,
            keyName or value.Key.Name
        )

        return table.concat(parts, " + ")
    end

    local function updateAppearance(instant)
        if component:IsDestroyed()
            or component._destroying then

            return
        end

        local enabled = component:IsEnabled()

        local background = buttonColor
        local border = borderColor

        if capturing then
            background = captureColor
            border = captureColor

        elseif hovered and enabled then
            background = colors.SurfaceHover

        elseif focused and enabled then
            border = colors.Accent
        end

        button.Text = capturing
            and (options.CaptureText or "Press a key...")
            or formatBinding(binding)

        button.Interactable = enabled

        button.TextColor3 = enabled
            and colors.Text
            or colors.TextDisabled

        label.TextColor3 = enabled
            and textColor
            or colors.TextDisabled

        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(
                button,
                "Keybind"
            )

            systems.Animation.Cancel(
                stroke,
                "Keybind"
            )

            button.BackgroundColor3 = background
            stroke.Color = border
        else
            renderer.Animate(button, {
                BackgroundColor3 = background
            }, {
                Channel = "Keybind",
                Duration = theme.Animation.Fast
            })

            renderer.Animate(stroke, {
                Color = border
            }, {
                Channel = "Keybind",
                Duration = theme.Animation.Fast
            })
        end
    end

    local function disconnectCapture()
        if captureConnection then
            captureConnection:Disconnect()

            captureConnection = nil
        end
    end

    local function endCapture(reason)
        if not capturing then
            return false
        end

        capturing = false

        captureGeneration += 1

        disconnectCapture()

        if activeCapture == component then
            activeCapture = nil
        end

        updateAppearance()

        component.OnCaptureEnded:Fire(
            reason,
            copyBinding(binding)
        )

        return true
    end

    local function getInputKey(input)
        local inputType = input.UserInputType

        if inputType == Enum.UserInputType.Keyboard then
            if not allowKeyboard then
                return nil
            end

            return input.KeyCode
        end

        if mouseInputs[inputType] then
            if not allowMouse then
                return nil
            end

            return inputType
        end

        if gamepadInputs[inputType] then
            if not allowGamepad then
                return nil
            end

            return input.KeyCode
        end

        return nil
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetValue()
        return copyBinding(binding)
    end

    function component:GetBinding()
        return self:GetValue()
    end

    function component:GetKey()
        return binding and binding.Key or nil
    end

    function component:GetDisplayText()
        return formatBinding(binding)
    end

    function component:HasBinding()
        return binding ~= nil
    end

    function component:SetValue(value, silent)
        local normalized, message = normalize(value)

        if message then
            return false, message
        end

        local valid, validationMessage = validate(
            normalized
        )

        if not valid then
            return false, validationMessage
        end

        if bindingsEqual(binding, normalized) then
            return true
        end

        local previous = copyBinding(binding)

        binding = copyBinding(normalized)

        updateAppearance()

        if not silent then
            self.OnChanged:Fire(
                copyBinding(binding),
                previous
            )

            if binding == nil then
                self.OnCleared:Fire(previous)
            end
        end

        return true
    end

    function component:SetBinding(value, silent)
        return self:SetValue(value, silent)
    end

    function component:SetKey(key, modifiers, silent)
        modifiers = modifiers or {}

        return self:SetValue({
            Key = key,

            Control = modifiers.Control,
            Shift = modifiers.Shift,
            Alt = modifiers.Alt
        }, silent)
    end

    function component:Clear(silent)
        if not allowClear then
            return false, "Clearing is disabled"
        end

        return self:SetValue(nil, silent)
    end

    function component:IsCapturing()
        return capturing
    end

    function component:StartCapture()
        if capturing
            or not self:IsEnabled()
            or not instance.Visible
            or self:IsDestroyed()
            or self._destroying then

            return false
        end

        if activeCapture
            and activeCapture ~= self then

            activeCapture:CancelCapture("Replaced")
        end

        activeCapture = self
        capturing = true

        captureGeneration += 1

        local generation = captureGeneration

        updateAppearance()

        self.OnCaptureStarted:Fire(
            copyBinding(binding)
        )

        task.defer(function()
            if self:IsDestroyed()
                or self._destroying
                or not capturing
                or captureGeneration ~= generation then

                return
            end

            captureConnection =
                UserInputService.InputBegan:Connect(
                    function(input)
                        if not capturing then
                            return
                        end

                        if input.KeyCode == cancelKey then
                            self:CancelCapture("Cancelled")

                            return
                        end

                        if allowClear
                            and input.KeyCode == clearKey then

                            self:Clear()

                            endCapture("Cleared")

                            return
                        end

                        local key = getInputKey(input)

                        if not key
                            or key == Enum.KeyCode.Unknown then

                            return
                        end

                        if modifierKeys[key]
                            and not allowModifierOnly then

                            return
                        end

                        local modifiers = {}

                        if allowModifiers then
                            modifiers =
                                systems.Input.GetModifiers()
                        end

                        local candidate = {
                            Key = key,

                            Control = modifiers.Control,
                            Shift = modifiers.Shift,
                            Alt = modifiers.Alt
                        }

                        local success, message =
                            self:SetValue(candidate)

                        if not success then
                            self.OnValidationFailed:Fire(
                                copyBinding(candidate),
                                message
                            )

                            return
                        end

                        endCapture("Selected")
                    end
                )
        end)

        if captureTimeout > 0 then
            task.delay(captureTimeout, function()
                if self:IsDestroyed()
                    or self._destroying
                    or not capturing
                    or captureGeneration ~= generation then

                    return
                end

                self.OnCaptureTimeout:Fire()

                self:CancelCapture("Timeout")
            end)
        end

        return true
    end

    function component:CancelCapture(reason)
        if not capturing then
            return false
        end

        reason = reason or "Cancelled"

        endCapture(reason)

        self.OnCaptureCancelled:Fire(reason)

        return true
    end

    function component:ToggleCapture()
        if capturing then
            return self:CancelCapture()
        end

        return self:StartCapture()
    end

    function component:Matches(input, exactModifiers)
        if not binding then
            return false
        end

        local key

        if typeof(input) == "EnumItem" then
            key = input

        elseif typeof(input) == "InputObject" then
            key = systems.Input.GetIdentifier(input)

        else
            return false
        end

        if key ~= binding.Key then
            return false
        end

        local modifiers = systems.Input.GetModifiers()

        local modifier = modifierKeys[key]

        if modifier then
            modifiers[modifier] = false
        end

        if exactModifiers == false then
            return (
                not binding.Control or modifiers.Control
            ) and (
                not binding.Shift or modifiers.Shift
            ) and (
                not binding.Alt or modifiers.Alt
            )
        end

        return binding.Control
                == (modifiers.Control == true)
            and binding.Shift
                == (modifiers.Shift == true)
            and binding.Alt
                == (modifiers.Alt == true)
    end

    function component:SetText(text)
        label.Text = tostring(text)

        return self
    end

    function component:GetText()
        return label.Text
    end

    function component:SetBindingWidth(width)
        assert(
            type(width) == "number"
                and width > 0
                and width < math.huge,
            "Invalid binding width"
        )

        bindingWidth = width

        button.Size = UDim2.new(
            0, width,
            1, 0
        )

        label.Size = UDim2.new(
            1, -(width + 8),
            1, 0
        )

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

    function component:SetValidator(callback)
        assert(
            callback == nil
                or type(callback) == "function",
            "Expected a validator function or nil"
        )

        local previous = validator

        validator = callback

        if binding then
            local valid, message = validate(binding)

            if not valid then
                validator = previous

                return false, message
            end
        end

        return true
    end

    function component:SetCaptureTimeout(seconds)
        assert(
            type(seconds) == "number"
                and seconds >= 0
                and seconds < math.huge,
            "Invalid capture timeout"
        )

        captureTimeout = seconds

        return self
    end

    function component:SetAllowClear(enabled)
        allowClear = enabled == true

        return self
    end

    function component:SetTextColor(color)
        textColor = color

        updateAppearance(true)

        return self
    end

    function component:SetButtonColor(color)
        buttonColor = color

        updateAppearance(true)

        return self
    end

    function component:SetCaptureColor(color)
        captureColor = color

        updateAppearance(true)

        return self
    end

    function component:SetBorderColor(color)
        borderColor = color

        updateAppearance(true)

        return self
    end

    function component:SetBorderThickness(thickness)
        stroke.Thickness = thickness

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

        self:CancelCapture("Disabled")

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

        self:CancelCapture("Reset")

        if initialBinding == nil then
            local previous = copyBinding(binding)

            binding = nil

            updateAppearance(true)

            if not silent and previous then
                self.OnChanged:Fire(nil, previous)
                self.OnCleared:Fire(previous)
            end
        else
            self:SetValue(
                copyBinding(initialBinding),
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

        captureGeneration += 1

        capturing = false

        disconnectCapture()

        if activeCapture == self then
            activeCapture = nil
        end

        self.OnDestroy:Fire()

        systems.Focus.Unregister(button)

        systems.Animation.CancelAll(button)
        systems.Animation.CancelAll(stroke)

        self:DisconnectAll()

        cleanup:Destroy()

        baseDestroy(self)
    end

    component:Connect(button.Activated, function()
        if not component:IsEnabled() then
            return
        end

        component.OnClick:Fire()

        if not capturing then
            component:StartCapture()
        end
    end)

    component:Connect(button.MouseButton2Click, function()
        if not component:IsEnabled() then
            return
        end

        component.OnRightClick:Fire()

        if allowClear
            and options.RightClickClears ~= false
            and not capturing then

            component:Clear()
        end
    end)

    component:Connect(button.MouseEnter, function()
        hovered = true

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(button.MouseLeave, function()
        hovered = false

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverExit:Fire()
        end
    end)

    component:Connect(button.SelectionGained, function()
        focused = true

        updateAppearance()

        component.OnFocus:Fire()
    end)

    component:Connect(button.SelectionLost, function()
        focused = false

        updateAppearance()

        component.OnFocusLost:Fire()
    end)

    component:Connect(
        UserInputService.WindowFocusReleased,
        function()
            component:CancelCapture("WindowFocusLost")
        end
    )

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component.OnShow:Fire()
            else
                component:CancelCapture("Hidden")

                component.OnHide:Fire()
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(button)

    updateAppearance(true)

    return component
end

return Keybind
