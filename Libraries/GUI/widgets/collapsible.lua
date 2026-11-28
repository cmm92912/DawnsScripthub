local Collapsible = {}

function Collapsible.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Collapsible",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local expanded = options.Expanded ~= false
    local initialExpanded = expanded

    local hovered = false
    local focused = false

    local headerHeight = options.HeaderHeight
        or dimensions.WidgetHeight

    local spacing = options.Spacing
        or dimensions.Spacing

    local padding = options.Padding or dimensions.Padding

    local automaticHeight =
        options.AutomaticHeight ~= false

    local contentHeight = options.ContentHeight or 100

    local animationDuration = options.AnimationDuration
        or theme.Animation.Normal

    local headerColor = options.HeaderColor
        or colors.Surface

    local hoverColor = options.HoverColor
        or colors.SurfaceHover

    local textColor = options.TextColor
        or colors.Text

    local initialTitle = options.Text or "Section"

    local initialSize = options.Size
        or UDim2.new(1, 0, 0, headerHeight)

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnCollapsible",

        Size = UDim2.new(
            initialSize.X.Scale,
            initialSize.X.Offset,
            0,
            headerHeight
        ),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundColor3 = options.BackgroundColor
            or colors.Background,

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
    local layoutCleanup = renderer.CreateCleanup()

    cleanup:Add(layoutCleanup)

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

    local header = renderer.TextButton(instance, {
        Name = "Header",

        Size = UDim2.new(1, 0, 0, headerHeight),

        BackgroundColor3 = headerColor,

        BorderSizePixel = 0,

        Text = "",

        AutoButtonColor = false,

        ZIndex = instance.ZIndex + 1
    })

    if options.CornerRadius ~= false then
        renderer.Corner(
            header,
            options.CornerRadius
                or dimensions.CornerRadius
        )
    end

    local title = renderer.Text(header, {
        Name = "Title",

        Position = UDim2.fromOffset(12, 0),

        Size = UDim2.new(
            1, -44,
            1, 0
        ),

        BackgroundTransparency = 1,

        Text = initialTitle,
        TextColor3 = textColor,

        TextSize = options.TextSize
            or typography.Normal,

        Font = options.Font
            or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,

        ZIndex = header.ZIndex + 1
    })

    local arrow = renderer.Text(header, {
        Name = "Arrow",

        AnchorPoint = Vector2.new(1, 0.5),

        Position = UDim2.new(
            1, -8,
            0.5, 0
        ),

        Size = UDim2.fromOffset(20, 20),

        BackgroundTransparency = 1,

        Text = "›",

        TextColor3 = colors.TextSecondary,
        TextSize = 22,

        Font = Enum.Font.GothamBold,

        Rotation = expanded and 90 or 0,

        ZIndex = header.ZIndex + 1
    })

    local content = renderer.Box(instance, {
        Name = "Content",

        Position = UDim2.fromOffset(
            0,
            headerHeight
        ),

        Size = UDim2.new(1, 0, 0, 0),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Visible = expanded,

        ClipsDescendants = true,

        ZIndex = instance.ZIndex + 1
    })

    local body = renderer.Box(content, {
        Name = "Body",

        Size = UDim2.new(1, 0, 0, 0),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        ZIndex = content.ZIndex + 1
    })

    local container = systems.Container.new(body)

    local layout = nil
    local paddingInstance = nil

    local transitionGeneration = 0

    local eventNames = {
        "OnClick",
        "OnRightClick",
        "OnChanged",
        "OnExpanded",
        "OnCollapsed",
        "OnTransitionCompleted",
        "OnContentHeightChanged",
        "OnChildAdded",
        "OnChildRemoved",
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

    local function getScale()
        local scale = 1
        local ancestor = body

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

    local function getPaddingHeight()
        if not paddingInstance then
            return 0
        end

        local height = body.AbsoluteSize.Y / getScale()

        local top = paddingInstance.PaddingTop
        local bottom = paddingInstance.PaddingBottom

        return top.Offset
            + bottom.Offset
            + height * (top.Scale + bottom.Scale)
    end

    local function calculateContentHeight()
        if not automaticHeight then
            return contentHeight
        end

        local scale = getScale()

        if layout then
            return math.max(
                0,
                layout.AbsoluteContentSize.Y / scale
                    + getPaddingHeight()
            )
        end

        local height = 0

        for _, child in ipairs(body:GetChildren()) do
            if child:IsA("GuiObject")
                and child.Visible then

                local bottom =
                    child.AbsolutePosition.Y
                    - body.AbsolutePosition.Y
                    + child.AbsoluteSize.Y

                height = math.max(
                    height,
                    bottom / scale
                )
            end
        end

        return height + getPaddingHeight()
    end

    local function getExpandedHeight()
        return headerHeight + calculateContentHeight()
    end

    local function cancelAnimations()
        systems.Animation.Cancel(
            instance,
            "CollapsibleSize"
        )

        systems.Animation.Cancel(
            content,
            "CollapsibleContent"
        )

        systems.Animation.Cancel(
            arrow,
            "CollapsibleArrow"
        )
    end

    local function updateHeader(instant)
        local enabled = component:IsEnabled()

        local background = headerColor

        if hovered and enabled then
            background = hoverColor
        end

        header.Interactable = enabled

        title.TextColor3 = enabled
            and textColor
            or colors.TextDisabled

        arrow.TextColor3 = enabled
            and (
                focused
                    and colors.Accent
                    or colors.TextSecondary
            )
            or colors.TextDisabled

        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(
                header,
                "CollapsibleHeader"
            )

            header.BackgroundColor3 = background
        else
            renderer.Animate(header, {
                BackgroundColor3 = background
            }, {
                Channel = "CollapsibleHeader",
                Duration = theme.Animation.Fast
            })
        end
    end

    local function updateGeometry(instant, notify)
        if component:IsDestroyed()
            or component._destroying then

            return
        end

        transitionGeneration += 1

        local generation = transitionGeneration

        cancelAnimations()

        local fullHeight = calculateContentHeight()

        body.Size = UDim2.new(
            1, 0,
            0, fullHeight
        )

        local visibleHeight = expanded
            and fullHeight
            or 0

        local targetSize = UDim2.new(
            instance.Size.X.Scale,
            instance.Size.X.Offset,
            0,
            headerHeight + visibleHeight
        )

        local targetContentSize = UDim2.new(
            1, 0,
            0, visibleHeight
        )

        local targetRotation = expanded and 90 or 0

        if expanded then
            content.Visible = true
        end

        local function completed()
            if component:IsDestroyed()
                or component._destroying
                or transitionGeneration ~= generation then

                return
            end

            content.Visible = expanded

            if notify then
                component.OnTransitionCompleted:Fire(
                    expanded
                )
            end
        end

        if instant
            or not instance.Visible
            or not theme.Animation.Enabled
            or not systems.Animation.IsEnabled()
            or animationDuration <= 0 then

            instance.Size = targetSize

            content.Size = targetContentSize

            arrow.Rotation = targetRotation

            completed()

            return
        end

        renderer.Animate(content, {
            Size = targetContentSize
        }, {
            Channel = "CollapsibleContent",
            Duration = animationDuration
        })

        renderer.Animate(arrow, {
            Rotation = targetRotation
        }, {
            Channel = "CollapsibleArrow",
            Duration = animationDuration
        })

        renderer.Animate(instance, {
            Size = targetSize
        }, {
            Channel = "CollapsibleSize",
            Duration = animationDuration,
            OnComplete = completed
        })
    end

    local previousHeight = nil
    local refreshQueued = false

    local function refreshContent()
        if refreshQueued
            or component:IsDestroyed()
            or component._destroying then

            return
        end

        refreshQueued = true

        task.defer(function()
            refreshQueued = false

            if component:IsDestroyed()
                or component._destroying then

                return
            end

            local height = calculateContentHeight()

            if previousHeight ~= nil
                and math.abs(height - previousHeight) < 0.5 then

                return
            end

            local previous = previousHeight

            previousHeight = height

            updateGeometry(true, false)

            component.OnContentHeightChanged:Fire(
                height,
                previous
            )
        end)
    end

    local function bindLayout()
        layoutCleanup:Clean()

        if layout then
            layoutCleanup:Add(
                layout:GetPropertyChangedSignal(
                    "AbsoluteContentSize"
                ):Connect(refreshContent)
            )
        end

        if paddingInstance then
            layoutCleanup:Add(
                paddingInstance.Changed:Connect(
                    refreshContent
                )
            )
        end
    end

    local childConnections = {}

    local function bindChild(child)
        if not child:IsA("GuiObject")
            or childConnections[child] then

            return
        end

        local childCleanup = renderer.CreateCleanup()

        childConnections[child] = childCleanup

        childCleanup:Add(
            child:GetPropertyChangedSignal("AbsoluteSize")
                :Connect(refreshContent)
        )

        childCleanup:Add(
            child:GetPropertyChangedSignal("Position")
                :Connect(refreshContent)
        )

        childCleanup:Add(
            child:GetPropertyChangedSignal("Visible")
                :Connect(refreshContent)
        )
    end

    local function unbindChild(child)
        local childCleanup = childConnections[child]

        if childCleanup then
            childCleanup:Destroy()

            childConnections[child] = nil
        end
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:SetExpanded(value, silent, instant)
        value = value == true

        if expanded == value then
            return false
        end

        local previous = expanded

        expanded = value

        updateGeometry(instant, not silent)

        if not silent then
            self.OnChanged:Fire(
                expanded,
                previous
            )

            if expanded then
                self.OnExpanded:Fire()
            else
                self.OnCollapsed:Fire()
            end
        end

        return true
    end

    function component:IsExpanded()
        return expanded
    end

    function component:IsCollapsed()
        return not expanded
    end

    function component:Expand(silent, instant)
        return self:SetExpanded(
            true,
            silent,
            instant
        )
    end

    function component:Collapse(silent, instant)
        return self:SetExpanded(
            false,
            silent,
            instant
        )
    end

    function component:Toggle(silent, instant)
        return self:SetExpanded(
            not expanded,
            silent,
            instant
        )
    end

    function component:GetValue()
        return expanded
    end

    function component:SetValue(value, silent)
        return self:SetExpanded(value, silent)
    end

    function component:IsAnimating()
        return systems.Animation.IsPlaying(
            instance,
            "CollapsibleSize"
        )
    end

    function component:GetContainer()
        return container
    end

    function component:GetContent()
        return body
    end

    function component:GetHeader()
        return header
    end

    function component:Add(child, name)
        container:Add(child, name)

        refreshContent()

        return child
    end

    function component:Remove(child, shouldDestroy)
        local result = container:Remove(
            child,
            shouldDestroy
        )

        refreshContent()

        return result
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

        refreshContent()

        return self
    end

    function component:SetLayout(layoutType, properties)
        assert(
            layoutType == "Vertical"
                or layoutType == "Horizontal"
                or layoutType == "Grid"
                or layoutType == "None",
            "Invalid collapsible layout"
        )

        layoutCleanup:Clean()

        systems.Layout.Remove(body)

        properties = properties or {
            Spacing = spacing
        }

        if layoutType == "Vertical" then
            layout = systems.Layout.Vertical(
                body,
                properties
            )

        elseif layoutType == "Horizontal" then
            layout = systems.Layout.Horizontal(
                body,
                properties
            )

        elseif layoutType == "Grid" then
            layout = systems.Layout.Grid(
                body,
                properties
            )
        else
            layout = nil
        end

        bindLayout()

        refreshContent()

        return self
    end

    function component:GetLayout()
        return layout
    end

    function component:SetPadding(value)
        padding = value

        paddingInstance = systems.Layout.Padding(
            body,
            value
        )

        bindLayout()

        refreshContent()

        return self
    end

    function component:RemovePadding()
        systems.Layout.RemovePadding(body)

        paddingInstance = nil

        bindLayout()

        refreshContent()

        return self
    end

    function component:SetAutomaticHeight(enabled)
        automaticHeight = enabled == true

        refreshContent()

        return self
    end

    function component:IsAutomaticHeight()
        return automaticHeight
    end

    function component:SetContentHeight(height)
        assert(
            type(height) == "number"
                and height >= 0
                and height < math.huge,
            "Invalid content height"
        )

        contentHeight = height

        automaticHeight = false

        refreshContent()

        return self
    end

    function component:GetContentHeight()
        return calculateContentHeight()
    end

    function component:GetExpandedHeight()
        return getExpandedHeight()
    end

    function component:SetHeaderHeight(height)
        assert(
            type(height) == "number"
                and height > 0
                and height < math.huge,
            "Invalid header height"
        )

        headerHeight = height

        header.Size = UDim2.new(
            1, 0,
            0, height
        )

        content.Position = UDim2.fromOffset(
            0,
            height
        )

        updateGeometry(true, false)

        return self
    end

    function component:GetHeaderHeight()
        return headerHeight
    end

    function component:SetText(text)
        title.Text = tostring(text)

        return self
    end

    function component:GetText()
        return title.Text
    end

    function component:SetHeaderColor(color)
        headerColor = color

        updateHeader(true)

        return self
    end

    function component:SetHoverColor(color)
        hoverColor = color

        updateHeader(true)

        return self
    end

    function component:SetTextColor(color)
        textColor = color

        updateHeader(true)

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

    function component:Refresh(instant)
        previousHeight = calculateContentHeight()

        updateGeometry(instant, false)

        return self
    end

    function component:Enable()
        baseEnable(self)

        updateHeader(true)

        return self
    end

    function component:Disable()
        baseDisable(self)

        hovered = false
        focused = false

        updateHeader(true)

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

        title.Text = initialTitle

        self:SetExpanded(
            initialExpanded,
            silent,
            true
        )

        self:Refresh(true)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        transitionGeneration += 1

        self.OnDestroy:Fire()

        cancelAnimations()

        systems.Animation.CancelAll(header)

        systems.Focus.Unregister(header)

        self:DisconnectAll()

        for _, childCleanup in pairs(childConnections) do
            childCleanup:Destroy()
        end

        table.clear(childConnections)

        cleanup:Destroy()

        container:Clear(true)

        baseDestroy(self)
    end

    component:Connect(header.Activated, function()
        if not component:IsEnabled() then
            return
        end

        component.OnClick:Fire()

        component:Toggle()
    end)

    component:Connect(header.MouseButton2Click, function()
        if component:IsEnabled() then
            component.OnRightClick:Fire()
        end
    end)

    component:Connect(header.MouseEnter, function()
        hovered = true

        updateHeader()

        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(header.MouseLeave, function()
        hovered = false

        updateHeader()

        if component:IsEnabled() then
            component.OnHoverExit:Fire()
        end
    end)

    component:Connect(header.SelectionGained, function()
        focused = true

        updateHeader()

        component.OnFocus:Fire()
    end)

    component:Connect(header.SelectionLost, function()
        focused = false

        updateHeader()

        component.OnFocusLost:Fire()
    end)

    component:Connect(body.ChildAdded, function(child)
        if child:IsA("GuiObject") then
            bindChild(child)

            refreshContent()

            component.OnChildAdded:Fire(child)
        end
    end)

    component:Connect(body.ChildRemoved, function(child)
        if child:IsA("GuiObject") then
            unbindChild(child)

            refreshContent()

            component.OnChildRemoved:Fire(child)
        end
    end)

    component:Connect(
        body:GetPropertyChangedSignal("AbsoluteSize"),
        refreshContent
    )

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component:Refresh(true)

                component.OnShow:Fire()
            else
                updateGeometry(true, false)

                component.OnHide:Fire()
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    component:SetLayout(
        options.Layout or "Vertical",
        options.LayoutProperties
    )

    if options.Padding ~= false then
        component:SetPadding(padding)
    end

    systems.Focus.Register(header)

    updateHeader(true)

    component:Refresh(true)

    refreshContent()

    return component
end

return Collapsible
