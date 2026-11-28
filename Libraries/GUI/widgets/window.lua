local UserInputService = game:GetService("UserInputService")

local Window = {}

local windowOrder = 0

function Window.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Window",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local titleHeight = options.TitleBarHeight
        or dimensions.TitleBarHeight

    local minimumSize = options.MinSize
        or Vector2.new(240, 160)

    local maximumSize = options.MaxSize
        or Vector2.new(math.huge, math.huge)

    local draggable = options.Draggable ~= false
    local resizable = options.Resizable ~= false
    local minimizable = options.Minimizable ~= false
    local maximizable = options.Maximizable ~= false
    local closable = options.Closable ~= false

    local constrainToParent =
        options.ConstrainToParent ~= false

    local destroyOnClose =
        options.DestroyOnClose == true

    local minimized = false
    local maximized = false

    local interaction = nil
    local restoreGeometry = nil
    local minimizedSize = nil

    local initialSize = options.Size
        or UDim2.fromOffset(480, 340)

    local initialPosition = options.Position
        or UDim2.fromOffset(100, 100)

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnWindow",

        Size = initialSize,
        Position = initialPosition,

        BackgroundColor3 = options.BackgroundColor
            or colors.Background,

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

    if options.CornerRadius ~= false then
        renderer.Corner(
            instance,
            options.CornerRadius
                or dimensions.CornerRadius
        )
    end

    local stroke = renderer.Stroke(instance, {
        Color = options.BorderColor or colors.Border,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local titleBar = renderer.Box(instance, {
        Name = "TitleBar",

        Size = UDim2.new(1, 0, 0, titleHeight),

        BackgroundColor3 = options.TitleBarColor
            or colors.Surface,

        BorderSizePixel = 0,
        Active = true,

        ZIndex = instance.ZIndex + 1
    })

    if options.CornerRadius ~= false then
        renderer.Corner(
            titleBar,
            options.CornerRadius
                or dimensions.CornerRadius
        )
    end

    local title = renderer.Text(titleBar, {
        Name = "Title",

        Position = UDim2.fromOffset(12, 0),

        Size = UDim2.new(
            1, -120,
            1, 0
        ),

        BackgroundTransparency = 1,

        Text = options.Title or "Window",

        TextColor3 = options.TitleColor
            or colors.Text,

        TextSize = options.TitleTextSize
            or typography.Normal,

        Font = options.TitleFont
            or Enum.Font.GothamBold,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,

        ZIndex = titleBar.ZIndex + 1
    })

    local controls = renderer.Box(titleBar, {
        Name = "Controls",

        AnchorPoint = Vector2.new(1, 0),

        Position = UDim2.fromScale(1, 0),

        Size = UDim2.fromOffset(
            titleHeight * 3,
            titleHeight
        ),

        BackgroundTransparency = 1,

        ZIndex = titleBar.ZIndex + 1
    })

    renderer.ListLayout(controls, {
        FillDirection = Enum.FillDirection.Horizontal,

        HorizontalAlignment =
            Enum.HorizontalAlignment.Right,

        VerticalAlignment =
            Enum.VerticalAlignment.Center,

        SortOrder = Enum.SortOrder.LayoutOrder
    })

    local function createControl(name, text, order)
        local button = renderer.TextButton(controls, {
            Name = name,

            Size = UDim2.fromOffset(
                titleHeight,
                titleHeight
            ),

            BackgroundColor3 = colors.Surface,
            BackgroundTransparency = 1,

            BorderSizePixel = 0,

            Text = text,
            TextColor3 = colors.Text,
            TextSize = 18,

            Font = Enum.Font.Gotham,

            AutoButtonColor = false,

            LayoutOrder = order,

            ZIndex = controls.ZIndex + 1
        })

        renderer.Corner(button, 4)

        return button
    end

    local minimizeButton = createControl(
        "Minimize",
        "−",
        1
    )

    local maximizeButton = createControl(
        "Maximize",
        "□",
        2
    )

    local closeButton = createControl(
        "Close",
        "×",
        3
    )

    local contentProperties = {
        Name = "Content",

        Position = UDim2.fromOffset(
            0,
            titleHeight
        ),

        Size = UDim2.new(
            1, 0,
            1, -titleHeight
        ),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        ClipsDescendants = options.ClipContent ~= false,

        ZIndex = instance.ZIndex + 1
    }

    local content

    if options.Scrollable then
        contentProperties.CanvasSize =
            UDim2.fromOffset(0, 0)

        contentProperties.AutomaticCanvasSize =
            Enum.AutomaticSize.Y

        contentProperties.ScrollingDirection =
            Enum.ScrollingDirection.Y

        contentProperties.ScrollBarThickness =
            dimensions.ScrollbarThickness

        contentProperties.ScrollBarImageColor3 =
            colors.TextSecondary

        content = renderer.Scroll(
            instance,
            contentProperties
        )
    else
        content = renderer.Box(
            instance,
            contentProperties
        )
    end

    local container = systems.Container.new(content)

    local resizeHandle = renderer.TextButton(instance, {
        Name = "ResizeHandle",

        AnchorPoint = Vector2.new(1, 1),

        Position = UDim2.fromScale(1, 1),

        Size = UDim2.fromOffset(18, 18),

        BackgroundTransparency = 1,

        Text = "◢",
        TextColor3 = colors.TextSecondary,
        TextSize = 14,

        AutoButtonColor = false,
        Selectable = false,

        ZIndex = instance.ZIndex + 5
    })

    local eventNames = {
        "OnChanged",
        "OnMoved",
        "OnResized",
        "OnDragStarted",
        "OnDragEnded",
        "OnResizeStarted",
        "OnResizeEnded",
        "OnMinimized",
        "OnMaximized",
        "OnRestored",
        "OnClosed",
        "OnActivated",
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

    local function getParentSize()
        local currentParent = instance.Parent

        if currentParent
            and (
                currentParent:IsA("GuiObject")
                or currentParent:IsA("LayerCollector")
            ) then

            return currentParent.AbsoluteSize
        end

        return systems.Scale.GetViewportSize()
    end

    local function getScale(includeSelf)
        local scale = 1

        local ancestor = includeSelf
            and instance
            or instance.Parent

        while ancestor do
            for _, child in ipairs(ancestor:GetChildren()) do
                if child:IsA("UIScale") then
                    scale *= child.Scale
                end
            end

            ancestor = ancestor.Parent
        end

        return math.max(scale, 0.0001)
    end

    local function clampSize(size)
        local maxX = maximumSize.X
        local maxY = maximumSize.Y

        if constrainToParent then
            local parentSize = getParentSize()
                / getScale(true)

            maxX = math.min(maxX, parentSize.X)
            maxY = math.min(maxY, parentSize.Y)
        end

        return Vector2.new(
            math.clamp(
                size.X,
                math.min(minimumSize.X, maxX),
                maxX
            ),

            math.clamp(
                size.Y,
                math.min(minimumSize.Y, maxY),
                maxY
            )
        )
    end

    local function clampPosition(position)
        if not constrainToParent then
            return position
        end

        local scale = getScale(false)

        local parentSize = getParentSize() / scale
        local size = instance.AbsoluteSize / scale

        return Vector2.new(
            math.clamp(
                position.X,
                0,
                math.max(0, parentSize.X - size.X)
            ),

            math.clamp(
                position.Y,
                0,
                math.max(0, parentSize.Y - size.Y)
            )
        )
    end

    local function getOffsetPosition()
        local parentSize = getParentSize()
            / getScale(false)

        local position = instance.Position

        return Vector2.new(
            position.X.Scale * parentSize.X
                + position.X.Offset,

            position.Y.Scale * parentSize.Y
                + position.Y.Offset
        )
    end

    local function updateControls()
        local enabled = component:IsEnabled()

        minimizeButton.Visible = minimizable
        maximizeButton.Visible = maximizable
        closeButton.Visible = closable

        minimizeButton.Interactable = enabled
        maximizeButton.Interactable = enabled
        closeButton.Interactable = enabled

        minimizeButton.Text = minimized and "+" or "−"
        maximizeButton.Text = maximized and "❐" or "□"

        resizeHandle.Visible =
            resizable
            and not minimized
            and not maximized

        resizeHandle.Interactable = enabled

        content.Visible = not minimized

        local count = 0

        if minimizable then
            count += 1
        end

        if maximizable then
            count += 1
        end

        if closable then
            count += 1
        end

        controls.Size = UDim2.fromOffset(
            titleHeight * count,
            titleHeight
        )

        title.Size = UDim2.new(
            1, -(titleHeight * count + 24),
            1, 0
        )
    end

    local function stopInteraction(reason)
        if not interaction then
            return
        end

        local previous = interaction

        interaction = nil

        if previous.Mode == "Drag" then
            component.OnDragEnded:Fire(
                instance.Position,
                reason
            )
        else
            component.OnResizeEnded:Fire(
                instance.Size,
                reason
            )
        end
    end

    local function beginInteraction(mode, input)
        if not component:IsEnabled()
            or not systems.Input.IsPrimary(input)
            or maximized then

            return
        end

        if mode == "Drag" and not draggable then
            return
        end

        if mode == "Resize"
            and (not resizable or minimized) then

            return
        end

        stopInteraction("Replaced")

        component:BringToFront()

        interaction = {
            Mode = mode,

            Input = input,

            StartPointer = Vector2.new(
                input.Position.X,
                input.Position.Y
            ),

            StartPosition = getOffsetPosition(),

            StartSize = instance.AbsoluteSize
                / getScale(true),

            PositionScale = getScale(false),
            SizeScale = getScale(true)
        }

        if mode == "Drag" then
            component.OnDragStarted:Fire(
                instance.Position
            )
        else
            component.OnResizeStarted:Fire(
                instance.Size
            )
        end
    end

    local function updateInteraction(input)
        if not interaction then
            return
        end

        local original = interaction.Input

        if original.UserInputType
            == Enum.UserInputType.Touch then

            if input ~= original then
                return
            end

        elseif input.UserInputType
            ~= Enum.UserInputType.MouseMovement then

            return
        end

        local pointer = Vector2.new(
            input.Position.X,
            input.Position.Y
        )

        local delta = pointer
            - interaction.StartPointer

        if interaction.Mode == "Drag" then
            local position = clampPosition(
                interaction.StartPosition
                    + delta / interaction.PositionScale
            )

            instance.Position = UDim2.fromOffset(
                position.X,
                position.Y
            )
        else
            local size = clampSize(
                interaction.StartSize
                    + delta / interaction.SizeScale
            )

            instance.Size = UDim2.fromOffset(
                size.X,
                size.Y
            )
        end
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetContainer()
        return container
    end

    function component:GetContent()
        return content
    end

    function component:Add(child, name)
        container:Add(child, name)

        return child
    end

    function component:Remove(child, shouldDestroy)
        return container:Remove(child, shouldDestroy)
    end

    function component:GetChild(name)
        return container:GetChild(name)
    end

    function component:GetChildren()
        return container:GetChildren()
    end

    function component:Count()
        return container:Count()
    end

    function component:Clear(shouldDestroy)
        container:Clear(shouldDestroy)

        return self
    end

    function component:SetTitle(text)
        title.Text = tostring(text)

        return self
    end

    function component:GetTitle()
        return title.Text
    end

    function component:SetLayout(layoutType, properties)
        assert(
            layoutType == "Vertical"
                or layoutType == "Horizontal"
                or layoutType == "Grid"
                or layoutType == "None",
            "Invalid window layout"
        )

        systems.Layout.Remove(content)

        if layoutType == "Vertical" then
            systems.Layout.Vertical(content, properties)

        elseif layoutType == "Horizontal" then
            systems.Layout.Horizontal(content, properties)

        elseif layoutType == "Grid" then
            systems.Layout.Grid(content, properties)
        end

        return self
    end

    function component:SetPadding(padding)
        systems.Layout.Padding(content, padding)

        return self
    end

    function component:BringToFront()
        windowOrder = math.max(
            windowOrder,
            instance.ZIndex
        ) + 1

        instance.ZIndex = windowOrder

        systems.Focus.SetActiveWindow(self)

        self.OnActivated:Fire()

        return self
    end

    function component:IsActive()
        return systems.Focus.IsActiveWindow(self)
    end

    function component:SetPosition(position)
        assert(
            typeof(position) == "UDim2",
            "Expected a UDim2 position"
        )

        instance.Position = position

        return self
    end

    function component:GetPosition()
        return instance.Position
    end

    function component:SetSize(size)
        assert(
            typeof(size) == "UDim2",
            "Expected a UDim2 size"
        )

        if minimized or maximized then
            self:Restore()
        end

        local parentSize = getParentSize()
            / getScale(false)

        local pixels = clampSize(Vector2.new(
            size.X.Scale * parentSize.X + size.X.Offset,
            size.Y.Scale * parentSize.Y + size.Y.Offset
        ))

        instance.Size = UDim2.fromOffset(
            pixels.X,
            pixels.Y
        )

        return self
    end

    function component:GetSize()
        return instance.Size
    end

    function component:SetMinSize(size)
        assert(
            typeof(size) == "Vector2"
                and size.X > 0
                and size.Y > 0
                and size.X <= maximumSize.X
                and size.Y <= maximumSize.Y,
            "Invalid minimum size"
        )

        minimumSize = size

        if not minimized and not maximized then
            self:SetSize(instance.Size)
        end

        return self
    end

    function component:SetMaxSize(size)
        assert(
            typeof(size) == "Vector2"
                and size.X >= minimumSize.X
                and size.Y >= minimumSize.Y,
            "Invalid maximum size"
        )

        maximumSize = size

        if not minimized and not maximized then
            self:SetSize(instance.Size)
        end

        return self
    end

    function component:Center()
        local scale = getScale(false)

        local parentSize = getParentSize() / scale
        local size = instance.AbsoluteSize / scale

        local position = (parentSize - size) / 2

        position = clampPosition(position)

        instance.Position = UDim2.fromOffset(
            position.X,
            position.Y
        )

        return self
    end

    function component:Minimize()
        if minimized or not minimizable then
            return false
        end

        stopInteraction("Minimized")

        if maximized then
            self:Restore()
        end

        minimizedSize = instance.Size

        minimized = true

        instance.Size = UDim2.new(
            instance.Size.X.Scale,
            instance.Size.X.Offset,
            0,
            titleHeight
        )

        updateControls()

        self.OnMinimized:Fire()

        return true
    end

    function component:Maximize()
        if maximized or not maximizable then
            return false
        end

        stopInteraction("Maximized")

        if minimized then
            self:Restore()
        end

        restoreGeometry = {
            Position = instance.Position,
            Size = instance.Size
        }

        maximized = true

        instance.Position = UDim2.fromOffset(0, 0)
        instance.Size = UDim2.fromScale(1, 1)

        updateControls()

        self.OnMaximized:Fire()

        return true
    end

    function component:Restore()
        if minimized then
            minimized = false

            instance.Size = minimizedSize
                or initialSize

            minimizedSize = nil

        elseif maximized then
            maximized = false

            if restoreGeometry then
                instance.Position =
                    restoreGeometry.Position

                instance.Size =
                    restoreGeometry.Size
            end

            restoreGeometry = nil

        else
            return false
        end

        updateControls()

        self.OnRestored:Fire()

        return true
    end

    function component:ToggleMinimized()
        if minimized then
            return self:Restore()
        end

        return self:Minimize()
    end

    function component:ToggleMaximized()
        if maximized then
            return self:Restore()
        end

        return self:Maximize()
    end

    function component:IsMinimized()
        return minimized
    end

    function component:IsMaximized()
        return maximized
    end

    function component:IsDragging()
        return interaction ~= nil
            and interaction.Mode == "Drag"
    end

    function component:IsResizing()
        return interaction ~= nil
            and interaction.Mode == "Resize"
    end

    function component:SetDraggable(enabled)
        draggable = enabled == true

        if not draggable and self:IsDragging() then
            stopInteraction("Disabled")
        end

        return self
    end

    function component:SetResizable(enabled)
        resizable = enabled == true

        if not resizable and self:IsResizing() then
            stopInteraction("Disabled")
        end

        updateControls()

        return self
    end

    function component:SetMinimizable(enabled)
        minimizable = enabled == true

        if not minimizable and minimized then
            self:Restore()
        end

        updateControls()

        return self
    end

    function component:SetMaximizable(enabled)
        maximizable = enabled == true

        if not maximizable and maximized then
            self:Restore()
        end

        updateControls()

        return self
    end

    function component:SetClosable(enabled)
        closable = enabled == true

        updateControls()

        return self
    end

    function component:SetDestroyOnClose(enabled)
        destroyOnClose = enabled == true

        return self
    end

    function component:Close()
        if not closable then
            return false
        end

        stopInteraction("Closed")

        self:Hide()

        self.OnClosed:Fire()

        if destroyOnClose then
            self:Destroy()
        end

        return true
    end

    function component:SetTitleColor(color)
        title.TextColor3 = color

        return self
    end

    function component:SetTitleBarColor(color)
        titleBar.BackgroundColor3 = color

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

    function component:Enable()
        baseEnable(self)

        updateControls()

        return self
    end

    function component:Disable()
        baseDisable(self)

        stopInteraction("Disabled")

        updateControls()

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

        stopInteraction("Reset")

        minimized = false
        maximized = false

        restoreGeometry = nil
        minimizedSize = nil

        instance.Position = initialPosition
        instance.Size = initialSize

        title.Text = options.Title or "Window"

        updateControls()

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        stopInteraction("Destroyed")

        self.OnDestroy:Fire()

        if self:IsActive() then
            systems.Focus.ClearActiveWindow()
        end

        systems.Focus.Unregister(minimizeButton)
        systems.Focus.Unregister(maximizeButton)
        systems.Focus.Unregister(closeButton)

        self:DisconnectAll()

        container:Clear(true)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component:Connect(titleBar.InputBegan, function(input)
        beginInteraction("Drag", input)
    end)

    component:Connect(title.InputBegan, function(input)
        beginInteraction("Drag", input)
    end)

    component:Connect(resizeHandle.InputBegan, function(input)
        beginInteraction("Resize", input)
    end)

    component:Connect(
        UserInputService.InputChanged,
        updateInteraction
    )

    component:Connect(
        UserInputService.InputEnded,
        function(input)
            if not interaction then
                return
            end

            local original = interaction.Input

            if input == original
                or (
                    original.UserInputType
                        == Enum.UserInputType.MouseButton1

                    and input.UserInputType
                        == Enum.UserInputType.MouseButton1
                ) then

                stopInteraction("Released")
            end
        end
    )

    component:Connect(
        UserInputService.WindowFocusReleased,
        function()
            stopInteraction("WindowFocusLost")
        end
    )

    component:Connect(minimizeButton.Activated, function()
        if component:IsEnabled() then
            component:ToggleMinimized()
        end
    end)

    component:Connect(maximizeButton.Activated, function()
        if component:IsEnabled() then
            component:ToggleMaximized()
        end
    end)

    component:Connect(closeButton.Activated, function()
        if component:IsEnabled() then
            component:Close()
        end
    end)

    local function bindControlHover(button, hoverColor)
        component:Connect(button.MouseEnter, function()
            if component:IsEnabled() then
                button.BackgroundColor3 = hoverColor
                button.BackgroundTransparency = 0
            end
        end)

        component:Connect(button.MouseLeave, function()
            button.BackgroundTransparency = 1
        end)
    end

    bindControlHover(
        minimizeButton,
        colors.SurfaceHover
    )

    bindControlHover(
        maximizeButton,
        colors.SurfaceHover
    )

    bindControlHover(
        closeButton,
        colors.Error
    )

    local previousPosition = instance.Position
    local previousSize = instance.Size

    component:Connect(
        instance:GetPropertyChangedSignal("Position"),
        function()
            local position = instance.Position
            local previous = previousPosition

            previousPosition = position

            component.OnMoved:Fire(
                position,
                previous
            )

            component.OnChanged:Fire(
                "Position",
                position,
                previous
            )
        end
    )

    component:Connect(
        instance:GetPropertyChangedSignal("Size"),
        function()
            local size = instance.Size
            local previous = previousSize

            previousSize = size

            component.OnResized:Fire(
                size,
                previous
            )

            component.OnChanged:Fire(
                "Size",
                size,
                previous
            )
        end
    )

    component:Connect(instance.InputBegan, function(input)
        if component:IsEnabled()
            and systems.Input.IsPrimary(input) then

            component:BringToFront()
        end
    end)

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
                stopInteraction("Hidden")

                if component:IsActive() then
                    systems.Focus.ClearActiveWindow()
                end

                component.OnHide:Fire()
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    component:SetLayout(
        options.Layout or "Vertical",

        options.LayoutProperties or {
            Spacing = dimensions.Spacing
        }
    )

    if options.Padding ~= false then
        component:SetPadding(
            options.Padding or dimensions.Padding
        )
    end

    systems.Focus.Register(minimizeButton)
    systems.Focus.Register(maximizeButton)
    systems.Focus.Register(closeButton)

    updateControls()

    if options.Minimized then
        component:Minimize()
    elseif options.Maximized then
        component:Maximize()
    end

    if options.Centered then
        task.defer(function()
            if not component:IsDestroyed()
                and not component._destroying
                and not maximized then

                component:Center()
            end
        end)
    end

    return component
end

return Window
