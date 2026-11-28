local UserInputService = game:GetService("UserInputService")

local Dialog = {}

local activeDialogs = {}

function Dialog.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Dialog",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    if type(parent) == "table" then
        parent = parent:GetInstance()
    end

    local screen

    if parent and parent:IsA("ScreenGui") then
        screen = parent
    elseif parent then
        screen = parent:FindFirstAncestorWhichIsA(
            "ScreenGui"
        )
    end

    assert(screen, "Dialog requires a ScreenGui")

    local modal = options.Modal ~= false

    local dismissOnOutsideClick =
        options.DismissOnOutsideClick == true

    local dismissOnEscape =
        options.DismissOnEscape ~= false

    local destroyOnClose =
        options.DestroyOnClose == true

    local closable = options.Closable ~= false

    local dimTransparency =
        options.DimTransparency or 0.45

    local animationDuration =
        options.AnimationDuration
        or theme.Animation.Normal

    local initialTitle = options.Title or "Dialog"
    local initialText = options.Text or ""

    local opened = false
    local closing = false

    local result = nil
    local closeReason = nil

    local generation = 0

    local buttons = {}
    local buttonOrder = {}

    local previousSelection = nil

    local instance = renderer.Box(screen, {
        Name = options.Name or "DawnDialog",

        Size = UDim2.fromScale(1, 1),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Visible = false,
        Active = false,

        ZIndex = options.ZIndex or 2000
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    local buttonCleanup = renderer.CreateCleanup()

    cleanup:Add(buttonCleanup)

    local backdrop = renderer.TextButton(instance, {
        Name = "Backdrop",

        Size = UDim2.fromScale(1, 1),

        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,

        BorderSizePixel = 0,

        Text = "",
        AutoButtonColor = false,

        Selectable = false,

        Active = modal,
        Interactable = modal,

        Visible = modal,

        ZIndex = instance.ZIndex + 1
    })

    local panel = renderer.Box(instance, {
        Name = "Panel",

        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),

        Size = options.Size
            or UDim2.fromOffset(400, 220),

        BackgroundColor3 = options.BackgroundColor
            or colors.Surface,

        BackgroundTransparency =
            options.BackgroundTransparency or 0,

        BorderSizePixel = 0,

        Active = true,

        ClipsDescendants = true,

        ZIndex = instance.ZIndex + 2
    })

    renderer.SizeConstraint(panel, {
        MinSize = options.MinSize
            or Vector2.new(240, 140),

        MaxSize = options.MaxSize
            or Vector2.new(800, 700)
    })

    if options.CornerRadius ~= false then
        renderer.Corner(
            panel,
            options.CornerRadius
                or dimensions.CornerRadius
        )
    end

    local stroke = renderer.Stroke(panel, {
        Color = options.BorderColor or colors.Border,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local panelScale = renderer.Create(
        "UIScale",
        {
            Scale = 1
        },
        panel
    )

    local headerHeight = options.HeaderHeight or 40
    local footerHeight = options.FooterHeight or 48

    local padding = options.Padding or 12

    local header = renderer.Box(panel, {
        Name = "Header",

        Size = UDim2.new(
            1, 0,
            0, headerHeight
        ),

        BackgroundColor3 = options.HeaderColor
            or colors.Background,

        BorderSizePixel = 0,

        ZIndex = panel.ZIndex + 1
    })

    local title = renderer.Text(header, {
        Name = "Title",

        Position = UDim2.fromOffset(
            padding,
            0
        ),

        Size = UDim2.new(
            1, -(padding * 2 + 32),
            1, 0
        ),

        BackgroundTransparency = 1,

        Text = initialTitle,

        TextColor3 = options.TitleColor
            or colors.Text,

        TextSize = options.TitleTextSize
            or typography.Normal,

        Font = Enum.Font.GothamBold,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,

        ZIndex = header.ZIndex + 1
    })

    local closeButton = renderer.TextButton(header, {
        Name = "Close",

        AnchorPoint = Vector2.new(1, 0),

        Position = UDim2.new(
            1, -4,
            0, 4
        ),

        Size = UDim2.fromOffset(
            headerHeight - 8,
            headerHeight - 8
        ),

        BackgroundTransparency = 1,

        Text = "×",

        TextColor3 = colors.TextSecondary,
        TextSize = 22,

        Font = Enum.Font.Gotham,

        AutoButtonColor = false,

        Visible = closable,

        ZIndex = header.ZIndex + 2
    })

    local content = renderer.Scroll(panel, {
        Name = "Content",

        Position = UDim2.fromOffset(
            0,
            headerHeight
        ),

        Size = UDim2.new(
            1, 0,
            1, -(headerHeight + footerHeight)
        ),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        CanvasSize = UDim2.fromOffset(0, 0),

        AutomaticCanvasSize = Enum.AutomaticSize.Y,

        ScrollingDirection =
            Enum.ScrollingDirection.Y,

        ScrollBarThickness =
            dimensions.ScrollbarThickness,

        ScrollBarImageColor3 =
            colors.TextSecondary,

        ClipsDescendants = true,

        ZIndex = panel.ZIndex + 1
    })

    systems.Layout.Vertical(content, {
        Spacing = dimensions.Spacing
    })

    systems.Layout.Padding(
        content,
        padding
    )

    local message = renderer.Text(content, {
        Name = "Message",

        Size = UDim2.new(
            1, 0,
            0, 0
        ),

        AutomaticSize = Enum.AutomaticSize.Y,

        BackgroundTransparency = 1,

        Text = initialText,

        TextColor3 = options.TextColor
            or colors.Text,

        TextSize = options.TextSize
            or typography.Normal,

        Font = options.Font
            or typography.Font,

        TextWrapped = true,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,

        LayoutOrder = -1000,

        Visible = initialText ~= "",

        ZIndex = content.ZIndex + 1
    })

    local customContent = renderer.Box(content, {
        Name = "CustomContent",

        Size = UDim2.new(
            1, 0,
            0, 0
        ),

        AutomaticSize = Enum.AutomaticSize.Y,

        BackgroundTransparency = 1,

        LayoutOrder = 0,

        ZIndex = content.ZIndex + 1
    })

    systems.Layout.Vertical(customContent, {
        Spacing = dimensions.Spacing
    })

    local container = systems.Container.new(
        customContent
    )

    local footer = renderer.Box(panel, {
        Name = "Footer",

        AnchorPoint = Vector2.new(0, 1),

        Position = UDim2.fromScale(0, 1),

        Size = UDim2.new(
            1, 0,
            0, footerHeight
        ),

        BackgroundColor3 = colors.Background,

        BorderSizePixel = 0,

        ZIndex = panel.ZIndex + 1
    })

    local buttonContainer = renderer.Scroll(footer, {
        Name = "Buttons",

        Position = UDim2.fromOffset(
            padding,
            0
        ),

        Size = UDim2.new(
            1, -padding * 2,
            1, 0
        ),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        CanvasSize = UDim2.fromOffset(0, 0),

        AutomaticCanvasSize = Enum.AutomaticSize.X,

        ScrollingDirection =
            Enum.ScrollingDirection.X,

        ScrollBarThickness = 0,

        ZIndex = footer.ZIndex + 1
    })

    renderer.ListLayout(buttonContainer, {
        FillDirection = Enum.FillDirection.Horizontal,

        HorizontalAlignment =
            Enum.HorizontalAlignment.Right,

        VerticalAlignment =
            Enum.VerticalAlignment.Center,

        SortOrder = Enum.SortOrder.LayoutOrder,

        Padding = UDim.new(0, 6)
    })

    local eventNames = {
        "OnOpened",
        "OnClosed",
        "OnConfirmed",
        "OnCancelled",
        "OnResult",
        "OnButtonClicked",
        "OnChanged",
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

    local function shouldAnimate()
        return theme.Animation.Enabled
            and systems.Animation.IsEnabled()
            and animationDuration > 0
    end

    local function removeFromStack()
        local index = table.find(
            activeDialogs,
            component
        )

        if index then
            table.remove(activeDialogs, index)
        end
    end

    local function isTopDialog()
        for index = #activeDialogs, 1, -1 do
            local dialog = activeDialogs[index]

            if not dialog:IsDestroyed()
                and dialog:GetScreen() == screen
                and (
                    dialog:IsOpen()
                    or dialog:IsClosing()
                ) then

                return dialog == component
            end
        end

        return false
    end

    local function bringToFront()
        removeFromStack()

        local highest = options.ZIndex or 2000

        for _, dialog in ipairs(activeDialogs) do
            if not dialog:IsDestroyed()
                and dialog:GetScreen() == screen then

                highest = math.max(
                    highest,
                    dialog:GetInstance().ZIndex
                )
            end
        end

        instance.ZIndex = highest + 1

        table.insert(
            activeDialogs,
            component
        )
    end

    local function updateButtonAppearance(record)
        local button = record.Instance

        local enabled = record.Enabled
            and component:IsEnabled()
            and not closing

        local background = record.Color

        if record.Hovered and enabled then
            background = background:Lerp(
                colors.Text,
                0.1
            )
        end

        button.BackgroundColor3 = background

        button.BackgroundTransparency =
            enabled and 0 or 0.4

        button.TextColor3 = enabled
            and record.TextColor
            or colors.TextDisabled

        button.Interactable = enabled
    end

    local function updateAppearance()
        backdrop.Visible = modal

        backdrop.Active = modal
        backdrop.Interactable = modal

        closeButton.Visible = closable

        closeButton.Interactable =
            component:IsEnabled()
            and not closing

        title.Size = UDim2.new(
            1,
            -(padding * 2 + (closable and 32 or 0)),
            1,
            0
        )

        for _, record in pairs(buttons) do
            updateButtonAppearance(record)
        end
    end

    local function focusDefaultButton()
        local defaultId = options.DefaultButton

        if defaultId then
            local record = buttons[defaultId]

            if record and record.Enabled then
                systems.Focus.Set(record.Instance)

                return
            end
        end

        for _, id in ipairs(buttonOrder) do
            local record = buttons[id]

            if record.Enabled and record.Default then
                systems.Focus.Set(record.Instance)

                return
            end
        end

        for _, id in ipairs(buttonOrder) do
            local record = buttons[id]

            if record.Enabled then
                systems.Focus.Set(record.Instance)

                return
            end
        end

        if closable then
            systems.Focus.Set(closeButton)
        end
    end

    local function restoreFocus()
        if previousSelection then
            if previousSelection.Parent then
                systems.Focus.Set(previousSelection)
            end

            previousSelection = nil
        end
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetScreen()
        return screen
    end

    function component:GetPanel()
        return panel
    end

    function component:GetContent()
        return customContent
    end

    function component:GetContainer()
        return container
    end

    function component:Add(child, name)
        container:Add(child, name)

        return child
    end

    function component:Remove(child, shouldDestroy)
        return container:Remove(
            child,
            shouldDestroy
        )
    end

    function component:GetChild(name)
        return container:GetChild(name)
    end

    function component:GetChildren()
        return container:GetChildren()
    end

    function component:Clear(shouldDestroy)
        container:Clear(shouldDestroy)

        return self
    end

    function component:SetTitle(value)
        local previous = title.Text

        title.Text = tostring(value)

        if title.Text ~= previous then
            self.OnChanged:Fire(
                "Title",
                title.Text,
                previous
            )
        end

        return self
    end

    function component:GetTitle()
        return title.Text
    end

    function component:SetText(value)
        local previous = message.Text

        message.Text = tostring(value)

        message.Visible = message.Text ~= ""

        if message.Text ~= previous then
            self.OnChanged:Fire(
                "Text",
                message.Text,
                previous
            )
        end

        return self
    end

    function component:GetText()
        return message.Text
    end

    function component:SetSize(size)
        assert(
            typeof(size) == "UDim2",
            "Expected a UDim2 size"
        )

        panel.Size = size

        return self
    end

    function component:GetSize()
        return panel.Size
    end

    function component:AddButton(id, properties)
        properties = properties or {}

        assert(
            type(id) == "string" and id ~= "",
            "Invalid dialog button identifier"
        )

        assert(
            not buttons[id],
            "Dialog button already exists: " .. id
        )

        local style = properties.Style or "Secondary"

        local styleColors = {
            Primary = colors.Accent,
            Secondary = colors.Surface,
            Success = colors.Success,
            Warning = colors.Warning,
            Danger = colors.Error
        }

        assert(
            styleColors[style],
            "Invalid dialog button style"
        )

        local button = renderer.TextButton(
            buttonContainer,
            {
                Name = id,

                Size = UDim2.fromOffset(
                    properties.Width or 90,
                    properties.Height or 32
                ),

                BackgroundColor3 =
                    properties.Color
                    or styleColors[style],

                BorderSizePixel = 0,

                Text = properties.Text or id,

                TextColor3 = properties.TextColor
                    or colors.Text,

                TextSize = properties.TextSize
                    or typography.Normal,

                Font = properties.Font
                    or typography.Font,

                AutoButtonColor = false,

                LayoutOrder = #buttonOrder + 1,

                ZIndex = buttonContainer.ZIndex + 1
            }
        )

        renderer.Corner(
            button,
            dimensions.CornerRadius
        )

        local record = {
            Id = id,
            Instance = button,

            Value = properties.Value,

            Enabled = properties.Enabled ~= false,

            Default = properties.Default == true,
            Cancel = properties.Cancel == true,
            Confirm = properties.Confirm == true,

            CloseOnClick =
                properties.CloseOnClick ~= false,

            Callback = properties.Callback,

            Color = properties.Color
                or styleColors[style],

            TextColor = properties.TextColor
                or colors.Text,

            Hovered = false,

            Cleanup = renderer.CreateCleanup()
        }

        if record.Value == nil then
            record.Value = id
        end

        buttons[id] = record

        table.insert(buttonOrder, id)

        buttonCleanup:Add(record.Cleanup)

        record.Cleanup:Add(
            button.Activated:Connect(function()
                self:ClickButton(id)
            end)
        )

        record.Cleanup:Add(
            button.MouseEnter:Connect(function()
                record.Hovered = true

                updateButtonAppearance(record)
            end)
        )

        record.Cleanup:Add(
            button.MouseLeave:Connect(function()
                record.Hovered = false

                updateButtonAppearance(record)
            end)
        )

        systems.Focus.Register(button)

        updateButtonAppearance(record)

        return button
    end

    function component:RemoveButton(id)
        local record = buttons[id]

        if not record then
            return false
        end

        systems.Focus.Unregister(
            record.Instance
        )

        buttonCleanup:Remove(
            record.Cleanup,
            true
        )

        record.Instance:Destroy()

        buttons[id] = nil

        local index = table.find(
            buttonOrder,
            id
        )

        if index then
            table.remove(buttonOrder, index)
        end

        for order, buttonId in ipairs(buttonOrder) do
            buttons[buttonId].Instance.LayoutOrder =
                order
        end

        return true
    end

    function component:ClearButtons()
        local ids = table.clone(buttonOrder)

        for _, id in ipairs(ids) do
            self:RemoveButton(id)
        end

        return self
    end

    function component:GetButton(id)
        local record = buttons[id]

        return record and record.Instance or nil
    end

    function component:GetButtons()
        local resultButtons = {}

        for _, id in ipairs(buttonOrder) do
            local record = buttons[id]

            table.insert(resultButtons, {
                Id = id,
                Text = record.Instance.Text,
                Value = record.Value,
                Enabled = record.Enabled,
                Default = record.Default,
                Cancel = record.Cancel,
                Confirm = record.Confirm
            })
        end

        return resultButtons
    end

    function component:SetButtonEnabled(id, enabled)
        local record = buttons[id]

        if not record then
            return false
        end

        record.Enabled = enabled == true

        updateButtonAppearance(record)

        return true
    end

    function component:SetButtonText(id, text)
        local record = buttons[id]

        if not record then
            return false
        end

        record.Instance.Text = tostring(text)

        return true
    end

    function component:SetButtonValue(id, value)
        local record = buttons[id]

        if not record then
            return false
        end

        record.Value = value

        return true
    end

    function component:SetDefaultButton(id)
        assert(
            id == nil or buttons[id],
            "Unknown dialog button"
        )

        options.DefaultButton = id

        return self
    end

    function component:ClickButton(id)
        local record = buttons[id]

        if not record
            or not record.Enabled
            or not self:IsEnabled()
            or not opened
            or closing
            or not isTopDialog() then

            return false
        end

        local currentGeneration = generation

        local value = record.Value

        if type(record.Callback) == "function" then
            local success, response = pcall(
                record.Callback,
                value,
                self
            )

            if not success then
                warn(
                    "[DawnGUI] Dialog callback failed:",
                    response
                )

                return false, response
            end

            if response == false then
                return false
            end
        end

        if self:IsDestroyed()
            or self._destroying
            or not opened
            or closing
            or generation ~= currentGeneration then

            return true
        end

        self.OnButtonClicked:Fire(
            id,
            value
        )

        if record.Confirm then
            self.OnConfirmed:Fire(value)

        elseif record.Cancel then
            self.OnCancelled:Fire(
                value,
                "Button"
            )
        end

        if record.CloseOnClick then
            self:Close(
                value,
                "Button:" .. id
            )
        end

        return true
    end

    function component:Confirm()
        for _, id in ipairs(buttonOrder) do
            local record = buttons[id]

            if record.Confirm and record.Enabled then
                return self:ClickButton(id)
            end
        end

        return false
    end

    function component:Cancel(reason)
        if not opened or closing then
            return false
        end

        reason = reason or "Cancelled"

        for _, id in ipairs(buttonOrder) do
            local record = buttons[id]

            if record.Cancel and record.Enabled then
                return self:ClickButton(id)
            end
        end

        self.OnCancelled:Fire(nil, reason)

        return self:Close(nil, reason)
    end

    function component:Open(instant)
        if self:IsDestroyed()
            or self._destroying
            or opened then

            return false
        end

        generation += 1

        local currentGeneration = generation

        local wasClosing = closing

        opened = true
        closing = false

        result = nil
        closeReason = nil

        if not wasClosing then
            previousSelection = systems.Focus.Get()
        end

        systems.Animation.CancelAll(backdrop)
        systems.Animation.CancelAll(panelScale)

        bringToFront()

        instance.Visible = true

        updateAppearance()

        if not wasClosing then
            panelScale.Scale = 0.92
            backdrop.BackgroundTransparency = 1
        end

        local function completed()
            if self:IsDestroyed()
                or self._destroying
                or generation ~= currentGeneration
                or not opened then

                return
            end

            if isTopDialog() then
                focusDefaultButton()
            end

            self.OnOpened:Fire()
        end

        if instant or not shouldAnimate() then
            panelScale.Scale = 1

            backdrop.BackgroundTransparency =
                modal and dimTransparency or 1

            completed()
        else
            renderer.Animate(backdrop, {
                BackgroundTransparency =
                    modal and dimTransparency or 1
            }, {
                Channel = "DialogBackdrop",
                Duration = animationDuration
            })

            renderer.Animate(panelScale, {
                Scale = 1
            }, {
                Channel = "DialogScale",
                Duration = animationDuration,

                OnComplete = completed
            })
        end

        self.OnShow:Fire()

        return true
    end

    function component:Close(value, reason, instant)
        if not opened
            or closing
            or self:IsDestroyed()
            or self._destroying then

            return false
        end

        generation += 1

        local currentGeneration = generation

        opened = false
        closing = true

        result = value
        closeReason = reason or "Closed"

        updateAppearance()

        systems.Animation.CancelAll(backdrop)
        systems.Animation.CancelAll(panelScale)

        self.OnResult:Fire(
            result,
            closeReason
        )

        local function completed()
            if self:IsDestroyed()
                or self._destroying
                or generation ~= currentGeneration then

                return
            end

            local wasTop = isTopDialog()

            closing = false

            instance.Visible = false

            removeFromStack()

            if wasTop then
                restoreFocus()
            end

            self.OnClosed:Fire(
                result,
                closeReason
            )

            self.OnHide:Fire()

            if destroyOnClose then
                self:Destroy()
            end
        end

        if instant or not shouldAnimate() then
            backdrop.BackgroundTransparency = 1

            panelScale.Scale = 0.92

            completed()
        else
            renderer.Animate(backdrop, {
                BackgroundTransparency = 1
            }, {
                Channel = "DialogBackdrop",
                Duration = animationDuration
            })

            renderer.Animate(panelScale, {
                Scale = 0.92
            }, {
                Channel = "DialogScale",
                Duration = animationDuration,

                OnComplete = completed
            })
        end

        return true
    end

    function component:Show(instant)
        return self:Open(instant)
    end

    function component:Hide(instant)
        return self:Close(
            nil,
            "Hidden",
            instant
        )
    end

    function component:IsOpen()
        return opened
    end

    function component:IsClosing()
        return closing
    end

    function component:IsVisible()
        return not self:IsDestroyed()
            and instance.Visible
    end

    function component:IsTopDialog()
        return isTopDialog()
    end

    function component:GetResult()
        return result, closeReason
    end

    function component:WaitForResult()
        if not opened and not closing then
            return result, closeReason
        end

        if closing then
            return result, closeReason
        end

        return self.OnResult:Wait()
    end

    function component:SetModal(enabled)
        modal = enabled == true

        updateAppearance()

        if opened then
            backdrop.BackgroundTransparency =
                modal and dimTransparency or 1
        end

        return self
    end

    function component:IsModal()
        return modal
    end

    function component:SetClosable(enabled)
        closable = enabled == true

        updateAppearance()

        return self
    end

    function component:SetDismissOnEscape(enabled)
        dismissOnEscape = enabled == true

        return self
    end

    function component:SetDismissOnOutsideClick(enabled)
        dismissOnOutsideClick = enabled == true

        return self
    end

    function component:SetDestroyOnClose(enabled)
        destroyOnClose = enabled == true

        return self
    end

    function component:SetDimTransparency(value)
        dimTransparency = math.clamp(value, 0, 1)

        if opened and modal then
            backdrop.BackgroundTransparency =
                dimTransparency
        end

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
            type(duration) == "number"
                and duration >= 0
                and duration < math.huge,
            "Invalid animation duration"
        )

        animationDuration = duration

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

    function component:Reset()
        baseReset(self)

        self:SetTitle(initialTitle)
        self:SetText(initialText)

        self:ClearButtons()

        for _, properties in ipairs(
            options.Buttons or {}
        ) do
            self:AddButton(
                properties.Id,
                properties
            )
        end

        result = nil
        closeReason = nil

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        local wasTop = isTopDialog()
        local wasOpen = opened

        generation += 1

        opened = false
        closing = false

        removeFromStack()

        if wasOpen then
            result = nil
            closeReason = "Destroyed"

            self.OnResult:Fire(
                nil,
                closeReason
            )
        end

        self.OnDestroy:Fire()

        systems.Animation.CancelAll(backdrop)
        systems.Animation.CancelAll(panelScale)

        systems.Focus.Unregister(closeButton)

        self:ClearButtons()

        if wasTop then
            restoreFocus()
        end

        self:DisconnectAll()

        container:Clear(true)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component:Connect(closeButton.Activated, function()
        if component:IsEnabled()
            and closable
            and isTopDialog() then

            component:Cancel("CloseButton")
        end
    end)

    component:Connect(backdrop.Activated, function()
        if component:IsEnabled()
            and modal
            and dismissOnOutsideClick
            and isTopDialog() then

            component:Cancel("OutsideClick")
        end
    end)

    component:Connect(closeButton.MouseEnter, function()
        closeButton.TextColor3 = colors.Error
    end)

    component:Connect(closeButton.MouseLeave, function()
        closeButton.TextColor3 = colors.TextSecondary
    end)

    component:Connect(
        UserInputService.InputBegan,
        function(input, gameProcessed)
            if not opened
                or closing
                or not component:IsEnabled()
                or not isTopDialog() then

                return
            end

            if input.KeyCode == Enum.KeyCode.Escape then
                if dismissOnEscape
                    and not systems.Input.IsTyping() then

                    component:Cancel("Escape")
                end

                return
            end

            if gameProcessed
                or systems.Input.IsTyping() then

                return
            end

            if input.KeyCode == Enum.KeyCode.Return
                or input.KeyCode
                    == Enum.KeyCode.KeypadEnter then

                local defaultId = options.DefaultButton

                if defaultId and buttons[defaultId] then
                    component:ClickButton(defaultId)

                    return
                end

                for _, id in ipairs(buttonOrder) do
                    local record = buttons[id]

                    if record.Default
                        and record.Enabled then

                        component:ClickButton(id)

                        return
                    end
                end
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(closeButton)

    for _, properties in ipairs(
        options.Buttons or {}
    ) do
        component:AddButton(
            properties.Id,
            properties
        )
    end

    updateAppearance()

    if options.Visible ~= false then
        component:Open(
            options.Instant == true
        )
    end

    return component
end

function Dialog.Alert(renderer, parent, options)
    options = table.clone(options or {})

    options.Title = options.Title or "Alert"

    options.Buttons = options.Buttons or {
        {
            Id = "OK",
            Text = "OK",
            Value = true,

            Style = "Primary",

            Default = true,
            Confirm = true
        }
    }

    return Dialog.Create(
        renderer,
        parent,
        options
    )
end

function Dialog.Confirm(renderer, parent, options)
    options = table.clone(options or {})

    options.Title = options.Title or "Confirmation"

    options.Buttons = options.Buttons or {
        {
            Id = "Cancel",
            Text = options.CancelText or "Cancel",
            Value = false,

            Style = "Secondary",

            Cancel = true
        },
        {
            Id = "Confirm",
            Text = options.ConfirmText or "Confirm",
            Value = true,

            Style = options.ConfirmStyle
                or "Primary",

            Default = true,
            Confirm = true
        }
    }

    return Dialog.Create(
        renderer,
        parent,
        options
    )
end

function Dialog.GetActive(screen)
    local result = {}

    for _, dialog in ipairs(activeDialogs) do
        if not dialog:IsDestroyed()
            and (
                not screen
                or dialog:GetScreen() == screen
            ) then

            table.insert(result, dialog)
        end
    end

    return result
end

function Dialog.GetTop(screen)
    local dialogs = Dialog.GetActive(screen)

    return dialogs[#dialogs]
end

function Dialog.Count(screen)
    return #Dialog.GetActive(screen)
end

function Dialog.CloseAll(screen, instant)
    local dialogs = Dialog.GetActive(screen)

    for index = #dialogs, 1, -1 do
        dialogs[index]:Close(
            nil,
            "CloseAll",
            instant
        )
    end
end

return Dialog
