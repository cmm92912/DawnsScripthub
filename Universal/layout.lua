-- Dawn's Scriptbase
-- Universal/layout.lua
-- Top tabs, side tabs and optional left lists around the main panel.

local TAB_WIDTH = 110
local TAB_HEIGHT = 34
local TAB_GAP = 6
local TAB_MARGIN = 28       -- gap before the first top tab (clears the panel's rounded corner)

local SIDE_WIDTH = 150
local SIDE_HEIGHT = 52
local SIDE_GAP = 8
local SIDE_TOP = 24         -- distance from the panel's top edge to the first side tab

local LIST_WIDTH = 150
local LIST_ITEM_HEIGHT = 34
local CONTENT_PADDING = 16

local PANEL_STROKE = 3      -- thickness of the main panel outline (from guidraw.lua)
local TAB_STROKE = 2
local PAD = 4               -- room around a tab so its outline isn't clipped
local EXTRA = 24            -- how far a tab body runs past its clip (this is what "opens" the tab)
local RADIUS = 10

return function(GUI, GuiData, Style)
    local panel = GuiData.Panel

    local fill = Style.Fill
    local outline = Style.Outline
    local selectedColor = Style.Selected
    local textColor = Style.Text
    local strokeTransparency = Style.StrokeTransparency or 0.35
    local fillTransparency = panel.BackgroundTransparency

    -- Everything filled with the panel color, so the opacity setting can change them together.
    local fills = setmetatable({}, {__mode = "k"})
    local white = Color3.new(1, 1, 1)

    local function AddCorner(object, radius)
        local corner = Instance.new("UICorner")

        corner.CornerRadius = UDim.new(0, radius)
        corner.Parent = object

        return corner
    end

    local function AddStroke(object, color, thickness)
        local stroke = Instance.new("UIStroke")

        stroke.Color = color
        stroke.Thickness = thickness
        stroke.Transparency = strokeTransparency
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = object

        return stroke
    end

    local function AddList(parent, padding)
        local list = Instance.new("UIListLayout")

        list.Padding = UDim.new(0, padding)
        list.SortOrder = Enum.SortOrder.LayoutOrder
        list.Parent = parent

        return list
    end

    local function NewLabel(parent, text, size, font)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.Text = text
        label.TextSize = size or 15
        label.Font = font or Enum.Font.GothamMedium
        label.TextColor3 = textColor
        label.TextWrapped = true
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.Parent = parent

        return label
    end

    -- Tabs

    local function NewTab(kind, text)
        local tab = {
            Kind = kind,
            Selected = false,
            Hovered = false
        }

        -- The wrapper clips the body so one edge of the tab is left open.
        local wrapper = Instance.new("Frame")

        wrapper.Name = kind .. "Tab"
        wrapper.BackgroundTransparency = 1
        wrapper.BorderSizePixel = 0
        wrapper.ClipsDescendants = true
        wrapper.Parent = panel

        local body = Instance.new("TextButton")

        body.Name = "Body"
        body.AutoButtonColor = false
        body.Text = ""
        body.BorderSizePixel = 0
        body.BackgroundColor3 = fill
        body.BackgroundTransparency = fillTransparency
        fills[body] = true
        body.Parent = wrapper

        AddCorner(body, RADIUS)

        local stroke = AddStroke(body, outline, TAB_STROKE)
        local label = NewLabel(body, text, 15)

        if kind == "Top" then
            label.Position = UDim2.fromOffset(6, 0)
            label.Size = UDim2.new(1, -12, 0, TAB_HEIGHT)
        else
            label.Position = UDim2.fromOffset(EXTRA + 6, 0)
            label.Size = UDim2.new(1, -(EXTRA + 12), 1, 0)
        end

        function tab.Update()
            stroke.Color = tab.Selected and selectedColor or outline
            label.TextTransparency = tab.Selected and 0 or 0.3

            if tab.Hovered and not tab.Selected then
                body.BackgroundColor3 = fill:Lerp(white, 0.08)
            else
                body.BackgroundColor3 = fill
            end
        end

        body.MouseEnter:Connect(function()
            tab.Hovered = true
            tab.Update()
        end)

        body.MouseLeave:Connect(function()
            tab.Hovered = false
            tab.Update()
        end)

        body.Activated:Connect(function()
            if tab.OnClick then
                tab.OnClick()
            end
        end)

        tab.Wrapper = wrapper
        tab.Body = body
        tab.Label = label
        tab.Stroke = stroke

        return tab
    end

    -- A selected tab runs 1px into the panel so it covers the panel's outline
    -- under it (the tab flows into the body). Unselected tabs stop short of the
    -- outline, so the panel's line stays visible under them.

    local function ApplyTop(tab)
        local bottom = tab.Selected and 1 or -PANEL_STROKE

        tab.Wrapper.Position = UDim2.fromOffset(tab.X - PAD, -TAB_HEIGHT - PAD)
        tab.Wrapper.Size = UDim2.fromOffset(TAB_WIDTH + PAD * 2, TAB_HEIGHT + PAD + bottom)

        tab.Body.Position = UDim2.fromOffset(PAD, PAD)
        tab.Body.Size = UDim2.fromOffset(TAB_WIDTH, TAB_HEIGHT + EXTRA)

        tab.Update()
    end

    local function ApplySide(tab)
        local left = tab.Selected and -1 or PANEL_STROKE

        tab.Wrapper.Position = UDim2.new(1, left, 0, tab.Y - PAD)
        tab.Wrapper.Size = UDim2.fromOffset(SIDE_WIDTH + PAD - left, SIDE_HEIGHT + PAD * 2)

        tab.Body.Position = UDim2.fromOffset(-EXTRA - left, PAD)
        tab.Body.Size = UDim2.fromOffset(EXTRA + SIDE_WIDTH, SIDE_HEIGHT)

        tab.Update()
    end

    -- Pages

    local content = Instance.new("Frame")

    content.Name = "Content"
    content.BackgroundTransparency = 1
    content.BorderSizePixel = 0
    content.Position = UDim2.fromOffset(CONTENT_PADDING, CONTENT_PADDING)
    content.Size = UDim2.new(1, -CONTENT_PADDING * 2, 1, -CONTENT_PADDING * 2)
    content.Parent = panel

    local function NewPage()
        local page = {
            Items = {},
            ItemOrder = {},
            SelectedItem = nil,
            List = nil
        }

        -- Root fills the content area. Put absolutely-positioned things here.
        local root = Instance.new("Frame")

        root.Name = "Page"
        root.BackgroundTransparency = 1
        root.BorderSizePixel = 0
        root.Size = UDim2.fromScale(1, 1)
        root.Visible = false
        root.Parent = content

        -- Frame stacks its children top to bottom (LayoutOrder). Put widgets here.
        -- It scrolls (and clips), so a small, resized menu never spills past the window.
        local frame = Instance.new("ScrollingFrame")

        frame.Name = "Frame"
        frame.BackgroundTransparency = 1
        frame.BorderSizePixel = 0
        frame.Size = UDim2.fromScale(1, 1)
        frame.CanvasSize = UDim2.new()
        frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
        frame.ScrollBarThickness = 4
        frame.ScrollBarImageColor3 = outline
        -- Content moves left of the scrollbar (only while there is one).
        frame.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
        frame.Parent = root

        local framePadding = Instance.new("UIPadding")

        framePadding.PaddingRight = UDim.new(0, 6)
        framePadding.Parent = frame

        AddList(frame, 8)

        page.Root = root
        page.Frame = frame

        local function RefreshItems()
            for _, id in ipairs(page.ItemOrder) do
                local item = page.Items[id]
                local selected = id == page.SelectedItem

                item.Frame.Visible = selected
                item.Stroke.Color = selected and selectedColor or outline
                item.Button.TextTransparency = selected and 0 or 0.3
            end
        end

        -- Adds an entry to the optional left list and returns the frame for its content.
        function page:AddListItem(id, text)
            assert(not page.Items[id], "Duplicate list item: " .. tostring(id))

            if not page.List then
                local column = Instance.new("Frame")

                column.Name = "List"
                column.BackgroundTransparency = 1
                column.BorderSizePixel = 0
                column.Size = UDim2.new(0, LIST_WIDTH, 1, 0)
                column.Parent = root

                AddList(column, 6)

                page.List = column
                frame.Visible = false
            end

            local button = Instance.new("TextButton")

            button.Name = "Item_" .. tostring(id)
            button.AutoButtonColor = false
            button.BorderSizePixel = 0
            button.BackgroundColor3 = fill
            button.BackgroundTransparency = fillTransparency
            fills[button] = true
            button.Size = UDim2.new(1, 0, 0, LIST_ITEM_HEIGHT)
            button.LayoutOrder = #page.ItemOrder + 1

            button.Text = text
            button.TextSize = 14
            button.Font = Enum.Font.GothamMedium
            button.TextColor3 = textColor
            button.TextTruncate = Enum.TextTruncate.AtEnd

            button.Parent = page.List

            AddCorner(button, RADIUS)

            local stroke = AddStroke(button, outline, TAB_STROKE)

            local itemFrame = Instance.new("Frame")

            itemFrame.Name = "Item_" .. tostring(id)
            itemFrame.BackgroundTransparency = 1
            itemFrame.BorderSizePixel = 0
            itemFrame.Position = UDim2.fromOffset(LIST_WIDTH + 12, 0)
            itemFrame.Size = UDim2.new(1, -(LIST_WIDTH + 12), 1, 0)
            itemFrame.Visible = false
            itemFrame.Parent = root

            AddList(itemFrame, 8)

            page.Items[id] = {
                Button = button,
                Stroke = stroke,
                Frame = itemFrame
            }

            table.insert(page.ItemOrder, id)

            page.SelectedItem = page.SelectedItem or id

            button.Activated:Connect(function()
                page:SelectItem(id)
            end)

            RefreshItems()

            return itemFrame
        end

        function page:SelectItem(id)
            assert(page.Items[id], "Unknown list item: " .. tostring(id))

            page.SelectedItem = id

            RefreshItems()
        end

        return page
    end

    -- Layout object

    local sides = {}
    local sideOrder = {}
    local currentSide = nil
    local created = 0

    -- Side tabs are sorted by Order (lower = higher up), then by when they were added.
    local function SortSides()
        table.sort(sideOrder, function(a, b)
            local first, second = sides[a], sides[b]

            if first.Order ~= second.Order then
                return first.Order < second.Order
            end

            return first.Created < second.Created
        end)
    end

    local sideTabsVisible = true

    local function Refresh()
        local shown = 0

        for _, sideId in ipairs(sideOrder) do
            local side = sides[sideId]
            local active = sideId == currentSide

            -- Hidden sides (Settings) have no tab of their own on the right.
            if not side.Hidden then
                side.Tab.Y = SIDE_TOP + shown * (SIDE_HEIGHT + SIDE_GAP)
                shown = shown + 1
            else
                side.Tab.Y = SIDE_TOP
            end

            side.Tab.Selected = active
            ApplySide(side.Tab)
            side.Tab.Wrapper.Visible = sideTabsVisible and not side.Hidden

            for _, topId in ipairs(side.TopOrder) do
                local top = side.Tops[topId]
                local selected = active and topId == side.SelectedTop

                top.Tab.Wrapper.Visible = active
                top.Tab.Selected = selected
                ApplyTop(top.Tab)

                top.Page.Root.Visible = selected
            end
        end
    end

    local layout = {}

    -- order is optional: lower numbers sit higher. Tabs with the same order keep
    -- the order they were added in.
    -- hidden = true makes a side with no tab on the right; open it with SelectSide.
    function layout:AddSide(id, text, order, hidden)
        assert(not sides[id], "Duplicate side tab: " .. tostring(id))

        local tab = NewTab("Side", text)

        created = created + 1

        local side = {
            Id = id,
            Tab = tab,
            Tops = {},
            TopOrder = {},
            SelectedTop = nil,
            Order = order or 500,
            Created = created,
            Hidden = hidden == true
        }

        sides[id] = side

        table.insert(sideOrder, id)
        SortSides()

        tab.OnClick = function()
            layout:SelectSide(id)
        end

        if not side.Hidden then
            currentSide = currentSide or id
        end

        Refresh()

        return side
    end

    -- Adds a top tab under a side tab and returns its page.
    function layout:AddTop(sideId, id, text)
        local side = sides[sideId]

        assert(side, "Unknown side tab: " .. tostring(sideId))
        assert(not side.Tops[id], "Duplicate top tab: " .. tostring(id))

        local tab = NewTab("Top", text)

        tab.X = TAB_MARGIN + #side.TopOrder * (TAB_WIDTH + TAB_GAP)

        local page = NewPage()

        side.Tops[id] = {
            Tab = tab,
            Page = page
        }

        table.insert(side.TopOrder, id)

        tab.OnClick = function()
            layout:SelectTop(sideId, id)
        end

        side.SelectedTop = side.SelectedTop or id

        Refresh()

        return page
    end

    function layout:SelectSide(id)
        assert(sides[id], "Unknown side tab: " .. tostring(id))

        currentSide = id

        Refresh()
    end

    function layout:SelectTop(sideId, id)
        local side = sides[sideId]

        assert(side and side.Tops[id], "Unknown top tab")

        side.SelectedTop = id

        Refresh()
    end

    function layout:SetSideText(id, text)
        local side = sides[id]

        if side then
            side.Tab.Label.Text = tostring(text)
        end
    end

    function layout:GetPage(sideId, id)
        local side = sides[sideId]

        return side and side.Tops[id] and side.Tops[id].Page or nil
    end

    function layout:GetCurrentSide()
        return currentSide
    end

    -- Removes a side tab with all of its top tabs and pages.
    function layout:RemoveSide(id)
        local side = sides[id]

        if not side then
            return false
        end

        for _, topId in ipairs(side.TopOrder) do
            local top = side.Tops[topId]

            top.Tab.Wrapper:Destroy()
            top.Page.Root:Destroy()
        end

        side.Tab.Wrapper:Destroy()

        sides[id] = nil

        local index = table.find(sideOrder, id)

        if index then
            table.remove(sideOrder, index)
        end

        if currentSide == id then
            currentSide = sideOrder[1]
        end

        Refresh()

        return true
    end

    function layout:HasSide(id)
        return sides[id] ~= nil
    end

    function layout:HasTop(sideId, id)
        local side = sides[sideId]

        return side ~= nil and side.Tops[id] ~= nil
    end

    function layout:GetSelectedTop(sideId)
        local side = sides[sideId]

        return side and side.SelectedTop or nil
    end

    -- Shows or hides every side tab on the right (Settings hides them).
    function layout:SetSideTabsVisible(visible)
        sideTabsVisible = visible == true

        Refresh()
    end

    -- Background transparency of every panel-colored tab and list item.
    function layout:SetFillTransparency(transparency)
        fillTransparency = transparency

        for object in pairs(fills) do
            object.BackgroundTransparency = transparency
        end
    end

    -- Side tab ids from top to bottom.
    function layout:GetSideIds()
        return table.clone(sideOrder)
    end

    return layout
end
