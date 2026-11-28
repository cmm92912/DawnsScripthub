local ScrollPanel = {}

function ScrollPanel.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "ScrollPanel",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions

    local direction = options.Direction
        or Enum.ScrollingDirection.Y

    local automaticCanvas = options.AutomaticCanvas ~= false

    local scrollbarThickness = options.ScrollbarThickness
        or dimensions.ScrollbarThickness

    local scrollbarColor = options.ScrollbarColor
        or colors.TextSecondary

    local function getAutomaticSize()
        if not automaticCanvas then
            return Enum.AutomaticSize.None
        end

        if direction == Enum.ScrollingDirection.X then
            return Enum.AutomaticSize.X
        elseif direction == Enum.ScrollingDirection.Y then
            return Enum.AutomaticSize.Y
        end

        return Enum.AutomaticSize.XY
    end

    local instance = renderer.Scroll(parent, {
        Name = options.Name or "DawnScrollPanel",

        Size = options.Size
            or UDim2.fromOffset(280, 240),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = options.BackgroundColor
            or colors.Background,

        BackgroundTransparency =
            options.BackgroundTransparency or 0,

        BorderSizePixel = 0,

        CanvasSize = options.CanvasSize
            or UDim2.fromOffset(0, 0),

        AutomaticCanvasSize = getAutomaticSize(),

        ScrollingDirection = direction,

        ScrollingEnabled = options.Enabled ~= false,

        ScrollBarThickness = scrollbarThickness,
        ScrollBarImageColor3 = scrollbarColor,

        ScrollBarImageTransparency =
            options.ScrollbarTransparency or 0,

        VerticalScrollBarInset =
            Enum.ScrollBarInset.ScrollBar,

        HorizontalScrollBarInset =
            Enum.ScrollBarInset.ScrollBar,

        ElasticBehavior = options.ElasticBehavior
            or Enum.ElasticBehavior.WhenScrollable,

        ClipsDescendants = true,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    local container = systems.Container.new(instance)

    local initialPosition = options.CanvasPosition
        or Vector2.zero

    local initialCanvasSize = instance.CanvasSize

    local scrollbarVisible =
        options.ScrollbarVisible ~= false

    local layout = nil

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

    local eventNames = {
        "OnChanged",
        "OnScrolled",
        "OnScrollStart",
        "OnScrollEnd",
        "OnCanvasChanged",
        "OnChildAdded",
        "OnChildRemoved",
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

    local function unwrap(child)
        if type(child) == "table" then
            return child:GetInstance()
        end

        return child
    end

    local function getMaximumPosition()
        local canvas = instance.AbsoluteCanvasSize
        local window = instance.AbsoluteWindowSize

        return Vector2.new(
            math.max(0, canvas.X - window.X),
            math.max(0, canvas.Y - window.Y)
        )
    end

    local function clampPosition(position)
        local maximum = getMaximumPosition()

        local x = math.clamp(
            position.X,
            0,
            maximum.X
        )

        local y = math.clamp(
            position.Y,
            0,
            maximum.Y
        )

        if direction == Enum.ScrollingDirection.X then
            y = 0
        elseif direction == Enum.ScrollingDirection.Y then
            x = 0
        end

        return Vector2.new(x, y)
    end

    local function updateScrollbar()
        instance.ScrollBarThickness = scrollbarVisible
            and scrollbarThickness
            or 0

        instance.ScrollBarImageColor3 = scrollbarColor
    end

    local scrolling = false
    local scrollGeneration = 0

    local scrollEndDelay = options.ScrollEndDelay or 0.15

    local previousPosition = instance.CanvasPosition

    local function handleScroll()
        local position = instance.CanvasPosition

        if position == previousPosition then
            return
        end

        local previous = previousPosition

        previousPosition = position

        if not scrolling then
            scrolling = true

            component.OnScrollStart:Fire(previous)
        end

        scrollGeneration += 1

        local generation = scrollGeneration

        component.OnScrolled:Fire(position, previous)
        component.OnChanged:Fire(position, previous)

        task.delay(scrollEndDelay, function()
            if component:IsDestroyed()
                or component._destroying
                or generation ~= scrollGeneration then

                return
            end

            scrolling = false

            component.OnScrollEnd:Fire(
                instance.CanvasPosition
            )
        end)
    end

    component:Connect(
        instance:GetPropertyChangedSignal("CanvasPosition"),
        handleScroll
    )

    component:Connect(
        instance:GetPropertyChangedSignal("AbsoluteCanvasSize"),
        function()
            component.OnCanvasChanged:Fire(
                instance.AbsoluteCanvasSize
            )
        end
    )

    component:Connect(
        instance.ChildAdded,
        function(child)
            if child:IsA("GuiObject") then
                component.OnChildAdded:Fire(child)
            end
        end
    )

    component:Connect(
        instance.ChildRemoved,
        function(child)
            if child:IsA("GuiObject") then
                component.OnChildRemoved:Fire(child)
            end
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
                systems.Animation.Cancel(
                    instance,
                    "ScrollPanel"
                )

                component.OnHide:Fire()
            end
        end
    )

    component:Connect(instance.InputBegan, function(input)
        if systems.Input.IsPrimary(input)
            or input.UserInputType
                == Enum.UserInputType.MouseWheel then

            systems.Animation.Cancel(
                instance,
                "ScrollPanel"
            )
        end
    end)

    component:Connect(instance.InputChanged, function(input)
        if input.UserInputType
            == Enum.UserInputType.MouseWheel then

            systems.Animation.Cancel(
                instance,
                "ScrollPanel"
            )
        end
    end)

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetContainer()
        return container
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

    function component:Contains(child)
        return container:Contains(child)
    end

    function component:Count()
        return container:Count()
    end

    function component:IsEmpty()
        return container:IsEmpty()
    end

    function component:Clear(shouldDestroy)
        container:Clear(shouldDestroy)

        self:ScrollTo(Vector2.zero, false)

        return self
    end

    function component:SetLayout(layoutType, properties)
        properties = properties or {}

        systems.Layout.Remove(instance)

        if layoutType == "Vertical" then
            layout = systems.Layout.Vertical(
                instance,
                properties
            )

        elseif layoutType == "Horizontal" then
            layout = systems.Layout.Horizontal(
                instance,
                properties
            )

        elseif layoutType == "Grid" then
            layout = systems.Layout.Grid(
                instance,
                properties
            )

        elseif layoutType == "None" then
            layout = nil

        else
            error("Unknown scroll panel layout", 2)
        end

        return self
    end

    function component:GetLayout()
        return layout
    end

    function component:SetPadding(padding)
        systems.Layout.Padding(instance, padding)

        return self
    end

    function component:RemovePadding()
        systems.Layout.RemovePadding(instance)

        return self
    end

    function component:SetDirection(newDirection)
        assert(
            newDirection == Enum.ScrollingDirection.X
                or newDirection == Enum.ScrollingDirection.Y
                or newDirection == Enum.ScrollingDirection.XY,
            "Invalid scrolling direction"
        )

        direction = newDirection

        instance.ScrollingDirection = direction
        instance.AutomaticCanvasSize = getAutomaticSize()

        self:ScrollTo(instance.CanvasPosition, false)

        return self
    end

    function component:GetDirection()
        return direction
    end

    function component:SetAutomaticCanvas(enabled)
        automaticCanvas = enabled == true

        instance.AutomaticCanvasSize = getAutomaticSize()

        return self
    end

    function component:IsAutomaticCanvas()
        return automaticCanvas
    end

    function component:SetCanvasSize(size)
        assert(
            typeof(size) == "UDim2",
            "Expected a UDim2 canvas size"
        )

        instance.CanvasSize = size

        return self
    end

    function component:GetCanvasSize()
        return instance.CanvasSize
    end

    function component:GetAbsoluteCanvasSize()
        return instance.AbsoluteCanvasSize
    end

    function component:GetWindowSize()
        return instance.AbsoluteWindowSize
    end

    function component:GetScrollPosition()
        return instance.CanvasPosition
    end

    function component:GetMaximumScrollPosition()
        return getMaximumPosition()
    end

    function component:GetScrollPercentage()
        local position = instance.CanvasPosition
        local maximum = getMaximumPosition()

        return Vector2.new(
            maximum.X > 0
                and math.clamp(position.X / maximum.X, 0, 1)
                or 0,

            maximum.Y > 0
                and math.clamp(position.Y / maximum.Y, 0, 1)
                or 0
        )
    end

    function component:ScrollTo(position, animated)
        assert(
            typeof(position) == "Vector2",
            "Expected a Vector2 position"
        )

        position = clampPosition(position)

        systems.Animation.Cancel(
            instance,
            "ScrollPanel"
        )

        if animated == false
            or not theme.Animation.Enabled then

            instance.CanvasPosition = position
        else
            renderer.Animate(instance, {
                CanvasPosition = position
            }, {
                Channel = "ScrollPanel",

                Duration = options.ScrollDuration
                    or theme.Animation.Normal
            })
        end

        return self
    end

    function component:SetScrollPosition(position, animated)
        return self:ScrollTo(position, animated)
    end

    function component:ScrollBy(offset, animated)
        return self:ScrollTo(
            instance.CanvasPosition + offset,
            animated
        )
    end

    function component:ScrollToPercentage(percentage, animated)
        assert(
            typeof(percentage) == "Vector2",
            "Expected a Vector2 percentage"
        )

        local maximum = getMaximumPosition()

        return self:ScrollTo(Vector2.new(
            maximum.X * math.clamp(percentage.X, 0, 1),
            maximum.Y * math.clamp(percentage.Y, 0, 1)
        ), animated)
    end

    function component:ScrollToTop(animated)
        return self:ScrollTo(Vector2.new(
            instance.CanvasPosition.X,
            0
        ), animated)
    end

    function component:ScrollToBottom(animated)
        return self:ScrollTo(Vector2.new(
            instance.CanvasPosition.X,
            getMaximumPosition().Y
        ), animated)
    end

    function component:ScrollToLeft(animated)
        return self:ScrollTo(Vector2.new(
            0,
            instance.CanvasPosition.Y
        ), animated)
    end

    function component:ScrollToRight(animated)
        return self:ScrollTo(Vector2.new(
            getMaximumPosition().X,
            instance.CanvasPosition.Y
        ), animated)
    end

    function component:ScrollToChild(child, alignment, animated)
        local target = unwrap(child)

        assert(
            typeof(target) == "Instance"
                and target:IsA("GuiObject")
                and target:IsDescendantOf(instance),
            "Target must belong to the scroll panel"
        )

        alignment = alignment or "Nearest"

        local position = instance.CanvasPosition
        local window = instance.AbsoluteWindowSize

        local scale = 1
        local ancestor = instance

        while ancestor do
            for _, item in ipairs(ancestor:GetChildren()) do
                if item:IsA("UIScale") then
                    scale *= item.Scale
                end
            end

            ancestor = ancestor.Parent
        end

        scale = math.max(scale, 0.0001)

        local offset = (
            target.AbsolutePosition
                - instance.AbsolutePosition
        ) / scale

        local targetSize = target.AbsoluteSize / scale

        local function calculate(
            current,
            relative,
            size,
            viewport
        )
            if alignment == "Start" then
                return current + relative

            elseif alignment == "Center" then
                return current + relative
                    - (viewport - size) / 2

            elseif alignment == "End" then
                return current + relative
                    + size - viewport

            elseif alignment == "Nearest" then
                if relative < 0 then
                    return current + relative
                end

                if relative + size > viewport then
                    return current + relative
                        + size - viewport
                end

                return current
            end

            error("Invalid scroll alignment", 2)
        end

        return self:ScrollTo(Vector2.new(
            calculate(
                position.X,
                offset.X,
                targetSize.X,
                window.X
            ),

            calculate(
                position.Y,
                offset.Y,
                targetSize.Y,
                window.Y
            )
        ), animated)
    end

    function component:IsScrolling()
        return scrolling
    end

    function component:CanScroll()
        local maximum = getMaximumPosition()

        return (
            direction ~= Enum.ScrollingDirection.Y
                and maximum.X > 0
        ) or (
            direction ~= Enum.ScrollingDirection.X
                and maximum.Y > 0
        )
    end

    function component:IsAtTop(tolerance)
        return instance.CanvasPosition.Y
            <= (tolerance or 1)
    end

    function component:IsAtBottom(tolerance)
        return instance.CanvasPosition.Y
            >= getMaximumPosition().Y - (tolerance or 1)
    end

    function component:IsAtLeft(tolerance)
        return instance.CanvasPosition.X
            <= (tolerance or 1)
    end

    function component:IsAtRight(tolerance)
        return instance.CanvasPosition.X
            >= getMaximumPosition().X - (tolerance or 1)
    end

    function component:SetScrollbarVisible(visible)
        scrollbarVisible = visible == true

        updateScrollbar()

        return self
    end

    function component:IsScrollbarVisible()
        return scrollbarVisible
    end

    function component:SetScrollbarThickness(thickness)
        assert(
            type(thickness) == "number"
                and thickness >= 0
                and thickness < math.huge,
            "Invalid scrollbar thickness"
        )

        scrollbarThickness = thickness

        updateScrollbar()

        return self
    end

    function component:SetScrollbarColor(color)
        scrollbarColor = color

        updateScrollbar()

        return self
    end

    function component:SetScrollbarTransparency(transparency)
        instance.ScrollBarImageTransparency =
            math.clamp(transparency, 0, 1)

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

    function component:SetScrollingEnabled(enabled)
        instance.ScrollingEnabled =
            enabled == true and self:IsEnabled()

        return self
    end

    function component:IsScrollingEnabled()
        return instance.ScrollingEnabled
    end

    function component:Enable()
        baseEnable(self)

        instance.ScrollingEnabled = true

        return self
    end

    function component:Disable()
        baseDisable(self)

        instance.ScrollingEnabled = false

        systems.Animation.Cancel(
            instance,
            "ScrollPanel"
        )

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

        instance.CanvasSize = initialCanvasSize

        self:ScrollTo(initialPosition, false)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        scrollGeneration += 1

        self.OnDestroy:Fire()

        systems.Animation.CancelAll(instance)

        self:DisconnectAll()

        container:Clear(true)

        cleanup:Destroy()

        baseDestroy(self)
    end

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

    updateScrollbar()

    task.defer(function()
        if not component:IsDestroyed()
            and not component._destroying then

            component:ScrollTo(initialPosition, false)
        end
    end)

    return component
end

return ScrollPanel
