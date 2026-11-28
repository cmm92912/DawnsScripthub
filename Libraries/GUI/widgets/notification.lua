local RunService = game:GetService("RunService")

local Notification = {}

local hosts = setmetatable({}, {
    __mode = "k"
})

local validPlacements = {
    TopLeft = true,
    TopRight = true,
    BottomLeft = true,
    BottomRight = true,
    TopCenter = true,
    BottomCenter = true
}

local function getHost(renderer, screen, placement)
    local screenHosts = hosts[screen]

    if not screenHosts then
        screenHosts = {}

        hosts[screen] = screenHosts
    end

    local existing = screenHosts[placement]

    if existing and existing.Instance.Parent then
        return existing
    end

    local top = placement:find("Top") ~= nil
    local left = placement:find("Left") ~= nil
    local center = placement:find("Center") ~= nil

    local x = center and 0.5 or (left and 0 or 1)
    local y = top and 0 or 1

    local host = renderer.Box(screen, {
        Name = "DawnNotifications_" .. placement,

        AnchorPoint = Vector2.new(x, y),

        Position = UDim2.new(
            x,
            center and 0 or (left and 12 or -12),
            y,
            top and 12 or -12
        ),

        Size = UDim2.new(
            0, 360,
            1, -24
        ),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        ZIndex = 500
    })

    renderer.ListLayout(host, {
        FillDirection = Enum.FillDirection.Vertical,

        HorizontalAlignment =
            Enum.HorizontalAlignment.Center,

        VerticalAlignment = top
            and Enum.VerticalAlignment.Top
            or Enum.VerticalAlignment.Bottom,

        SortOrder = Enum.SortOrder.LayoutOrder,

        Padding = UDim.new(0, 8)
    })

    local record = {
        Instance = host,
        Notifications = {},
        NextOrder = 0,
        Placement = placement,
        Screen = screen
    }

    screenHosts[placement] = record

    return record
end

local function releaseHost(host, component)
    local index = table.find(
        host.Notifications,
        component
    )

    if index then
        table.remove(host.Notifications, index)
    end

    if #host.Notifications == 0 then
        local screenHosts = hosts[host.Screen]

        if screenHosts then
            screenHosts[host.Placement] = nil

            if next(screenHosts) == nil then
                hosts[host.Screen] = nil
            end
        end

        host.Instance:Destroy()
    end
end

