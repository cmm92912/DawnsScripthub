local TabPanel = {}

function TabPanel.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "TabPanel",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local tabs = {}
    local tabLookup = {}

    local selectedTab = nil

    local tabHeight = options.TabHeight or 34
    local tabWidth = options.TabWidth or 100
    local tabSpacing = options.TabSpacing or 4

    local activeColor = options.ActiveColor
        or colors.Accent

    local inactiveColor = options.InactiveColor
        or colors.Surface

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnTabPanel",

        Size = options.Size
            or UDim2.fromOffset(400, 300),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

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

    local tabBar = renderer.Scroll(instance, {
        Name = "TabBar",

        Position = UDim2.fromOffset(4, 4),
        Size = UDim2.new(1, -8, 0, tabHeight),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.X,

        ScrollingDirection = Enum.ScrollingDirection.X,
        ScrollBarThickness = 0,

        ClipsDescendants = true,

        ZIndex = instance.ZIndex + 1
    })

    renderer.ListLayout(tabBar, {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,

        VerticalAlignment =
            Enum.VerticalAlignment.Center,

        Padding = UDim.new(0, tabSpacing)
    })

    local separator = renderer.Box(instance, {
        Name = "Separator",

        Position = UDim2.fromOffset(4, tabHeight + 8),
        Size = UDim2.new(1, -8, 0, 1),

        BackgroundColor3 = colors.Border,
        BorderSizePixel = 0,

        ZIndex = instance.ZIndex + 1
    })

    local content = renderer.Box(instance, {
        Name = "Content",

        Position = UDim2.fromOffset(4, tabHeight + 13),

        Size = UDim2.new(
            1, -8,
            1, -(tabHeight + 17)
        ),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        ClipsDescendants = options.ClipContent ~= false,

        ZIndex = instance.ZIndex + 1
    })

    local eventNames = {
        "OnChanged",
        "OnTabAdded",
        "OnTabRemoved",
        "OnTabSelected",
        "OnTabDeselected",
        "OnTabReordered",
        "OnTabEnabled",
        "OnTabDisabled",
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

    local function getTab(identifier)
        if type(identifier) == "number" then
            return tabs[identifier]
        end

        return tabLookup[identifier]
    end

    local function getTabIndex(tab)
        return table.find(tabs, tab)
    end

    local function updateOrder()
        for index, tab in ipairs(tabs) do
            tab.Button.LayoutOrder = index
        end
    end

    local function updateTab(tab, instant)
        local selected = selectedTab == tab

        local enabled = tab.Enabled
            and component:IsEnabled()

        local background = inactiveColor

        if selected then
            background = activeColor
        elseif tab.Hovered and enabled then
            background = colors.SurfaceHover
        end

        local properties = {
            BackgroundColor3 = background,

            TextColor3 = enabled
                and colors.Text
                or colors.TextDisabled
        }

        tab.Button.Interactable = enabled
        tab.Page.Visible = selected

        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(
                tab.Button,
                "TabPanel"
            )

            renderer.ApplyProperties(
                tab.Button,
                properties
            )
        else
            renderer.Animate(
                tab.Button,
                properties,
                {
                    Channel = "TabPanel",
                    Duration = theme.Animation.Fast
                }
            )
        end
    end

    local function updateAppearance(instant)
        for _, tab in ipairs(tabs) do
            updateTab(tab, instant)
        end
    end

    local function revealTab(tab)
        local position = tabBar.CanvasPosition

        local offset = tab.Button.AbsolutePosition.X
            - tabBar.AbsolutePosition.X

        local width = tab.Button.AbsoluteSize.X
        local viewport = tabBar.AbsoluteWindowSize.X

        local target = position.X

        if offset < 0 then
            target += offset
        elseif offset + width > viewport then
            target += offset + width - viewport
        end

        local maximum = math.max(
            0,
            tabBar.AbsoluteCanvasSize.X - viewport
        )

        tabBar.CanvasPosition = Vector2.new(
            math.clamp(target, 0, maximum),
            0
        )
    end

    local function findAvailableTab(startIndex)
        if #tabs == 0 then
            return nil
        end

        startIndex = math.clamp(
            startIndex or 1,
            1,
            #tabs
        )

        for index = startIndex, #tabs do
            if tabs[index].Enabled then
                return tabs[index]
            end
        end

        for index = startIndex - 1, 1, -1 do
            if tabs[index].Enabled then
                return tabs[index]
            end
        end

        return nil
    end

    local function selectTab(tab, silent)
        if tab and not tab.Enabled then
            return false, "Tab is disabled"
        end

        if selectedTab == tab then
            return true
        end

        local previous = selectedTab

        selectedTab = tab

        updateAppearance()

        if tab then
            task.defer(function()
                if not component:IsDestroyed()
                    and not component._destroying
                    and selectedTab == tab then

                    revealTab(tab)
                end
            end)
        end

        if not silent then
            if previous then
                component.OnTabDeselected:Fire(
                    previous.Id
                )
            end

            if tab then
                component.OnTabSelected:Fire(
                    tab.Id
                )
            end

            component.OnChanged:Fire(
                tab and tab.Id or nil,
                previous and previous.Id or nil
            )
        end

        return true
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:AddTab(id, tabOptions)
        tabOptions = tabOptions or {}

        assert(
            type(id) == "string" and id ~= "",
            "Tab ID must be a nonempty string"
        )

        assert(
            not tabLookup[id],
            "Duplicate tab ID: " .. id
        )

        local tabCleanup = renderer.CreateCleanup()

        local button = renderer.TextButton(tabBar, {
            Name = id .. "_Button",

            Size = UDim2.fromOffset(
                tabOptions.Width or tabWidth,
                tabHeight
            ),

            BackgroundColor3 = inactiveColor,
            BorderSizePixel = 0,

            Text = tabOptions.Text or id,
            TextColor3 = colors.Text,

            TextSize = tabOptions.TextSize
                or options.TextSize
                or typography.Normal,

            Font = tabOptions.Font
                or options.Font
                or typography.Font,

            TextTruncate = Enum.TextTruncate.AtEnd,

            AutoButtonColor = false,

            LayoutOrder = #tabs + 1,
            ZIndex = tabBar.ZIndex + 1
        })

        renderer.Corner(
            button,
            tabOptions.CornerRadius
                or dimensions.CornerRadius
        )

        local pageProperties = {
            Name = id .. "_Page",

            Size = UDim2.fromScale(1, 1),

            BackgroundColor3 =
                tabOptions.BackgroundColor
                    or colors.Background,

            BackgroundTransparency =
                tabOptions.BackgroundTransparency or 1,

            BorderSizePixel = 0,

            Visible = false,

            ZIndex = content.ZIndex + 1
        }

        local page

        if tabOptions.Scrollable then
            pageProperties.CanvasSize =
                UDim2.fromOffset(0, 0)

            pageProperties.AutomaticCanvasSize =
                Enum.AutomaticSize.Y

            pageProperties.ScrollingDirection =
                Enum.ScrollingDirection.Y

            pageProperties.ScrollBarThickness =
                dimensions.ScrollbarThickness

            pageProperties.ScrollBarImageColor3 =
                colors.TextSecondary

            pageProperties.ClipsDescendants = true

            page = renderer.Scroll(
                content,
                pageProperties
            )
        else
            page = renderer.Box(
                content,
                pageProperties
            )
        end

        local container = systems.Container.new(page)

        local tab = {
            Id = id,
            Button = button,
            Page = page,
            Container = container,
            Cleanup = tabCleanup,

            Enabled = tabOptions.Enabled ~= false,
            Hovered = false,

            Scrollable = tabOptions.Scrollable == true
        }

        table.insert(tabs, tab)

        tabLookup[id] = tab

        tabCleanup:Add(button)

        tabCleanup:Add(container)

        local layoutType = tabOptions.Layout or "Vertical"

        local layoutProperties =
            tabOptions.LayoutProperties or {
                Spacing = dimensions.Spacing
            }

        if layoutType == "Vertical" then
            systems.Layout.Vertical(
                page,
                layoutProperties
            )
        elseif layoutType == "Horizontal" then
            systems.Layout.Horizontal(
                page,
                layoutProperties
            )
        elseif layoutType == "Grid" then
            systems.Layout.Grid(
                page,
                layoutProperties
            )
        end

        if tabOptions.Padding ~= false then
            systems.Layout.Padding(
                page,
                tabOptions.Padding or dimensions.Padding
            )
        end

        tabCleanup:Add(button.Activated:Connect(function()
            if not self:IsEnabled()
                or not tab.Enabled then

                return
            end

            self:SelectTab(id)
        end))

        tabCleanup:Add(button.MouseEnter:Connect(function()
            tab.Hovered = true

            updateTab(tab)
        end))

        tabCleanup:Add(button.MouseLeave:Connect(function()
            tab.Hovered = false

            updateTab(tab)
        end))

        systems.Focus.Register(button)

        updateTab(tab, true)

        self.OnTabAdded:Fire(id, container)

        if not selectedTab
            and tab.Enabled
            and options.AutoSelect ~= false then

            selectTab(tab)
        end

        return container
    end

    function component:RemoveTab(identifier)
        local tab = getTab(identifier)

        if not tab then
            return false
        end

        local index = getTabIndex(tab)
        local wasSelected = selectedTab == tab

        table.remove(tabs, index)

        tabLookup[tab.Id] = nil

        if wasSelected then
            selectTab(findAvailableTab(index))
        end

        systems.Focus.Unregister(tab.Button)

        systems.Animation.CancelAll(tab.Button)

        tab.Cleanup:Destroy()

        updateOrder()

        self.OnTabRemoved:Fire(tab.Id)

        return true
    end

    function component:SelectTab(identifier, silent)
        local tab = getTab(identifier)

        if not tab then
            return false, "Unknown tab"
        end

        return selectTab(tab, silent)
    end

    function component:DeselectTab(silent)
        return selectTab(nil, silent)
    end

    function component:GetSelectedTab()
        return selectedTab
            and selectedTab.Id
            or nil
    end

    function component:GetSelectedIndex()
        return selectedTab
            and getTabIndex(selectedTab)
            or nil
    end

    function component:GetSelectedContainer()
        return selectedTab
            and selectedTab.Container
            or nil
    end

    function component:GetTab(identifier)
        local tab = getTab(identifier)

        return tab and tab.Container or nil
    end

    function component:GetTabPage(identifier)
        local tab = getTab(identifier)

        return tab and tab.Page or nil
    end

    function component:GetTabButton(identifier)
        local tab = getTab(identifier)

        return tab and tab.Button or nil
    end

    function component:GetTabs()
        local result = {}

        for index, tab in ipairs(tabs) do
            result[index] = {
                Id = tab.Id,
                Text = tab.Button.Text,
                Enabled = tab.Enabled,
                Selected = selectedTab == tab,
                Scrollable = tab.Scrollable
            }
        end

        return result
    end

    function component:GetTabCount()
        return #tabs
    end

    function component:HasTab(identifier)
        return getTab(identifier) ~= nil
    end

    function component:SetTabText(identifier, text)
        local tab = getTab(identifier)

        if not tab then
            return false
        end

        tab.Button.Text = tostring(text)

        return true
    end

    function component:SetTabWidth(identifier, width)
        assert(
            type(width) == "number"
                and width > 0
                and width < math.huge,
            "Invalid tab width"
        )

        local tab = getTab(identifier)

        if not tab then
            return false
        end

        tab.Button.Size = UDim2.fromOffset(
            width,
            tabHeight
        )

        return true
    end

    function component:SetTabEnabled(identifier, enabled)
        local tab = getTab(identifier)

        if not tab then
            return false
        end

        enabled = enabled == true

        if tab.Enabled == enabled then
            return true
        end

        tab.Enabled = enabled

        if not enabled and selectedTab == tab then
            selectTab(
                findAvailableTab(getTabIndex(tab))
            )
        elseif enabled
            and not selectedTab
            and options.AutoSelect ~= false then

            selectTab(tab)
        end

        updateTab(tab)

        if enabled then
            self.OnTabEnabled:Fire(tab.Id)
        else
            self.OnTabDisabled:Fire(tab.Id)
        end

        return true
    end

    function component:IsTabEnabled(identifier)
        local tab = getTab(identifier)

        return tab ~= nil and tab.Enabled
    end

    function component:MoveTab(identifier, newIndex)
        local tab = getTab(identifier)

        if not tab then
            return false
        end

        assert(
            type(newIndex) == "number"
                and newIndex % 1 == 0,
            "Expected an integer tab index"
        )

        local previousIndex = getTabIndex(tab)

        newIndex = math.clamp(newIndex, 1, #tabs)

        if previousIndex == newIndex then
            return true
        end

        table.remove(tabs, previousIndex)
        table.insert(tabs, newIndex, tab)

        updateOrder()

        self.OnTabReordered:Fire(
            tab.Id,
            newIndex,
            previousIndex
        )

        return true
    end

    function component:NextTab(wrap)
        local current = self:GetSelectedIndex() or 0

        for index = current + 1, #tabs do
            if tabs[index].Enabled then
                return selectTab(tabs[index])
            end
        end

        if wrap ~= false then
            for index = 1, current - 1 do
                if tabs[index].Enabled then
                    return selectTab(tabs[index])
                end
            end
        end

        return false
    end

    function component:PreviousTab(wrap)
        local current = self:GetSelectedIndex()
            or (#tabs + 1)

        for index = current - 1, 1, -1 do
            if tabs[index].Enabled then
                return selectTab(tabs[index])
            end
        end

        if wrap ~= false then
            for index = #tabs, current + 1, -1 do
                if tabs[index].Enabled then
                    return selectTab(tabs[index])
                end
            end
        end

        return false
    end

    function component:AddToTab(identifier, child, name)
        local tab = getTab(identifier)

        assert(tab, "Unknown tab")

        tab.Container:Add(child, name)

        return child
    end

    function component:RemoveFromTab(
        identifier,
        child,
        shouldDestroy
    )
        local tab = getTab(identifier)

        if not tab then
            return false
        end

        return tab.Container:Remove(
            child,
            shouldDestroy
        )
    end

    function component:ClearTab(identifier, shouldDestroy)
        local tab = getTab(identifier)

        if not tab then
            return false
        end

        tab.Container:Clear(shouldDestroy)

        if tab.Scrollable then
            tab.Page.CanvasPosition = Vector2.zero
        end

        return true
    end

    function component:ClearTabs()
        selectTab(nil)

        for index = #tabs, 1, -1 do
            self:RemoveTab(index)
        end

        return self
    end

    function component:SetTabHeight(height)
        assert(
            type(height) == "number"
                and height > 0
                and height < math.huge,
            "Invalid tab height"
        )

        tabHeight = height

        tabBar.Size = UDim2.new(
            1, -8,
            0, height
        )

        separator.Position = UDim2.fromOffset(
            4,
            height + 8
        )

        content.Position = UDim2.fromOffset(
            4,
            height + 13
        )

        content.Size = UDim2.new(
            1, -8,
            1, -(height + 17)
        )

        for _, tab in ipairs(tabs) do
            tab.Button.Size = UDim2.new(
                tab.Button.Size.X.Scale,
                tab.Button.Size.X.Offset,
                0,
                height
            )
        end

        return self
    end

    function component:SetActiveColor(color)
        activeColor = color

        updateAppearance()

        return self
    end

    function component:SetInactiveColor(color)
        inactiveColor = color

        updateAppearance()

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

        updateAppearance()

        return self
    end

    function component:Disable()
        baseDisable(self)

        for _, tab in ipairs(tabs) do
            tab.Hovered = false
        end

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

        local initial = options.SelectedTab
            and getTab(options.SelectedTab)
            or nil

        if not initial or not initial.Enabled then
            initial = findAvailableTab(1)
        end

        selectTab(initial, silent)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        self.OnDestroy:Fire()

        selectedTab = nil

        self:DisconnectAll()

        for index = #tabs, 1, -1 do
            local tab = tabs[index]

            systems.Focus.Unregister(tab.Button)

            systems.Animation.CancelAll(tab.Button)

            tab.Cleanup:Destroy()
        end

        table.clear(tabs)
        table.clear(tabLookup)

        cleanup:Destroy()

        baseDestroy(self)
    end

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

    component.Enabled = options.Enabled ~= false

    for _, definition in ipairs(options.Tabs or {}) do
        if type(definition) == "string" then
            component:AddTab(definition)
        else
            component:AddTab(
                definition.Id,
                definition
            )
        end
    end

    if options.SelectedTab then
        component:SelectTab(
            options.SelectedTab,
            true
        )
    end

    updateAppearance(true)

    return component
end

return TabPanel
