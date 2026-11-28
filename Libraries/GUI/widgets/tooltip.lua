local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")

local Tooltip = {}

function Tooltip.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Tooltip",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local function unwrap(target)
        if type(target) == "table" then
            return target:GetInstance()
        end

        return target
    end

    local target = unwrap(options.Target or parent)

    assert(
        typeof(target) == "Instance"
            and target:IsA("GuiObject"),
        "Tooltip requires a GuiObject target"
    )

    local screen = target:FindFirstAncestorWhichIsA(
        "ScreenGui"
    )

    assert(screen, "Tooltip target requires a ScreenGui")

    local initialText = tostring(options.Text or "")

    local delay = options.Delay or 0.5
    local hideDelay = options.HideDelay or 0

    local maxWidth = options.MaxWidth or 260
    local padding = options.Padding or 8

    local offset = options.Offset or Vector2.new(12, 16)

    local followCursor = options.FollowCursor ~= false
    local placement = options.Placement or "Bottom"

    local backgroundColor = options.BackgroundColor
        or colors.Surface

    local backgroundTransparency =
        options.BackgroundTransparency or 0

    local textColor = options.TextColor or colors.Text
    local textSize = options.TextSize or typography.Normal
    local font = options.Font or typography.Font

    local shown = false
    local hovered = false
    local focused = false

    local generation = 0
    local positionConnection = nil

    local validPlacements = {
        Top = true,
        Bottom = true,
        Left = true,
        Right = true
    }

    assert(
        validPlacements[placement],
        "Invalid tooltip placement"
    )

    local instance = renderer.Box(screen, {
        Name = options.Name or "DawnTooltip",

        Size = UDim2.fromOffset(100, 30),

        BackgroundColor3 = backgroundColor,
        BackgroundTransparency = 1,

        BorderSizePixel = 0,

        Active = false,
        Interactable = false,
        Selectable = false,

        Visible = false,

        ZIndex = options.ZIndex or 1000
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()
    local targetCleanup = renderer.CreateCleanup()

    cleanup:Add(targetCleanup)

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

        Transparency = 1,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local label = renderer.Text(instance, {
        Name = "Text",

        Position = UDim2.fromOffset(
            padding,
            padding
        ),

        Size = UDim2.new(
            1, -padding * 2,
            1, -padding * 2
        ),

        BackgroundTransparency = 1,

        Text = initialText,
        TextColor3 = textColor,
        TextTransparency = 1,

        TextSize = textSize,
        Font = font,

        TextWrapped = true,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,

        Active = false,
        Interactable = false,

        ZIndex = instance.ZIndex + 1
    })

    local eventNames = {
        "OnChanged",
        "OnShow",
        "OnHide",
        "OnTargetChanged",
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

    local function getScreenSize()
        return screen.AbsoluteSize
    end

    local function isTargetAvailable()
        if not target or not target.Parent then
            return false
        end

        local ancestor = target

        while ancestor do
            if ancestor:IsA("GuiObject") then
                if not ancestor.Visible
                    or not ancestor.Interactable then

                    return false
                end

            elseif ancestor:IsA("ScreenGui") then
                if not ancestor.Enabled then
                    return false
                end
            end

            ancestor = ancestor.Parent
        end

        return systems.Clipping.IsVisible(target)
    end

    local function updateSize()
        local screenSize = getScreenSize()

        local availableWidth = math.max(
            1,
            math.min(maxWidth, screenSize.X - 8)
                - padding * 2
        )

        local bounds = TextService:GetTextSize(
            label.Text,
            textSize,
            font,
            Vector2.new(availableWidth, 10000)
        )

        instance.Size = UDim2.fromOffset(
            math.ceil(bounds.X) + padding * 2,
            math.ceil(bounds.Y) + padding * 2
        )

        label.Position = UDim2.fromOffset(
            padding,
            padding
        )

        label.Size = UDim2.new(
            1, -padding * 2,
            1, -padding * 2
        )
    end

    local function getCursorPosition()
        local position =
            UserInputService:GetMouseLocation()

        if not screen.IgnoreGuiInset then
            local inset = GuiService:GetGuiInset()

            position -= inset
        end

        return position
    end

    local function updatePosition()
        if not target or not target.Parent then
            return
        end

        local screenSize = getScreenSize()

        local tooltipSize = Vector2.new(
            instance.Size.X.Offset,
            instance.Size.Y.Offset
        )

        local position

        if followCursor and hovered then
            position = getCursorPosition() + offset

            if position.X + tooltipSize.X
                > screenSize.X then

                position = Vector2.new(
                    position.X
                        - tooltipSize.X
                        - offset.X * 2,
                    position.Y
                )
            end

            if position.Y + tooltipSize.Y
                > screenSize.Y then

                position = Vector2.new(
                    position.X,
                    position.Y
                        - tooltipSize.Y
                        - offset.Y * 2
                )
            end
        else
            local origin = target.AbsolutePosition
            local size = target.AbsoluteSize

            local gap = options.Gap or 6

            if placement == "Top" then
                position = Vector2.new(
                    origin.X
                        + (size.X - tooltipSize.X) / 2,

                    origin.Y - tooltipSize.Y - gap
                )

            elseif placement == "Bottom" then
                position = Vector2.new(
                    origin.X
                        + (size.X - tooltipSize.X) / 2,

                    origin.Y + size.Y + gap
                )

            elseif placement == "Left" then
                position = Vector2.new(
                    origin.X - tooltipSize.X - gap,

                    origin.Y
                        + (size.Y - tooltipSize.Y) / 2
                )

            else
                position = Vector2.new(
                    origin.X + size.X + gap,

                    origin.Y
                        + (size.Y - tooltipSize.Y) / 2
                )
            end
        end

        position = Vector2.new(
            math.clamp(
                position.X,
                0,
                math.max(
                    0,
                    screenSize.X - tooltipSize.X
                )
            ),

            math.clamp(
                position.Y,
                0,
                math.max(
                    0,
                    screenSize.Y - tooltipSize.Y
                )
            )
        )

        instance.Position = UDim2.fromOffset(
            position.X,
            position.Y
        )
    end

    local function animate(
        object,
        properties,
        instant,
        callback
    )
        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(
                object,
                "Tooltip"
            )

            renderer.ApplyProperties(
                object,
                properties
            )

            if callback then
                callback()
            end
        else
            renderer.Animate(object, properties, {
                Channel = "Tooltip",

                Duration = options.AnimationDuration
                    or theme.Animation.Fast,

                OnComplete = callback
            })
        end
    end

    local function stopTracking()
        if positionConnection then
            positionConnection:Disconnect()

            positionConnection = nil
        end
    end

    local function startTracking()
        stopTracking()

        positionConnection =
            RunService.RenderStepped:Connect(function()
                if component:IsDestroyed()
                    or component._destroying then

                    stopTracking()

                    return
                end

                if not isTargetAvailable() then
                    component:Hide(true)

                    return
                end

                updatePosition()
            end)
    end

    local function scheduleShow()
        generation += 1

        local current = generation

        task.delay(delay, function()
            if component:IsDestroyed()
                or component._destroying
                or generation ~= current then

                return
            end

            if (hovered or focused)
                and component:IsEnabled()
                and isTargetAvailable() then

                component:Show()
            end
        end)
    end

    local function scheduleHide()
        generation += 1

        local current = generation

        if hideDelay <= 0 then
            component:Hide()

            return
        end

        task.delay(hideDelay, function()
            if component:IsDestroyed()
                or component._destroying
                or generation ~= current then

                return
            end

            if not hovered and not focused then
                component:Hide()
            end
        end)
    end

    local function bindTarget()
        targetCleanup:Clean()

        targetCleanup:Add(target.MouseEnter:Connect(
            function()
                hovered = true

                scheduleShow()
            end
        ))

        targetCleanup:Add(target.MouseLeave:Connect(
            function()
                hovered = false

                if not focused then
                    scheduleHide()
                end
            end
        ))

        targetCleanup:Add(target.SelectionGained:Connect(
            function()
                focused = true

                scheduleShow()
            end
        ))

        targetCleanup:Add(target.SelectionLost:Connect(
            function()
                focused = false

                if not hovered then
                    scheduleHide()
                end
            end
        ))

        targetCleanup:Add(
            target:GetPropertyChangedSignal("Visible")
                :Connect(function()
                    if not target.Visible then
                        hovered = false
                        focused = false

                        component:Hide(true)
                    end
                end)
        )

        targetCleanup:Add(
            target:GetPropertyChangedSignal("Interactable")
                :Connect(function()
                    if not target.Interactable then
                        hovered = false
                        focused = false

                        component:Hide(true)
                    end
                end)
        )

        targetCleanup:Add(target.Destroying:Connect(
            function()
                component:Destroy()
            end
        ))
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:Show(instant)
        generation += 1

        if shown
            or not self:IsEnabled()
            or label.Text == ""
            or not isTargetAvailable() then

            return self
        end

        shown = true

        updateSize()
        updatePosition()

        instance.Visible = true

        animate(instance, {
            BackgroundTransparency =
                backgroundTransparency
        }, instant)

        animate(label, {
            TextTransparency = 0
        }, instant)

        animate(stroke, {
            Transparency = 0
        }, instant)

        startTracking()

        self.OnShow:Fire()

        return self
    end

    function component:Hide(instant)
        generation += 1

        local wasShown = shown

        shown = false

        stopTracking()

        if not instance.Visible then
            return self
        end

        animate(label, {
            TextTransparency = 1
        }, instant)

        animate(stroke, {
            Transparency = 1
        }, instant)

        animate(instance, {
            BackgroundTransparency = 1
        }, instant, function()
            if not shown and not self:IsDestroyed() then
                instance.Visible = false
            end
        end)

        if wasShown then
            self.OnHide:Fire()
        end

        return self
    end

    function component:IsVisible()
        return not self:IsDestroyed() and shown
    end

    function component:SetText(text, silent)
        text = tostring(text)

        local previous = label.Text

        label.Text = text

        updateSize()

        if shown then
            if text == "" then
                self:Hide()
            else
                updatePosition()
            end
        end

        if not silent and text ~= previous then
            self.OnChanged:Fire(text, previous)
        end

        return self
    end

    function component:GetText()
        return label.Text
    end

    function component:SetTarget(newTarget)
        newTarget = unwrap(newTarget)

        assert(
            typeof(newTarget) == "Instance"
                and newTarget:IsA("GuiObject"),
            "Expected a GuiObject target"
        )

        local newScreen =
            newTarget:FindFirstAncestorWhichIsA(
                "ScreenGui"
            )

        assert(
            newScreen,
            "Tooltip target requires a ScreenGui"
        )

        if newTarget == target then
            return self
        end

        local previous = target

        self:Hide(true)

        hovered = false
        focused = false

        target = newTarget
        screen = newScreen

        instance.Parent = screen

        bindTarget()

        self.OnTargetChanged:Fire(
            target,
            previous
        )

        return self
    end

    function component:GetTarget()
        return target
    end

    function component:SetDelay(seconds)
        assert(
            type(seconds) == "number"
                and seconds >= 0
                and seconds < math.huge,
            "Invalid tooltip delay"
        )

        delay = seconds

        if not shown and (hovered or focused) then
            scheduleShow()
        end

        return self
    end

    function component:GetDelay()
        return delay
    end

    function component:SetHideDelay(seconds)
        assert(
            type(seconds) == "number"
                and seconds >= 0
                and seconds < math.huge,
            "Invalid tooltip hide delay"
        )

        hideDelay = seconds

        return self
    end

    function component:SetFollowCursor(enabled)
        followCursor = enabled == true

        if shown then
            updatePosition()
        end

        return self
    end

    function component:IsFollowingCursor()
        return followCursor
    end

    function component:SetPlacement(value)
        assert(
            validPlacements[value],
            "Invalid tooltip placement"
        )

        placement = value

        if shown then
            updatePosition()
        end

        return self
    end

    function component:GetPlacement()
        return placement
    end

    function component:SetOffset(value)
        assert(
            typeof(value) == "Vector2",
            "Expected a Vector2 offset"
        )

        offset = value

        if shown then
            updatePosition()
        end

        return self
    end

    function component:SetMaxWidth(width)
        assert(
            type(width) == "number"
                and width > 0
                and width < math.huge,
            "Invalid tooltip width"
        )

        maxWidth = width

        updateSize()

        if shown then
            updatePosition()
        end

        return self
    end

    function component:SetPadding(value)
        assert(
            type(value) == "number"
                and value >= 0
                and value < math.huge,
            "Invalid tooltip padding"
        )

        padding = value

        updateSize()

        if shown then
            updatePosition()
        end

        return self
    end

    function component:SetTextSize(size)
        assert(
            type(size) == "number"
                and size > 0
                and size < math.huge,
            "Invalid text size"
        )

        textSize = size

        label.TextSize = size

        updateSize()

        return self
    end

    function component:SetFont(value)
        font = value

        label.Font = value

        updateSize()

        return self
    end

    function component:SetTextColor(color)
        textColor = color

        label.TextColor3 = color

        return self
    end

    function component:SetBackgroundColor(color)
        backgroundColor = color

        instance.BackgroundColor3 = color

        return self
    end

    function component:SetBackgroundTransparency(value)
        backgroundTransparency = math.clamp(
            value,
            0,
            1
        )

        if shown then
            animate(instance, {
                BackgroundTransparency =
                    backgroundTransparency
            }, true)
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

    function component:Enable()
        baseEnable(self)

        instance.Interactable = false

        if hovered or focused then
            scheduleShow()
        end

        return self
    end

    function component:Disable()
        baseDisable(self)

        self:Hide(true)

        return self
    end

    function component:SetEnabled(enabled)
        if enabled then
            return self:Enable()
        end

        return self:Disable()
    end

    function component:Reset(silent)
        baseReset(self)

        self:Hide(true)
        self:SetText(initialText, silent)

        delay = options.Delay or 0.5
        hideDelay = options.HideDelay or 0

        followCursor = options.FollowCursor ~= false
        placement = options.Placement or "Bottom"

        offset = options.Offset
            or Vector2.new(12, 16)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        generation += 1

        stopTracking()

        self.OnDestroy:Fire()

        systems.Animation.CancelAll(instance)
        systems.Animation.CancelAll(label)
        systems.Animation.CancelAll(stroke)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    bindTarget()

    updateSize()

    return component
end

return Tooltip