function Notification.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Notification",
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

    assert(
        screen,
        "Notification requires a ScreenGui"
    )

    local placement = options.Placement
        or "BottomRight"

    assert(
        validPlacements[placement],
        "Invalid notification placement"
    )

    local typeColors = {
        Info = colors.Accent,
        Success = colors.Success,
        Warning = colors.Warning,
        Error = colors.Error
    }

    local typeIcons = {
        Info = "i",
        Success = "✓",
        Warning = "!",
        Error = "×"
    }

    local notificationType = options.Type or "Info"

    assert(
        typeColors[notificationType],
        "Invalid notification type"
    )

    local duration = options.Duration or 5

    assert(
        type(duration) == "number"
            and duration >= 0
            and duration < math.huge,
        "Invalid notification duration"
    )

    local remaining = duration

    local autoDismiss = options.AutoDismiss ~= false
    local pauseOnHover = options.PauseOnHover ~= false

    local dismissible = options.Dismissible ~= false
    local showProgress = options.ShowProgress ~= false

    local paused = false
    local hovered = false
    local closing = false
    local closed = false

    local timerConnection = nil

    local accentColor = options.AccentColor
        or typeColors[notificationType]

    local animationDuration = options.AnimationDuration
        or theme.Animation.Normal

    local initialTitle = options.Title or notificationType
    local initialText = options.Text or ""

    local actionCallback = options.Action
    local actionText = options.ActionText or "Open"

    local closeOnAction =
        options.CloseOnAction ~= false

    local host = getHost(
        renderer,
        screen,
        placement
    )

    host.NextOrder += 1

    local instance = renderer.Box(host.Instance, {
        Name = options.Name or "DawnNotification",

        Size = UDim2.new(1, 0, 0, 0),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        ClipsDescendants = true,

        LayoutOrder = host.NextOrder,

        ZIndex = host.Instance.ZIndex + 1,

        Visible = options.Visible ~= false
    })

    local component = renderer.Wrap(instance)
    local cleanup = renderer.CreateCleanup()

    table.insert(
        host.Notifications,
        component
    )

    local width = options.Width or 360

    local card = renderer.Box(instance, {
        Name = "Card",

        Size = UDim2.new(1, 0, 0, 100),

        Position = UDim2.fromOffset(0, 0),

        BackgroundColor3 = options.BackgroundColor
            or colors.Surface,

        BackgroundTransparency =
            options.BackgroundTransparency or 0,

        BorderSizePixel = 0,

        ClipsDescendants = true,

        ZIndex = instance.ZIndex + 1
    })

    if options.CornerRadius ~= false then
        renderer.Corner(
            card,
            options.CornerRadius
                or dimensions.CornerRadius
        )
    end

    local stroke = renderer.Stroke(card, {
        Color = options.BorderColor or colors.Border,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness,

        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local accent = renderer.Box(card, {
        Name = "Accent",

        Size = UDim2.new(0, 4, 1, 0),

        BackgroundColor3 = accentColor,
        BorderSizePixel = 0,

        ZIndex = card.ZIndex + 1
    })

    local icon = renderer.Text(card, {
        Name = "Icon",

        Position = UDim2.fromOffset(12, 10),

        Size = UDim2.fromOffset(26, 26),

        BackgroundTransparency = 1,

        Text = options.Icon
            or typeIcons[notificationType],

        TextColor3 = accentColor,
        TextSize = 20,

        Font = Enum.Font.GothamBold,

        ZIndex = card.ZIndex + 1
    })

    local title = renderer.Text(card, {
        Name = "Title",

        Position = UDim2.fromOffset(46, 10),

        Size = UDim2.new(1, -82, 0, 24),

        BackgroundTransparency = 1,

        Text = initialTitle,

        TextColor3 = options.TitleColor
            or colors.Text,

        TextSize = options.TitleTextSize
            or typography.Normal,

        Font = Enum.Font.GothamBold,

        TextXAlignment = Enum.TextXAlignment.Left,

        TextTruncate = Enum.TextTruncate.AtEnd,

        ZIndex = card.ZIndex + 1
    })

    local message = renderer.Text(card, {
        Name = "Message",

        Position = UDim2.fromOffset(46, 38),

        Size = UDim2.new(1, -60, 0, 36),

        AutomaticSize = Enum.AutomaticSize.Y,

        BackgroundTransparency = 1,

        Text = initialText,

        TextColor3 = options.TextColor
            or colors.TextSecondary,

        TextSize = options.TextSize
            or typography.Normal,

        Font = options.Font
            or typography.Font,

        TextWrapped = true,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,

        ZIndex = card.ZIndex + 1
    })

    local closeButton = renderer.TextButton(card, {
        Name = "Close",

        AnchorPoint = Vector2.new(1, 0),

        Position = UDim2.new(1, -6, 0, 6),

        Size = UDim2.fromOffset(28, 28),

        BackgroundTransparency = 1,

        Text = "×",
        TextColor3 = colors.TextSecondary,
        TextSize = 20,

        Font = Enum.Font.Gotham,

        AutoButtonColor = false,

        Visible = dismissible,

        ZIndex = card.ZIndex + 2
    })

    local actionButton = renderer.TextButton(card, {
        Name = "Action",

        Position = UDim2.fromOffset(46, 80),

        Size = UDim2.new(1, -60, 0, 28),

        BackgroundColor3 = colors.Background,

        BorderSizePixel = 0,

        Text = actionText,
        TextColor3 = accentColor,

        TextSize = typography.Normal,
        Font = typography.Font,

        AutoButtonColor = false,

        Visible = type(actionCallback) == "function",

        ZIndex = card.ZIndex + 1
    })

    renderer.Corner(actionButton, 4)

    local progressTrack = renderer.Box(card, {
        Name = "ProgressTrack",

        AnchorPoint = Vector2.new(0, 1),

        Position = UDim2.fromScale(0, 1),

        Size = UDim2.new(1, 0, 0, 3),

        BackgroundColor3 = colors.Border,

        BorderSizePixel = 0,

        ZIndex = card.ZIndex + 1
    })

    local progressFill = renderer.Box(progressTrack, {
        Name = "Fill",

        Size = UDim2.fromScale(1, 1),

        BackgroundColor3 = accentColor,

        BorderSizePixel = 0,

        ZIndex = progressTrack.ZIndex + 1
    })

    local eventNames = {
        "OnChanged",
        "OnShown",
        "OnDismissed",
        "OnExpired",
        "OnAction",
        "OnPaused",
        "OnResumed",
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

    local function shouldAnimate()
        return theme.Animation.Enabled
            and systems.Animation.IsEnabled()
            and animationDuration > 0
    end

    local function updateProgress()
        local percentage = duration > 0
            and math.clamp(remaining / duration, 0, 1)
            or 1

        progressFill.Size = UDim2.fromScale(
            percentage,
            1
        )

        progressTrack.Visible =
            showProgress
            and autoDismiss
            and duration > 0
    end

    local function updateLayout(instant)
        if component:IsDestroyed()
            or component._destroying
            or closing then

            return
        end

        local messageHeight = math.max(
            18,
            message.TextBounds.Y
        )

        message.Size = UDim2.new(
            1, -60,
            0, messageHeight
        )

        local height = 38 + messageHeight + 12

        local hasAction =
            type(actionCallback) == "function"

        actionButton.Visible = hasAction

        if hasAction then
            actionButton.Position = UDim2.fromOffset(
                46,
                height - 4
            )

            height += 36
        end

        height = math.max(
            options.MinHeight or 76,
            height
        )

        card.Size = UDim2.new(
            1, 0,
            0, height
        )

        local targetSize = UDim2.new(
            1, 0,
            0, height
        )

        if instant or not shouldAnimate() then
            systems.Animation.Cancel(
                instance,
                "NotificationHeight"
            )

            instance.Size = targetSize
        else
            renderer.Animate(instance, {
                Size = targetSize
            }, {
                Channel = "NotificationHeight",
                Duration = animationDuration
            })
        end

        closeButton.Visible = dismissible

        title.Size = UDim2.new(
            1,
            dismissible and -82 or -60,
            0, 24
        )

        updateProgress()
    end

    local function stopTimer()
        if timerConnection then
            timerConnection:Disconnect()

            timerConnection = nil
        end
    end

    local function startTimer()
        stopTimer()

        if not autoDismiss
            or duration <= 0
            or closing
            or closed then

            return
        end

        timerConnection =
            RunService.Heartbeat:Connect(function(delta)
                if component:IsDestroyed()
                    or component._destroying
                    or closing
                    or closed then

                    stopTimer()

                    return
                end

                if paused
                    or (pauseOnHover and hovered)
                    or not instance.Visible then

                    return
                end

                remaining = math.max(
                    0,
                    remaining - delta
                )

                updateProgress()

                if remaining <= 0 then
                    stopTimer()

                    component.OnExpired:Fire()

                    component:Dismiss("Expired")
                end
            end)
    end

    local function getEntrancePosition()
        if placement:find("Left") then
            return UDim2.fromScale(-1, 0)
        elseif placement:find("Right") then
            return UDim2.fromScale(1, 0)
        elseif placement:find("Top") then
            return UDim2.fromScale(0, -1)
        end

        return UDim2.fromScale(0, 1)
    end

    local baseShow = component.Show
    local baseHide = component.Hide
    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseDestroy = component.Destroy

    function component:GetTitle()
        return title.Text
    end

    function component:SetTitle(value)
        local previous = title.Text

        title.Text = tostring(value)

        if previous ~= title.Text then
            self.OnChanged:Fire(
                "Title",
                title.Text,
                previous
            )
        end

        return self
    end

    function component:GetText()
        return message.Text
    end

    function component:SetText(value)
        local previous = message.Text

        message.Text = tostring(value)

        updateLayout()

        if previous ~= message.Text then
            self.OnChanged:Fire(
                "Text",
                message.Text,
                previous
            )
        end

        return self
    end

    function component:GetType()
        return notificationType
    end

    function component:SetType(value)
        assert(
            typeColors[value],
            "Invalid notification type"
        )

        local previous = notificationType

        notificationType = value

        accentColor = typeColors[value]

        accent.BackgroundColor3 = accentColor
        progressFill.BackgroundColor3 = accentColor

        icon.Text = typeIcons[value]
        icon.TextColor3 = accentColor

        actionButton.TextColor3 = accentColor

        if previous ~= value then
            self.OnChanged:Fire(
                "Type",
                value,
                previous
            )
        end

        return self
    end

    function component:SetIcon(value)
        icon.Text = tostring(value)

        return self
    end

    function component:SetAccentColor(color)
        accentColor = color

        accent.BackgroundColor3 = color
        progressFill.BackgroundColor3 = color

        icon.TextColor3 = color
        actionButton.TextColor3 = color

        return self
    end

    function component:GetDuration()
        return duration
    end

    function component:GetRemainingTime()
        return remaining
    end

    function component:GetElapsedTime()
        return duration - remaining
    end

    function component:GetProgress()
        if duration <= 0 then
            return 1
        end

        return math.clamp(
            remaining / duration,
            0,
            1
        )
    end

    function component:SetDuration(value, restart)
        assert(
            type(value) == "number"
                and value >= 0
                and value < math.huge,
            "Invalid notification duration"
        )

        local previous = duration
        local elapsed = duration - remaining

        duration = value

        if restart ~= false then
            remaining = duration
        else
            remaining = math.max(
                0,
                duration - elapsed
            )
        end

        updateProgress()
        startTimer()

        if previous ~= duration then
            self.OnChanged:Fire(
                "Duration",
                duration,
                previous
            )
        end

        return self
    end

    function component:RestartTimer()
        remaining = duration

        updateProgress()
        startTimer()

        return self
    end

    function component:SetRemainingTime(value)
        assert(
            type(value) == "number"
                and value == value
                and math.abs(value) < math.huge,
            "Invalid remaining time"
        )

        remaining = math.clamp(
            value,
            0,
            duration
        )

        updateProgress()

        return self
    end

    function component:SetAutoDismiss(enabled)
        autoDismiss = enabled == true

        updateProgress()

        if autoDismiss then
            startTimer()
        else
            stopTimer()
        end

        return self
    end

    function component:IsAutoDismiss()
        return autoDismiss
    end

    function component:Pause()
        if not paused then
            paused = true

            self.OnPaused:Fire()
        end

        return self
    end

    function component:Resume()
        if paused then
            paused = false

            self.OnResumed:Fire()
        end

        return self
    end

    function component:IsPaused()
        return paused
            or (pauseOnHover and hovered)
    end

    function component:SetPauseOnHover(enabled)
        pauseOnHover = enabled == true

        return self
    end

    function component:SetShowProgress(enabled)
        showProgress = enabled == true

        updateProgress()

        return self
    end

    function component:SetDismissible(enabled)
        dismissible = enabled == true

        updateLayout(true)

        return self
    end

    function component:IsDismissible()
        return dismissible
    end

    function component:SetAction(text, callback)
        assert(
            callback == nil
                or type(callback) == "function",
            "Expected an action function or nil"
        )

        actionText = tostring(text or "Open")
        actionCallback = callback

        actionButton.Text = actionText

        updateLayout()

        return self
    end

    function component:ClearAction()
        return self:SetAction("", nil)
    end

    function component:SetCloseOnAction(enabled)
        closeOnAction = enabled == true

        return self
    end

    function component:InvokeAction()
        if not self:IsEnabled()
            or closing
            or closed
            or type(actionCallback) ~= "function" then

            return false
        end

        local success, result = pcall(
            actionCallback,
            self
        )

        if not success then
            warn(
                "[DawnGUI] Notification action failed:",
                result
            )

            return false, result
        end

        if self:IsDestroyed()
            or self._destroying then

            return true, result
        end

        self.OnAction:Fire(result)

        if closeOnAction and result ~= false then
            self:Dismiss("Action")
        end

        return true, result
    end

    function component:IsClosing()
        return closing
    end

    function component:IsClosed()
        return closed
    end

    function component:Dismiss(reason, instant)
        if closing
            or closed
            or self:IsDestroyed()
            or self._destroying then

            return false
        end

        reason = reason or "Manual"

        closing = true

        stopTimer()

        card.Interactable = false

        systems.Animation.CancelAll(card)
        systems.Animation.CancelAll(instance)

        self.OnDismissed:Fire(reason)

        local function finish()
            if self:IsDestroyed()
                or self._destroying then

                return
            end

            closed = true

            self:Destroy()
        end

        if instant
            or not shouldAnimate()
            or not instance.Visible then

            finish()

            return true
        end

        renderer.Animate(card, {
            Position = getEntrancePosition()
        }, {
            Channel = "NotificationSlide",
            Duration = animationDuration
        })

        renderer.Animate(instance, {
            Size = UDim2.new(1, 0, 0, 0)
        }, {
            Channel = "NotificationHeight",
            Duration = animationDuration,

            OnComplete = finish
        })

        return true
    end

    function component:Close(instant)
        return self:Dismiss(
            "Manual",
            instant
        )
    end

    function component:Show()
        if closing or closed then
            return self
        end

        baseShow(self)

        return self
    end

    function component:Hide()
        baseHide(self)

        return self
    end

    function component:IsVisible()
        return not self:IsDestroyed()
            and instance.Visible
    end

    function component:Enable()
        baseEnable(self)

        closeButton.Interactable = true
        actionButton.Interactable = true

        return self
    end

    function component:Disable()
        baseDisable(self)

        closeButton.Interactable = false
        actionButton.Interactable = false

        return self
    end

    function component:SetEnabled(enabled)
        if enabled then
            return self:Enable()
        end

        return self:Disable()
    end

    function component:SetBorderColor(color)
        stroke.Color = color

        return self
    end

    function component:SetBorderThickness(thickness)
        stroke.Thickness = thickness

        return self
    end

    function component:Reset()
        if closing or closed then
            return self
        end

        self:SetType(options.Type or "Info")

        self:SetTitle(initialTitle)
        self:SetText(initialText)

        self:SetDuration(options.Duration or 5)

        self:Resume()

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        closing = false
        closed = true

        stopTimer()

        self.OnDestroy:Fire()

        systems.Animation.CancelAll(instance)
        systems.Animation.CancelAll(card)

        systems.Focus.Unregister(closeButton)
        systems.Focus.Unregister(actionButton)

        self:DisconnectAll()

        cleanup:Destroy()

        baseDestroy(self)

        releaseHost(host, self)
    end

    component:Connect(closeButton.Activated, function()
        if component:IsEnabled() and dismissible then
            component:Dismiss("CloseButton")
        end
    end)

    component:Connect(actionButton.Activated, function()
        component:InvokeAction()
    end)

    component:Connect(closeButton.MouseEnter, function()
        closeButton.TextColor3 = colors.Error
    end)

    component:Connect(closeButton.MouseLeave, function()
        closeButton.TextColor3 = colors.TextSecondary
    end)

    component:Connect(actionButton.MouseEnter, function()
        actionButton.BackgroundColor3 =
            colors.SurfaceHover
    end)

    component:Connect(actionButton.MouseLeave, function()
        actionButton.BackgroundColor3 =
            colors.Background
    end)

    component:Connect(card.MouseEnter, function()
        hovered = true

        component.OnHoverEnter:Fire()
    end)

    component:Connect(card.MouseLeave, function()
        hovered = false

        component.OnHoverExit:Fire()
    end)

    component:Connect(
        message:GetPropertyChangedSignal("TextBounds"),
        function()
            updateLayout()
        end
    )

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component.OnShow:Fire()
            else
                hovered = false

                component.OnHide:Fire()
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    closeButton.Interactable = component.Enabled
    actionButton.Interactable = component.Enabled

    systems.Focus.Register(closeButton)
    systems.Focus.Register(actionButton)

    -- All notifications sharing a host use its width.
    host.Instance.Size = UDim2.new(
        0, width,
        1, -24
    )

    updateLayout(true)

    if shouldAnimate() and instance.Visible then
        card.Position = getEntrancePosition()

        instance.Size = UDim2.new(1, 0, 0, 0)

        updateLayout(false)

        renderer.Animate(card, {
            Position = UDim2.fromOffset(0, 0)
        }, {
            Channel = "NotificationSlide",
            Duration = animationDuration,

            OnComplete = function()
                if not component:IsDestroyed()
                    and not component._destroying
                    and not closing then

                    component.OnShown:Fire()
                end
            end
        })
    else
        task.defer(function()
            if not component:IsDestroyed()
                and not component._destroying
                and instance.Visible
                and not closing then

                component.OnShown:Fire()
            end
        end)
    end

    startTimer()

    return component
end

function Notification.GetAll(screen, placement)
    local result = {}

    local function collect(screenHosts)
        for name, host in pairs(screenHosts) do
            if not placement or name == placement then
                for _, component in ipairs(
                    host.Notifications
                ) do
                    if not component:IsDestroyed() then
                        table.insert(result, component)
                    end
                end
            end
        end
    end

    if screen then
        local screenHosts = hosts[screen]

        if screenHosts then
            collect(screenHosts)
        end
    else
        for _, screenHosts in pairs(hosts) do
            collect(screenHosts)
        end
    end

    return result
end

function Notification.Count(screen, placement)
    return #Notification.GetAll(
        screen,
        placement
    )
end

function Notification.DismissAll(
    screen,
    placement,
    instant
)
    local notifications = Notification.GetAll(
        screen,
        placement
    )

    for _, component in ipairs(notifications) do
        component:Dismiss(
            "DismissAll",
            instant
        )
    end
end

function Notification.PauseAll(screen, placement)
    for _, component in ipairs(
        Notification.GetAll(screen, placement)
    ) do
        component:Pause()
    end
end

function Notification.ResumeAll(screen, placement)
    for _, component in ipairs(
        Notification.GetAll(screen, placement)
    ) do
        component:Resume()
    end
end

return Notification
