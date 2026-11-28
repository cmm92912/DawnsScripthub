local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local ContextMenu = {}

local activeMenus = setmetatable({}, {
    __mode = "k"
})

function ContextMenu.Create(renderer, parent, options)
    options = options or {}

    local systems = renderer.GetSystems()

    local theme = renderer.ResolveTheme(
        "ContextMenu",
        nil,
        options.Theme
    )

    local colors = theme.Colors
    local dimensions = theme.Dimensions
    local typography = theme.Typography

    local function unwrap(value)
        if type(value) == "table" then
            return value:GetInstance()
        end

        return value
    end

    parent = unwrap(parent)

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
        "ContextMenu requires a ScreenGui"
    )

    local width = options.Width or 220
    local itemHeight = options.ItemHeight or 30
    local separatorHeight = options.SeparatorHeight or 9
    local padding = options.Padding or 4
    local spacing = options.Spacing or 2

    local closeOnSelect =
        options.CloseOnSelect ~= false

    local closeOnOutsideClick =
        options.CloseOnOutsideClick ~= false

    local closeOnEscape =
        options.CloseOnEscape ~= false

    local opened = false
    local target = nil
    local selectedId = nil

    local items = {}
    local itemIndex = {}
    local panels = {}

    local instance = renderer.Box(screen, {
        Name = options.Name or "DawnContextMenu",

        Size = UDim2.fromScale(1, 1),

        BackgroundTransparency = 1,
        BorderSizePixel = 0,

        Visible = false,
        Active = false,

        ZIndex = options.ZIndex or 3000
    })

    local component = renderer.Wrap(instance)

    local cleanup = renderer.CreateCleanup()
    local panelCleanup = renderer.CreateCleanup()
    local targetCleanup = renderer.CreateCleanup()

    cleanup:Add(panelCleanup)
    cleanup:Add(targetCleanup)

    local eventNames = {
        "OnOpened",
        "OnClosed",
        "OnChanged",
        "OnItemSelected",
        "OnItemChecked",
        "OnItemAdded",
        "OnItemRemoved",
        "OnSubmenuOpened",
        "OnSubmenuClosed",
        "OnTargetChanged",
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

    local function normalizeItem(properties, index)
        assert(
            type(properties) == "table",
            "Expected a context menu item"
        )

        local itemType = properties.Type or "Action"

        assert(
            itemType == "Action"
                or itemType == "Checkbox"
                or itemType == "Separator"
                or itemType == "Submenu",
            "Invalid context menu item type"
        )

        local item = {
            Id = properties.Id,

            Type = itemType,

            Text = properties.Text or "",
            Icon = properties.Icon or "",
            Shortcut = properties.Shortcut or "",

            Enabled = properties.Enabled ~= false,
            Visible = properties.Visible ~= false,

            Checked = properties.Checked == true,

            CloseOnSelect = properties.CloseOnSelect,

            Callback = properties.Callback,
            Value = properties.Value,

            TextColor = properties.TextColor,

            Items = {}
        }

        if itemType ~= "Separator" then
            assert(
                type(item.Id) == "string"
                    and item.Id ~= "",
                "Menu items require a unique Id"
            )
        end

        if item.Id then
            assert(
                not index[item.Id],
                "Duplicate menu item: " .. item.Id
            )

            index[item.Id] = item
        end

        if item.Value == nil then
            item.Value = item.Id
        end

        if itemType == "Submenu" then
            for _, child in ipairs(
                properties.Items or {}
            ) do
                table.insert(
                    item.Items,
                    normalizeItem(child, index)
                )
            end
        end

        return item
    end

    local function copyItem(item)
        local result = table.clone(item)

        result.Items = {}

        for _, child in ipairs(item.Items) do
            table.insert(
                result.Items,
                copyItem(child)
            )
        end

        return result
    end

    local function removeFromIndex(item)
        if item.Id then
            itemIndex[item.Id] = nil
        end

        for _, child in ipairs(item.Items) do
            removeFromIndex(child)
        end
    end

    local function findItemList(list, id)
        for index, item in ipairs(list) do
            if item.Id == id then
                return list, index
            end

            if item.Type == "Submenu" then
                local foundList, foundIndex =
                    findItemList(item.Items, id)

                if foundList then
                    return foundList, foundIndex
                end
            end
        end

        return nil
    end

    local function getScreenSize()
        return instance.AbsoluteSize
    end

    local function getPointerPosition()
        local position =
            UserInputService:GetMouseLocation()

        if not screen.IgnoreGuiInset then
            local inset = GuiService:GetGuiInset()

            position -= inset
        end

        return position
    end

    local function toLocalPosition(position)
        return position - instance.AbsolutePosition
    end

    local function clampPosition(position, size)
        local screenSize = getScreenSize()

        return Vector2.new(
            math.clamp(
                position.X,
                0,
                math.max(0, screenSize.X - size.X)
            ),

            math.clamp(
                position.Y,
                0,
                math.max(0, screenSize.Y - size.Y)
            )
        )
    end

    local function isInsidePanel(panel, position)
        local origin = toLocalPosition(
            panel.Instance.AbsolutePosition
        )

        local size = panel.Instance.AbsoluteSize

        return position.X >= origin.X
            and position.X <= origin.X + size.X
            and position.Y >= origin.Y
            and position.Y <= origin.Y + size.Y
    end

    local function isInsideMenu(position)
        for _, panel in ipairs(panels) do
            if isInsidePanel(panel, position) then
                return true
            end
        end

        return false
    end

    local function getPanelHeight(list)
        local height = padding * 2
        local count = 0

        for _, item in ipairs(list) do
            if item.Visible then
                height += item.Type == "Separator"
                    and separatorHeight
                    or itemHeight

                count += 1
            end
        end

        if count > 1 then
            height += (count - 1) * spacing
        end

        return height
    end

    local function closePanelsAfter(depth)
        for index = #panels, depth + 1, -1 do
            local panel = panels[index]

            table.remove(panels, index)

            panelCleanup:Remove(
                panel.Cleanup,
                true
            )

            if panel.ParentItem then
                component.OnSubmenuClosed:Fire(
                    panel.ParentItem.Id
                )
            end
        end
    end

    local function updateRow(row)
        local item = row.Item

        local enabled = item.Enabled
            and component:IsEnabled()

        local highlighted = row.Hovered
            or row.Selected

        row.Instance.Interactable = enabled

        row.Instance.BackgroundColor3 =
            highlighted and enabled
                and colors.SurfaceHover
                or colors.Surface

        row.Label.TextColor3 = enabled
            and (item.TextColor or colors.Text)
            or colors.TextDisabled

        row.Shortcut.TextColor3 = enabled
            and colors.TextSecondary
            or colors.TextDisabled

        row.Icon.TextColor3 = enabled
            and colors.Accent
            or colors.TextDisabled

        if item.Type == "Checkbox" then
            row.Icon.Text = item.Checked
                and "✓"
                or ""
        else
            row.Icon.Text = item.Icon
        end
    end

    local function selectRow(panel, index)
        for rowIndex, row in ipairs(panel.Rows) do
            row.Selected = rowIndex == index

            updateRow(row)
        end

        panel.SelectedIndex = index

        local row = panel.Rows[index]

        if row then
            selectedId = row.Item.Id

            local relativeY =
                row.Instance.AbsolutePosition.Y
                - panel.Instance.AbsolutePosition.Y

            local canvasY =
                panel.Instance.CanvasPosition.Y

            local windowHeight =
                panel.Instance.AbsoluteWindowSize.Y

            if relativeY < 0 then
                canvasY += relativeY

            elseif relativeY + itemHeight
                > windowHeight then

                canvasY += relativeY
                    + itemHeight
                    - windowHeight
            end

            local maximumY = math.max(
                0,
                panel.Instance.AbsoluteCanvasSize.Y
                    - windowHeight
            )

            panel.Instance.CanvasPosition =
                Vector2.new(
                    0,
                    math.clamp(canvasY, 0, maximumY)
                )
        else
            selectedId = nil
        end
    end

    local function moveSelection(panel, direction)
        local count = #panel.Rows

        if count == 0 then
            return false
        end

        local index = panel.SelectedIndex

        if index == 0 and direction < 0 then
            index = 1
        end

        for _ = 1, count do
            index = ((index - 1 + direction) % count) + 1

            if panel.Rows[index].Item.Enabled then
                selectRow(panel, index)

                return true
            end
        end

        return false
    end

    local createPanel
    local openSubmenu

    createPanel = function(list, position, depth, parentItem)
        closePanelsAfter(depth - 1)

        local fullHeight = getPanelHeight(list)

        local screenSize = getScreenSize()

        local panelWidth = math.min(
            width,
            math.max(1, screenSize.X)
        )

        local panelHeight = math.min(
            fullHeight,
            math.max(1, screenSize.Y - 8)
        )

        local size = Vector2.new(
            panelWidth,
            panelHeight
        )

        position = clampPosition(
            position,
            size
        )

        local panelInstance = renderer.Scroll(instance, {
            Name = "MenuPanel_" .. depth,

            Position = UDim2.fromOffset(
                position.X,
                position.Y
            ),

            Size = UDim2.fromOffset(
                panelWidth,
                panelHeight
            ),

            BackgroundColor3 = options.BackgroundColor
                or colors.Surface,

            BackgroundTransparency =
                options.BackgroundTransparency or 0,

            BorderSizePixel = 0,

            CanvasSize = UDim2.fromOffset(
                0,
                fullHeight
            ),

            AutomaticCanvasSize =
                Enum.AutomaticSize.None,

            ScrollingDirection =
                Enum.ScrollingDirection.Y,

            ScrollBarThickness =
                fullHeight > panelHeight
                    and dimensions.ScrollbarThickness
                    or 0,

            ScrollBarImageColor3 =
                colors.TextSecondary,

            ClipsDescendants = true,

            Active = true,

            ZIndex = instance.ZIndex + depth * 10
        })

        renderer.Corner(
            panelInstance,
            options.CornerRadius
                or dimensions.CornerRadius
        )

        renderer.Stroke(panelInstance, {
            Color = options.BorderColor
                or colors.Border,

            Thickness = options.BorderThickness
                or dimensions.BorderThickness,

            ApplyStrokeMode =
                Enum.ApplyStrokeMode.Border
        })

        local currentCleanup =
            renderer.CreateCleanup()

        currentCleanup:Add(panelInstance)

        panelCleanup:Add(currentCleanup)

        local panel = {
            Instance = panelInstance,

            Cleanup = currentCleanup,

            Depth = depth,

            ParentItem = parentItem,

            Rows = {},

            SelectedIndex = 0
        }

        panels[depth] = panel

        local y = padding

        for _, item in ipairs(list) do
            if not item.Visible then
                continue
            end

            if item.Type == "Separator" then
                renderer.Box(panelInstance, {
                    Name = "Separator",

                    Position = UDim2.fromOffset(
                        padding + 4,
                        y + separatorHeight / 2
                    ),

                    Size = UDim2.new(
                        1, -(padding + 4) * 2,
                        0, 1
                    ),

                    BackgroundColor3 = colors.Border,

                    BorderSizePixel = 0,

                    ZIndex = panelInstance.ZIndex + 1
                })

                y += separatorHeight + spacing

                continue
            end

            local button = renderer.TextButton(
                panelInstance,
                {
                    Name = item.Id,

                    Position = UDim2.fromOffset(
                        padding,
                        y
                    ),

                    Size = UDim2.new(
                        1, -padding * 2,
                        0, itemHeight
                    ),

                    BackgroundColor3 = colors.Surface,

                    BorderSizePixel = 0,

                    Text = "",

                    AutoButtonColor = false,
                    Selectable = false,

                    ZIndex = panelInstance.ZIndex + 1
                }
            )

            renderer.Corner(button, 4)

            local icon = renderer.Text(button, {
                Name = "Icon",

                Position = UDim2.fromOffset(4, 0),

                Size = UDim2.new(
                    0, 22,
                    1, 0
                ),

                BackgroundTransparency = 1,

                Text = item.Icon,

                TextColor3 = colors.Accent,

                TextSize = typography.Normal,

                Font = Enum.Font.GothamBold,

                ZIndex = button.ZIndex + 1
            })

            local shortcutWidth =
                item.Shortcut ~= "" and 66 or 0

            local arrowWidth =
                item.Type == "Submenu" and 20 or 0

            local label = renderer.Text(button, {
                Name = "Label",

                Position = UDim2.fromOffset(30, 0),

                Size = UDim2.new(
                    1,
                    -(38 + shortcutWidth + arrowWidth),
                    1,
                    0
                ),

                BackgroundTransparency = 1,

                Text = item.Text,

                TextColor3 = colors.Text,

                TextSize = typography.Normal,

                Font = typography.Font,

                TextXAlignment =
                    Enum.TextXAlignment.Left,

                TextTruncate =
                    Enum.TextTruncate.AtEnd,

                ZIndex = button.ZIndex + 1
            })

            local shortcut = renderer.Text(button, {
                Name = "Shortcut",

                AnchorPoint = Vector2.new(1, 0),

                Position = UDim2.new(
                    1, -(8 + arrowWidth),
                    0, 0
                ),

                Size = UDim2.new(
                    0, shortcutWidth,
                    1, 0
                ),

                BackgroundTransparency = 1,

                Text = item.Shortcut,

                TextColor3 = colors.TextSecondary,

                TextSize = typography.Small or 12,

                Font = typography.Font,

                TextXAlignment =
                    Enum.TextXAlignment.Right,

                TextTruncate =
                    Enum.TextTruncate.AtEnd,

                ZIndex = button.ZIndex + 1
            })

            if item.Type == "Submenu" then
                renderer.Text(button, {
                    Name = "Arrow",

                    AnchorPoint = Vector2.new(1, 0),

                    Position = UDim2.new(
                        1, -4,
                        0, 0
                    ),

                    Size = UDim2.new(
                        0, 16,
                        1, 0
                    ),

                    BackgroundTransparency = 1,

                    Text = "›",

                    TextColor3 = colors.TextSecondary,

                    TextSize = 20,

                    Font = Enum.Font.GothamBold,

                    ZIndex = button.ZIndex + 1
                })
            end

            local row = {
                Instance = button,

                Item = item,

                Label = label,
                Icon = icon,
                Shortcut = shortcut,

                Hovered = false,
                Selected = false
            }

            table.insert(panel.Rows, row)

            local rowIndex = #panel.Rows

            currentCleanup:Add(
                button.MouseEnter:Connect(function()
                    if not item.Enabled
                        or not component:IsEnabled() then

                        return
                    end

                    row.Hovered = true

                    selectRow(panel, rowIndex)

                    if item.Type == "Submenu" then
                        openSubmenu(panel, row)
                    else
                        closePanelsAfter(depth)
                    end
                end)
            )

            currentCleanup:Add(
                button.MouseLeave:Connect(function()
                    row.Hovered = false

                    updateRow(row)
                end)
            )

            currentCleanup:Add(
                button.Activated:Connect(function()
                    if not item.Enabled
                        or not component:IsEnabled() then

                        return
                    end

                    if item.Type == "Submenu" then
                        openSubmenu(panel, row)
                    else
                        component:SelectItem(item.Id)
                    end
                end)
            )

            updateRow(row)

            y += itemHeight + spacing
        end

        return panel
    end

    openSubmenu = function(panel, row)
        local item = row.Item

        if item.Type ~= "Submenu"
            or not item.Enabled then

            return false
        end

        local existing = panels[panel.Depth + 1]

        if existing
            and existing.ParentItem == item then

            return true
        end

        closePanelsAfter(panel.Depth)

        local panelPosition = toLocalPosition(
            panel.Instance.AbsolutePosition
        )

        local rowPosition = toLocalPosition(
            row.Instance.AbsolutePosition
        )

        local position = Vector2.new(
            panelPosition.X
                + panel.Instance.AbsoluteSize.X
                + 3,

            rowPosition.Y
        )

        local screenSize = getScreenSize()

        if position.X + width > screenSize.X then
            position = Vector2.new(
                panelPosition.X - width - 3,
                rowPosition.Y
            )
        end

        createPanel(
            item.Items,
            position,
            panel.Depth + 1,
            item
        )

        component.OnSubmenuOpened:Fire(item.Id)

        return true
    end

    local function refresh()
        if not opened or not panels[1] then
            return
        end

        local position = toLocalPosition(
            panels[1].Instance.AbsolutePosition
        )

        closePanelsAfter(0)

        createPanel(
            items,
            position,
            1
        )

        selectedId = nil
    end

    local baseEnable = component.Enable
    local baseDisable = component.Disable
    local baseReset = component.Reset
    local baseDestroy = component.Destroy

    function component:GetScreen()
        return screen
    end

    function component:Open(position)
        if self:IsDestroyed()
            or self._destroying
            or not self:IsEnabled() then

            return false
        end

        position = position or getPointerPosition()

        assert(
            typeof(position) == "Vector2",
            "Expected a Vector2 position"
        )

        local existing = activeMenus[screen]

        if existing
            and existing ~= self
            and not existing:IsDestroyed() then

            existing:Close("Replaced")
        end

        if opened then
            self:Close("Reopened")
        end

        opened = true
        selectedId = nil

        activeMenus[screen] = self

        instance.Visible = true

        createPanel(
            items,
            position,
            1
        )

        self.OnOpened:Fire(position)
        self.OnShow:Fire()

        return true
    end

    function component:OpenAtCursor()
        return self:Open(
            getPointerPosition()
        )
    end

    function component:OpenAtTarget(value)
        value = unwrap(value) or target

        if not value or not value:IsA("GuiObject") then
            return false
        end

        local position = toLocalPosition(
            value.AbsolutePosition
        )

        position += Vector2.new(
            0,
            value.AbsoluteSize.Y + 3
        )

        return self:Open(position)
    end

    function component:Close(reason)
        if not opened then
            return false
        end

        opened = false

        selectedId = nil

        closePanelsAfter(0)

        instance.Visible = false

        if activeMenus[screen] == self then
            activeMenus[screen] = nil
        end

        self.OnClosed:Fire(
            reason or "Closed"
        )

        self.OnHide:Fire()

        return true
    end

    function component:Toggle(position)
        if opened then
            return self:Close("Toggle")
        end

        return self:Open(position)
    end

    function component:Show()
        return self:Open()
    end

    function component:Hide()
        return self:Close("Hidden")
    end

    function component:IsOpen()
        return opened
    end

    function component:IsVisible()
        return opened
            and not self:IsDestroyed()
            and instance.Visible
    end

    function component:GetSelectedItem()
        return selectedId
    end

    function component:GetItem(id)
        local item = itemIndex[id]

        return item and copyItem(item) or nil
    end

    function component:GetItems()
        local result = {}

        for _, item in ipairs(items) do
            table.insert(
                result,
                copyItem(item)
            )
        end

        return result
    end

    function component:GetItemCount()
        return #items
    end

    function component:HasItem(id)
        return itemIndex[id] ~= nil
    end

    function component:AddItem(properties, parentId)
        local list = items

        if parentId then
            local parentItem = itemIndex[parentId]

            assert(
                parentItem
                    and parentItem.Type == "Submenu",
                "Invalid parent submenu"
            )

            list = parentItem.Items
        end

        local temporaryIndex = table.clone(itemIndex)

        local item = normalizeItem(
            properties,
            temporaryIndex
        )

        itemIndex = temporaryIndex

        table.insert(list, item)

        refresh()

        self.OnItemAdded:Fire(
            item.Id,
            copyItem(item),
            parentId
        )

        return item.Id
    end

    function component:AddSeparator(parentId)
        return self:AddItem({
            Type = "Separator"
        }, parentId)
    end

    function component:RemoveItem(id)
        local list, index = findItemList(
            items,
            id
        )

        if not list then
            return false
        end

        local item = table.remove(list, index)

        removeFromIndex(item)

        refresh()

        self.OnItemRemoved:Fire(
            id,
            copyItem(item)
        )

        return true
    end

    function component:SetItems(newItems)
        assert(
            type(newItems) == "table",
            "Expected a menu item list"
        )

        local normalized = {}
        local newIndex = {}

        for _, properties in ipairs(newItems) do
            table.insert(
                normalized,
                normalizeItem(
                    properties,
                    newIndex
                )
            )
        end

        items = normalized
        itemIndex = newIndex

        refresh()

        self.OnChanged:Fire("Items")

        return self
    end

    function component:ClearItems()
        return self:SetItems({})
    end

    function component:SetItemEnabled(id, enabled)
        local item = itemIndex[id]

        if not item then
            return false
        end

        item.Enabled = enabled == true

        refresh()

        self.OnChanged:Fire(
            "Enabled",
            id,
            item.Enabled
        )

        return true
    end

    function component:IsItemEnabled(id)
        local item = itemIndex[id]

        return item ~= nil
            and item.Enabled
    end

    function component:SetItemVisible(id, visible)
        local item = itemIndex[id]

        if not item then
            return false
        end

        item.Visible = visible == true

        refresh()

        self.OnChanged:Fire(
            "Visible",
            id,
            item.Visible
        )

        return true
    end

    function component:SetItemText(id, text)
        local item = itemIndex[id]

        if not item then
            return false
        end

        item.Text = tostring(text)

        refresh()

        self.OnChanged:Fire(
            "Text",
            id,
            item.Text
        )

        return true
    end

    function component:SetItemIcon(id, icon)
        local item = itemIndex[id]

        if not item then
            return false
        end

        item.Icon = tostring(icon)

        refresh()

        return true
    end

    function component:SetItemShortcut(id, shortcut)
        local item = itemIndex[id]

        if not item then
            return false
        end

        item.Shortcut = tostring(shortcut)

        refresh()

        return true
    end

    function component:SetItemCallback(id, callback)
        local item = itemIndex[id]

        if not item then
            return false
        end

        assert(
            callback == nil
                or type(callback) == "function",
            "Expected a callback function or nil"
        )

        item.Callback = callback

        return true
    end

    function component:SetItemValue(id, value)
        local item = itemIndex[id]

        if not item then
            return false
        end

        item.Value = value

        return true
    end

    function component:SetItemChecked(id, checked, silent)
        local item = itemIndex[id]

        if not item
            or item.Type ~= "Checkbox" then

            return false
        end

        checked = checked == true

        if item.Checked == checked then
            return true
        end

        local previous = item.Checked

        item.Checked = checked

        for _, panel in ipairs(panels) do
            for _, row in ipairs(panel.Rows) do
                if row.Item == item then
                    updateRow(row)
                end
            end
        end

        if not silent then
            self.OnItemChecked:Fire(
                id,
                checked,
                previous
            )

            self.OnChanged:Fire(
                "Checked",
                id,
                checked,
                previous
            )
        end

        return true
    end

    function component:IsItemChecked(id)
        local item = itemIndex[id]

        return item ~= nil
            and item.Type == "Checkbox"
            and item.Checked
    end

    function component:ToggleItem(id, silent)
        local item = itemIndex[id]

        if not item
            or item.Type ~= "Checkbox" then

            return false
        end

        return self:SetItemChecked(
            id,
            not item.Checked,
            silent
        )
    end

    function component:SelectItem(id)
        local item = itemIndex[id]

        if not item
            or not item.Enabled
            or not item.Visible
            or not self:IsEnabled()
            or item.Type == "Separator"
            or item.Type == "Submenu" then

            return false
        end

        local checked = item.Checked

        if item.Type == "Checkbox" then
            checked = not checked
        end

        local callbackResult

        if type(item.Callback) == "function" then
            local success, result = pcall(
                item.Callback,
                item.Value,
                checked,
                self
            )

            if not success then
                warn(
                    "[DawnGUI] Context menu callback failed:",
                    result
                )

                return false, result
            end

            callbackResult = result
        end

        if self:IsDestroyed() or self._destroying then
            return true
        end

        if itemIndex[id] ~= item then
            return true
        end

        if item.Type == "Checkbox" then
            self:SetItemChecked(
                id,
                checked
            )
        end

        self.OnItemSelected:Fire(
            id,
            item.Value,
            checked
        )

        local shouldClose = item.CloseOnSelect

        if shouldClose == nil then
            shouldClose = closeOnSelect
        end

        if shouldClose and callbackResult ~= false then
            self:Close("Selected")
        end

        return true
    end

    function component:SetTarget(value)
        value = unwrap(value)

        assert(
            value == nil
                or value:IsA("GuiObject"),
            "Expected a GuiObject target or nil"
        )

        if value then
            assert(
                value:FindFirstAncestorWhichIsA(
                    "ScreenGui"
                ) == screen,
                "Target must belong to the same ScreenGui"
            )
        end

        local previous = target

        targetCleanup:Clean()

        target = value

        if target then
            targetCleanup:Add(
                target.InputBegan:Connect(function(input)
                    if not self:IsEnabled() then
                        return
                    end

                    if input.UserInputType
                        == Enum.UserInputType.MouseButton2 then

                        self:OpenAtCursor()
                    end
                end)
            )

            targetCleanup:Add(
                target.Destroying:Connect(function()
                    self:Close("TargetDestroyed")

                    self:SetTarget(nil)
                end)
            )

            targetCleanup:Add(
                target:GetPropertyChangedSignal("Visible")
                    :Connect(function()
                        if not target.Visible then
                            self:Close("TargetHidden")
                        end
                    end)
            )
        end

        self.OnTargetChanged:Fire(
            target,
            previous
        )

        return self
    end

    function component:GetTarget()
        return target
    end

    function component:SetWidth(value)
        assert(
            type(value) == "number"
                and value >= 80
                and value < math.huge,
            "Invalid menu width"
        )

        width = value

        refresh()

        return self
    end

    function component:GetWidth()
        return width
    end

    function component:SetItemHeight(value)
        assert(
            type(value) == "number"
                and value > 0
                and value < math.huge,
            "Invalid item height"
        )

        itemHeight = value

        refresh()

        return self
    end

    function component:SetCloseOnSelect(enabled)
        closeOnSelect = enabled == true

        return self
    end

    function component:SetCloseOnOutsideClick(enabled)
        closeOnOutsideClick = enabled == true

        return self
    end

    function component:SetCloseOnEscape(enabled)
        closeOnEscape = enabled == true

        return self
    end

    function component:Refresh()
        refresh()

        return self
    end

    function component:Enable()
        baseEnable(self)

        refresh()

        return self
    end

    function component:Disable()
        baseDisable(self)

        self:Close("Disabled")

        return self
    end

    function component:SetEnabled(enabled)
        if enabled then
            return self:Enable()
        end

        return self:Disable()
    end

    local initialItems = {}

    function component:Reset()
        baseReset(self)

        self:Close("Reset")

        self:SetItems(initialItems)

        return self
    end

    function component:Destroy()
        if self:IsDestroyed() or self._destroying then
            return
        end

        self._destroying = true

        self:Close("Destroyed")

        self.OnDestroy:Fire()

        if activeMenus[screen] == self then
            activeMenus[screen] = nil
        end

        self:DisconnectAll()

        cleanup:Destroy()

        table.clear(items)
        table.clear(itemIndex)
        table.clear(panels)

        target = nil

        baseDestroy(self)
    end

    component:Connect(
        UserInputService.InputBegan,
        function(input, gameProcessed)
            if not opened
                or not component:IsEnabled() then

                return
            end

            local inputType = input.UserInputType

            if inputType == Enum.UserInputType.MouseButton1
                or inputType == Enum.UserInputType.MouseButton2
                or inputType == Enum.UserInputType.Touch then

                local position

                if inputType == Enum.UserInputType.Touch then
                    position = Vector2.new(
                        input.Position.X,
                        input.Position.Y
                    )

                    if not screen.IgnoreGuiInset then
                        local inset = GuiService:GetGuiInset()

                        position -= inset
                    end
                else
                    position = getPointerPosition()
                end

                if closeOnOutsideClick
                    and not isInsideMenu(position) then

                    -- Defer so the target can process a
                    -- new right-click before dismissal.
                    local rootPanel = panels[1]

                    task.defer(function()
                        if not component:IsDestroyed()
                            and opened
                            and panels[1] == rootPanel then

                            component:Close(
                                "OutsideClick"
                            )
                        end
                    end)
                end

                return
            end

            if systems.Input.IsTyping() then
                return
            end

            if input.KeyCode == Enum.KeyCode.Escape then
                if closeOnEscape then
                    component:Close("Escape")
                end

                return
            end

            if gameProcessed then
                return
            end

            local panel = panels[#panels]

            if not panel then
                return
            end

            local key = input.KeyCode

            if key == Enum.KeyCode.Down then
                moveSelection(panel, 1)

            elseif key == Enum.KeyCode.Up then
                moveSelection(panel, -1)

            elseif key == Enum.KeyCode.Right then
                local row =
                    panel.Rows[panel.SelectedIndex]

                if row
                    and row.Item.Type == "Submenu" then

                    openSubmenu(panel, row)

                    local submenu = panels[#panels]

                    moveSelection(submenu, 1)
                end

            elseif key == Enum.KeyCode.Left then
                if panel.Depth > 1 then
                    closePanelsAfter(panel.Depth - 1)

                    local previousPanel =
                        panels[#panels]

                    local previousRow =
                        previousPanel.Rows[
                            previousPanel.SelectedIndex
                        ]

                    selectedId = previousRow
                        and previousRow.Item.Id
                        or nil
                end

            elseif key == Enum.KeyCode.Return
                or key == Enum.KeyCode.KeypadEnter
                or key == Enum.KeyCode.Space then

                local row =
                    panel.Rows[panel.SelectedIndex]

                if row and row.Item.Enabled then
                    if row.Item.Type == "Submenu" then
                        openSubmenu(panel, row)

                        moveSelection(
                            panels[#panels],
                            1
                        )
                    else
                        component:SelectItem(
                            row.Item.Id
                        )
                    end
                end
            end
        end
    )

    component:Connect(
        UserInputService.WindowFocusReleased,
        function()
            component:Close("WindowFocusLost")
        end
    )

    component:Connect(
        instance:GetPropertyChangedSignal("AbsoluteSize"),
        function()
            if opened then
                refresh()
            end
        end
    )

    component:Connect(
        screen:GetPropertyChangedSignal("Enabled"),
        function()
            if not screen.Enabled then
                component:Close("ScreenHidden")
            end
        end
    )

    component.Enabled = options.Enabled ~= false

    component:SetItems(options.Items or {})

    initialItems = component:GetItems()

    local initialTarget = options.Target

    if not initialTarget
        and parent
        and parent:IsA("GuiObject") then

        initialTarget = parent
    end

    if initialTarget then
        component:SetTarget(initialTarget)
    end

    if options.Visible == true then
        component:Open(options.OpenPosition)
    end

    return component
end

function ContextMenu.GetActive(screen)
    local menu = activeMenus[screen]

    if menu and not menu:IsDestroyed() then
        return menu
    end

    return nil
end

function ContextMenu.CloseActive(screen)
    local menu = ContextMenu.GetActive(screen)

    if menu then
        return menu:Close("CloseActive")
    end

    return false
end

function ContextMenu.CloseAll()
    local menus = {}

    for _, menu in pairs(activeMenus) do
        table.insert(menus, menu)
    end

    for _, menu in ipairs(menus) do
        if not menu:IsDestroyed() then
            menu:Close("CloseAll")
        end
    end
end

return ContextMenu
