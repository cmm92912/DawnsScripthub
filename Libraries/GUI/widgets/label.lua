local Label = {}

function Label.Create(renderer, parent, options)
    options = options or {}

    local theme = renderer.ResolveTheme(
        "Label",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local textColor = options.TextColor or colors.Text

    local instance = renderer.Text(parent, {
        Name = options.Name or "DawnLabel",

        Size = options.Size
            or UDim2.fromOffset(180, dimensions.WidgetHeight),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = options.BackgroundColor
            or colors.Surface,

        BackgroundTransparency =
            options.BackgroundTransparency or 1,

        BorderSizePixel = 0,

        Text = options.Text or "Label",
        TextColor3 = textColor,
        TextSize = options.TextSize or typography.Normal,
        TextTransparency = options.TextTransparency or 0,

        Font = options.Font or typography.Font,

        TextXAlignment = options.TextXAlignment
            or Enum.TextXAlignment.Left,

        TextYAlignment = options.TextYAlignment
            or Enum.TextYAlignment.Center,

        TextWrapped = options.TextWrapped == true,
        TextScaled = options.TextScaled == true,
        RichText = options.RichText == true,

        TextTruncate = options.TextTruncate
            or Enum.TextTruncate.None,

        AutomaticSize = options.AutomaticSize
            or Enum.AutomaticSize.None,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    local initialText = instance.Text
    local initialTextColor = textColor

    local corner = nil
    local stroke = nil

    if options.CornerRadius then
        corner = renderer.Corner(
            instance,
            options.CornerRadius
        )
    end

    if options.BorderThickness
        and options.BorderThickness > 0 then

        stroke = renderer.Stroke(instance, {
            Color = options.BorderColor or colors.Border,
            Thickness = options.BorderThickness
        })
    end

    local eventNames = {
        "OnChanged",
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

    local previousText = instance.Text

    component:Connect(
        instance:GetPropertyChangedSignal("Text"),
        function()
            local currentText = instance.Text

            if currentText == previousText then
                return
            end

            local previous = previousText
            previousText = currentText

            component.OnChanged:Fire(
                currentText,
                previous
            )
        end
    )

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
                component.OnShow:Fire()
            else
                component.OnHide:Fire()
            end
        end
    )

    local function updateAppearance()
        if component:IsDestroyed() then
            return
        end

        instance.TextColor3 = component:IsEnabled()
            and textColor
            or colors.TextDisabled
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseDestroy = component.Destroy
    local baseReset = component.Reset

    function component:SetText(text)
        instance.Text = tostring(text)

        return self
    end

    function component:GetText()
        return instance.Text
    end

    function component:AppendText(text)
        return self:SetText(
            instance.Text .. tostring(text)
        )
    end

    function component:ClearText()
        return self:SetText("")
    end

    function component:SetTextColor(color)
        textColor = color

        updateAppearance()

        return self
    end

    function component:GetTextColor()
        return textColor
    end

    function component:SetTextSize(size)
        return self:SetProperty("TextSize", size)
    end

    function component:GetTextSize()
        return instance.TextSize
    end

    function component:SetFont(font)
        return self:SetProperty("Font", font)
    end

    function component:SetAlignment(horizontal, vertical)
        if horizontal then
            self:SetProperty(
                "TextXAlignment",
                horizontal
            )
        end

        if vertical then
            self:SetProperty(
                "TextYAlignment",
                vertical
            )
        end

        return self
    end

    function component:SetWrapped(enabled)
        return self:SetProperty(
            "TextWrapped",
            enabled == true
        )
    end

    function component:SetScaled(enabled)
        return self:SetProperty(
            "TextScaled",
            enabled == true
        )
    end

    function component:SetRichText(enabled)
        return self:SetProperty(
            "RichText",
            enabled == true
        )
    end

    function component:SetAutomaticSize(mode)
        return self:SetProperty(
            "AutomaticSize",
            mode
        )
    end

    function component:GetTextBounds()
        return instance.TextBounds
    end

    function component:DoesTextFit()
        return instance.TextFits
    end

    function component:SetCornerRadius(radius)
        if type(radius) == "number" then
            radius = UDim.new(0, radius)
        end

        if not corner then
            corner = renderer.Corner(instance, radius)
        else
            corner.CornerRadius = radius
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

    function component:SetBorderThickness(thickness)
        if not stroke then
            stroke = renderer.Stroke(instance, {
                Color = options.BorderColor or colors.Border
            })
        end

        stroke.Thickness = thickness
        stroke.Enabled = thickness > 0

        return self
    end

    function component:Enable()
        baseEnable(self)

        updateAppearance()

        return self
    end

    function component:Disable()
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

    function component:Reset()
        baseReset(self)

        textColor = initialTextColor
        instance.Text = initialText

        updateAppearance()

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        self.OnDestroy:Fire()

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    updateAppearance()

    return component
end

return Label
