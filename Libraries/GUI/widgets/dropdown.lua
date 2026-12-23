local UserInputService = game:GetService("UserInputService")

local Dropdown = {}

function Dropdown.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "Dropdown",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local optionHeight = options.OptionHeight or 30
    local maxVisible = options.MaxVisibleOptions or 5
    local spacing = options.OptionSpacing or 2

    assert(optionHeight > 0, "Invalid option height")
    assert(maxVisible >= 1, "Invalid visible option count")
    assert(spacing >= 0, "Invalid option spacing")

    local items = {}
    local rows = {}

    local opened = false
    local hovered = false
    local placeholder = options.Placeholder or "Select an option..."

    local backgroundColor = options.BackgroundColor
        or colors.Surface

    local textColor = options.TextColor or colors.Text

    local function normalizeItem(item)
        if type(item) == "table" then
            assert(item.Value ~= nil, "Option requires a value")

            return {
                Text = tostring(item.Text or item.Value),
                Value = item.Value,
                Disabled = item.Disabled == true
            }
        end

        return {
            Text = tostring(item),
            Value = item,
            Disabled = false
        }
    end

    local function findItem(value)
        for index, item in ipairs(items) do
            if item.Value == value then
                return item, index
            end
        end

        return nil
    end

    local function insertItem(item)
        item = normalizeItem(item)

        assert(
            not findItem(item.Value),
            "Duplicate dropdown option"
        )

        table.insert(items, item)

        return item
    end

    for _, item in ipairs(options.Options or {}) do
        insertItem(item)
    end

    local initialValue = options.Value

    if initialValue ~= nil then
        local item = findItem(initialValue)

        assert(
            item and not item.Disabled,
            "Invalid initial dropdown value"
        )
    end

    local instance = renderer.Box(parent, {
        Name = options.Name or "DawnDropdown",

        Size = options.Size
            or UDim2.fromOffset(
                220,
                dimensions.WidgetHeight
            ),

        Position = options.Position
            or UDim2.fromOffset(0, 0),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        ClipsDescendants = false,

        Visible = options.Visible ~= false,
        Interactable = options.Enabled ~= false,

        ZIndex = options.ZIndex or 1,
        LayoutOrder = options.LayoutOrder or 0
    })

    local component = renderer.Wrap(instance)
    local baseZIndex = instance.ZIndex
    local cleanup = renderer.CreateCleanup()
    local rowCleanup = renderer.CreateCleanup()

    cleanup:Add(rowCleanup)

    local state = renderer.CreateState(
        initialValue,
        function(value)
            if value == nil then
                return true
            end

            local item = findItem(value)

            return item ~= nil and not item.Disabled
        end
    )

    cleanup:Add(state)

    local header = renderer.TextButton(instance, {
        Name = "Header",

        Size = UDim2.fromScale(1, 1),

        BackgroundColor3 = backgroundColor,
        BorderSizePixel = 0,

        Text = "",
        AutoButtonColor = false,

        Interactable = options.Enabled ~= false,

        ZIndex = instance.ZIndex + 1
    })

    renderer.Corner(
        header,
        options.CornerRadius or dimensions.CornerRadius
    )

    local headerStroke = renderer.Stroke(header, {
        Color = options.BorderColor or colors.Border,

        Thickness = options.BorderThickness
            or dimensions.BorderThickness
    })

    local selectedLabel = renderer.Text(header, {
        Name = "SelectedValue",

        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -42, 1, 0),

        BackgroundTransparency = 1,

        Text = placeholder,
        TextColor3 = colors.TextSecondary,
        TextSize = options.TextSize or typography.Normal,
        Font = options.Font or typography.Font,

        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,

        ZIndex = instance.ZIndex + 2
    })

    local arrow = renderer.Text(header, {
        Name = "Arrow",

        Position = UDim2.new(1, -8, 0.5, 0),
        AnchorPoint = Vector2.new(1, 0.5),

        Size = UDim2.fromOffset(20, 20),

        BackgroundTransparency = 1,

        Text = "⌄",
        TextColor3 = colors.TextSecondary,
        TextSize = 18,
        Font = Enum.Font.GothamBold,

        ZIndex = instance.ZIndex + 2
    })

    local popup = renderer.RoundedBox(instance, {
        Name = "Options",

        Position = UDim2.new(0, 0, 1, 4),
        Size = UDim2.new(1, 0, 0, 0),

        BackgroundColor3 = colors.Surface,
        BorderSizePixel = 0,

        ClipsDescendants = true,
        Visible = false,

        ZIndex = instance.ZIndex + 20
    }, options.CornerRadius or dimensions.CornerRadius)

    renderer.Stroke(popup, {
        Color = options.BorderColor or colors.Border,
        Thickness = dimensions.BorderThickness
    })

    local scroll = renderer.Scroll(popup, {
        Name = "Scroll",

        Position = UDim2.fromOffset(4, 4),
        Size = UDim2.new(1, -8, 1, -8),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        CanvasSize = UDim2.fromOffset(0, 0),

        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,

        ScrollBarThickness = dimensions.ScrollbarThickness,
        ScrollBarImageColor3 = colors.TextSecondary,

        ZIndex = instance.ZIndex + 21
    })

    renderer.ListLayout(scroll, {
        FillDirection = Enum.FillDirection.Vertical,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, spacing)
    })

    local eventNames = {
        "OnClick",
        "OnChanged",
        "OnOpened",
        "OnClosed",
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

    local function animate(target, properties, instant, callback)
        if instant or not theme.Animation.Enabled then
            systems.Animation.Cancel(target, "Dropdown")

            renderer.ApplyProperties(target, properties)

            if callback then
                callback()
            end
        else
            renderer.Animate(target, properties, {
                Channel = "Dropdown",
                Duration = theme.Animation.Fast,
                OnComplete = callback
            })
        end
    end

    local function getPopupHeight()
        local count = math.min(#items, maxVisible)

        if count == 0 then
            return optionHeight + 8
        end

        return count * optionHeight
            + math.max(0, count - 1) * spacing
            + 8
    end

    local function updateRows()
        for _, row in ipairs(rows) do
            local selected = row.Item.Value == state:Get()

            if row.Item.Disabled then
                row.Instance.TextColor3 = colors.TextDisabled
                row.Instance.BackgroundColor3 = colors.Surface
            elseif selected then
                row.Instance.TextColor3 = colors.Text
                row.Instance.BackgroundColor3 = colors.Accent
            elseif row.Hovered then
                row.Instance.TextColor3 = colors.Text
                row.Instance.BackgroundColor3 = colors.SurfaceHover
            else
                row.Instance.TextColor3 = colors.Text
                row.Instance.BackgroundColor3 = colors.Surface
            end
        end
    end

    local function updateAppearance(instant)
        if component:IsDestroyed() then
            return
        end

        local enabled = component:IsEnabled()
        local selected = findItem(state:Get())

        selectedLabel.Text = selected
            and selected.Text
            or placeholder

        if not enabled then
            selectedLabel.TextColor3 = colors.TextDisabled
        elseif selected then
            selectedLabel.TextColor3 = textColor
        else
            selectedLabel.TextColor3 = colors.TextSecondary
        end

        animate(header, {
            BackgroundColor3 = hovered and enabled
                and colors.SurfaceHover
                or backgroundColor
        }, instant)

        animate(headerStroke, {
            Color = opened
                and colors.Accent
                or (options.BorderColor or colors.Border)
        }, instant)

        animate(arrow, {
            Rotation = opened and 180 or 0,

            TextColor3 = enabled
                and colors.TextSecondary
                or colors.TextDisabled
        }, instant)

        updateRows()
    end

    local function rebuildRows()
        rowCleanup:Clean()

        table.clear(rows)

        if #items == 0 then
            local emptyLabel = renderer.Text(scroll, {
                Name = "Empty",

                Size = UDim2.new(1, 0, 0, optionHeight),

                BackgroundTransparency = 1,

                Text = options.EmptyText or "No options",
                TextColor3 = colors.TextSecondary,
                TextSize = typography.Normal,
                Font = typography.Font,

                ZIndex = popup.ZIndex + 2
            })

            rowCleanup:Add(emptyLabel)
        end

        for index, item in ipairs(items) do
            local button = renderer.TextButton(scroll, {
                Name = "Option_" .. index,

                Size = UDim2.new(1, -4, 0, optionHeight),

                BackgroundColor3 = colors.Surface,
                BorderSizePixel = 0,

                Text = item.Text,
                TextColor3 = colors.Text,
                TextSize = options.TextSize or typography.Normal,
                Font = options.Font or typography.Font,

                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,

                AutoButtonColor = false,
                Interactable = not item.Disabled,

                LayoutOrder = index,
                ZIndex = popup.ZIndex + 2
            })

            renderer.Corner(button, 4)

            renderer.Padding(button, {
                PaddingLeft = UDim.new(0, 8),
                PaddingRight = UDim.new(0, 8)
            })

            local row = {
                Item = item,
                Instance = button,
                Hovered = false
            }

            table.insert(rows, row)

            rowCleanup:Add(button)

            rowCleanup:Add(button.MouseEnter:Connect(function()
                row.Hovered = true

                updateRows()
            end))

            rowCleanup:Add(button.MouseLeave:Connect(function()
                row.Hovered = false

                updateRows()
            end))

            rowCleanup:Add(button.Activated:Connect(function()
                if not component:IsEnabled()
                    or not opened
                    or item.Disabled then

                    return
                end

                component:SetValue(item.Value)

                if options.CloseOnSelect ~= false then
                    component:Close()
                end
            end))
        end

        if opened then
            animate(popup, {
                Size = UDim2.new(1, 0, 0, getPopupHeight())
            }, true)
        end

        updateRows()
    end

    cleanup:Add(state:Connect(function(value, previous)
        component.OnChanged:Fire(value, previous)
    end))

    component:Connect(header.Activated, function()
        if not component:IsEnabled() then
            return
        end

        component:Toggle()

        component.OnClick:Fire()
    end)

    component:Connect(header.MouseEnter, function()
        hovered = true

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverEnter:Fire()
        end
    end)

    component:Connect(header.MouseLeave, function()
        hovered = false

        updateAppearance()

        if component:IsEnabled() then
            component.OnHoverExit:Fire()
        end
    end)

    component:Connect(header.SelectionGained, function()
        component.OnFocus:Fire()
    end)

    component:Connect(header.SelectionLost, function()
        component.OnFocusLost:Fire()
    end)

    cleanup:Add(UserInputService.InputBegan:Connect(
        function(input)
            if not opened then
                return
            end

            if input.KeyCode == Enum.KeyCode.Escape then
                component:Close()

                return
            end

            if not systems.Input.IsPrimary(input) then
                return
            end

            local position = systems.Input.GetPosition(input)

            local insideHeader = systems.Input.IsPointerInside(
                header,
                position
            )

            local insidePopup = systems.Input.IsPointerInside(
                popup,
                position
            )

            if not insideHeader and not insidePopup then
                component:Close()
            end
        end
    ))

    component:Connect(
        instance:GetPropertyChangedSignal("Visible"),
        function()
            if instance.Visible then
                component.OnShow:Fire()
            else
                component:Close(true)

                component.OnHide:Fire()
            end
        end
    )

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    -- Keep the open list above everything around it. With Sibling z-ordering only siblings
    -- compare, so every ancestor up to the scrolling list gets lifted too; with Global
    -- z-ordering every descendant compares, so the popup's own rows get lifted as well.
    local LIFT = 1000
    local lifted = {}

    local function lift(node)
        if lifted[node] == nil and node:IsA("GuiObject") then
            lifted[node] = node.ZIndex
            node.ZIndex = node.ZIndex + LIFT
        end
    end

    local function liftAll()
        for _, d in ipairs(popup:GetDescendants()) do lift(d) end
        lift(popup)

        local node = instance.Parent
        while node and node:IsA("GuiObject") and not node:IsA("ScrollingFrame") do
            lift(node)
            node = node.Parent
        end
    end

    local function dropAll()
        for node, z in pairs(lifted) do
            if node.Parent then node.ZIndex = z end
        end
        table.clear(lifted)
    end

    function component:Open(instant)
        if opened
            or not self:IsEnabled()
            or not instance.Visible then

            return self
        end

        opened = true

        instance.ZIndex = baseZIndex + LIFT
        liftAll()

        popup.Visible = true

        animate(popup, {
            Size = UDim2.new(1, 0, 0, getPopupHeight())
        }, instant)

        updateAppearance(instant)

        self.OnOpened:Fire()

        return self
    end

    function component:Close(instant)
        if not opened then
            return self
        end

        opened = false

        animate(popup, {
            Size = UDim2.new(1, 0, 0, 0)
        }, instant, function()
            if not opened and not self:IsDestroyed() then
                popup.Visible = false
                instance.ZIndex = baseZIndex
                dropAll()
            end
        end)

        updateAppearance(instant)

        self.OnClosed:Fire()

        return self
    end

    function component:Toggle()
        if opened then
            return self:Close()
        end

        return self:Open()
    end

    function component:IsOpen()
        return opened
    end

    function component:GetValue()
        return state:Get()
    end

    function component:SetValue(value, silent)
        local success, message = state:Set(value, silent)

        if success then
            updateAppearance()
        end

        return success, message
    end

    function component:GetSelectedOption()
        local item = findItem(state:Get())

        return item and table.clone(item) or nil
    end

    function component:GetSelectedIndex()
        local _, index = findItem(state:Get())

        return index
    end

    function component:SelectIndex(index, silent)
        local item = items[index]

        if not item then
            return false, "Invalid option index"
        end

        return self:SetValue(item.Value, silent)
    end

    function component:ClearSelection(silent)
        return self:SetValue(nil, silent)
    end

    function component:GetOptions()
        local result = {}

        for _, item in ipairs(items) do
            table.insert(result, table.clone(item))
        end

        return result
    end

    function component:GetOptionCount()
        return #items
    end

    function component:HasOption(value)
        return findItem(value) ~= nil
    end

    function component:AddOption(item)
        insertItem(item)

        rebuildRows()

        return self
    end

    function component:RemoveOption(value, silent)
        local _, index = findItem(value)

        if not index then
            return false
        end

        table.remove(items, index)

        if state:Get() == value then
            self:ClearSelection(silent)
        end

        if state:GetDefault() == value then
            state:SetDefault(nil)
        end

        rebuildRows()

        return true
    end

    function component:SetOptions(newOptions, silent)
        local replacement = {}
        local seen = {}

        for _, item in ipairs(newOptions) do
            local normalized = normalizeItem(item)

            assert(
                not seen[normalized.Value],
                "Duplicate dropdown option"
            )

            seen[normalized.Value] = true

            table.insert(replacement, normalized)
        end

        items = replacement

        if not state:Validate(state:Get()) then
            self:ClearSelection(silent)
        end

        if not state:Validate(state:GetDefault()) then
            state:SetDefault(nil)
        end

        rebuildRows()

        updateAppearance()

        return self
    end

    function component:ClearOptions(silent)
        return self:SetOptions({}, silent)
    end

    function component:SetOptionEnabled(value, enabled)
        local item = findItem(value)

        if not item then
            return false
        end

        item.Disabled = enabled == false

        if item.Disabled then
            if state:Get() == value then
                self:ClearSelection()
            end

            if state:GetDefault() == value then
                state:SetDefault(nil)
            end
        end

        rebuildRows()

        return true
    end

    function component:SetPlaceholder(text)
        placeholder = tostring(text)

        updateAppearance()

        return self
    end

    function component:SetMaxVisibleOptions(count)
        assert(
            type(count) == "number"
                and count >= 1
                and count % 1 == 0,
            "Expected a positive integer"
        )

        maxVisible = count

        if opened then
            animate(popup, {
                Size = UDim2.new(1, 0, 0, getPopupHeight())
            }, true)
        end

        return self
    end

    function component:Enable()
        baseEnable(self)

        header.Interactable = true

        updateAppearance()

        return self
    end

    function component:Disable()
        baseDisable(self)

        header.Interactable = false

        hovered = false

        self:Close(true)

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

        self:Close(true)
        self:SetValue(state:GetDefault(), silent)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true
        opened = false

        self.OnDestroy:Fire()

        systems.Focus.Unregister(header)

        systems.Animation.CancelAll(header)
        systems.Animation.CancelAll(headerStroke)
        systems.Animation.CancelAll(arrow)
        systems.Animation.CancelAll(popup)

        cleanup:Destroy()

        baseDestroy(self)
    end

    component.Enabled = options.Enabled ~= false

    systems.Focus.Register(header)

    rebuildRows()

    updateAppearance(true)

    return component
end

return Dropdown
