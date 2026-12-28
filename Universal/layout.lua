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
            local base = tab.Selected and 0 or 0.3
            label.TextTransparency = 1 - (1 - base) * (tab.Alpha or 1)

            if tab.Hovered and not tab.Selected and (tab.Alpha or 1) > 0.5 then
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

        -- Scroll the tab strip with the mouse wheel.
        body.MouseWheelForward:Connect(function()
            if tab.OnScroll then tab.OnScroll(-1) end
        end)

        body.MouseWheelBackward:Connect(function()
            if tab.OnScroll then tab.OnScroll(1) end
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

    -- Scrolling: the tab strips scroll smoothly with the mouse wheel (over any tab), and tabs
    -- fade out near the ends of the strip instead of being cut off.
    local FADE = 36          -- px over which a tab fades at a strip's end
    local WHEEL_STEP = 70    -- px per wheel notch
    local SMOOTH = 14        -- higher = snappier
    local END_GAP = 10       -- room left at the far end of a strip

    local sideScroll, sideTarget = 0, 0
    local Refresh

    local function TopRegion()
        return TAB_MARGIN, math.max(TAB_MARGIN + TAB_WIDTH, panel.AbsoluteSize.X - END_GAP)
    end

    local function SideRegion()
        return SIDE_TOP, math.max(SIDE_TOP + SIDE_HEIGHT, panel.AbsoluteSize.Y - END_GAP)
    end

    local function VisibleSideCount()
        local n = 0
        for _, id in ipairs(sideOrder) do if not sides[id].Hidden then n = n + 1 end end
        return n
    end

    local function TopMax(side)
        local first, last = TopRegion()
        local length = #side.TopOrder * (TAB_WIDTH + TAB_GAP) - TAB_GAP
        return math.max(0, length - (last - first))
    end

    local function SideMax()
        local first, last = SideRegion()
        local length = VisibleSideCount() * (SIDE_HEIGHT + SIDE_GAP) - SIDE_GAP
        return math.max(0, length - (last - first))
    end

    local function ScrollTop(notches)
        local side = sides[currentSide]
        if not side then return end
        side.TopTarget = math.clamp((side.TopTarget or 0) + notches * WHEEL_STEP, 0, TopMax(side))
    end

    local function ScrollSide(notches)
        sideTarget = math.clamp(sideTarget + notches * WHEEL_STEP, 0, SideMax())
    end

    -- How visible a tab is (0-1) from where it sits in its strip.
    local function EdgeAlpha(pos, size, first, last)
        local fromStart = (pos - first) / FADE + 1
        local fromEnd = (last - (pos + size)) / FADE + 1
        return math.clamp(math.min(fromStart, fromEnd), 0, 1)
    end

    local function SetAlpha(tab, alpha)
        tab.Alpha = alpha
        tab.Wrapper.Visible = tab.Wrapper.Visible and alpha > 0.01
        tab.Body.BackgroundTransparency = 1 - (1 - fillTransparency) * alpha
        tab.Stroke.Transparency = 1 - (1 - strokeTransparency) * alpha
        tab.Update()
    end

    Refresh = function()
        local tFirst, tLast = TopRegion()
        local sFirst, sLast = SideRegion()
        sideTarget = math.clamp(sideTarget, 0, SideMax())
        sideScroll = math.clamp(sideScroll, 0, math.max(SideMax(), sideScroll))

        local shown = 0

        for _, sideId in ipairs(sideOrder) do
            local side = sides[sideId]
            local active = sideId == currentSide
            local alpha = 1

            -- Hidden sides (Settings) have no tab of their own on the right.
            if not side.Hidden then
                side.Tab.Y = SIDE_TOP + shown * (SIDE_HEIGHT + SIDE_GAP) - sideScroll
                alpha = EdgeAlpha(side.Tab.Y, SIDE_HEIGHT, sFirst, sLast)
                shown = shown + 1
            else
                side.Tab.Y = SIDE_TOP
            end

            side.Tab.Selected = active
            side.Tab.OnScroll = ScrollSide
            ApplySide(side.Tab)
            side.Tab.Wrapper.Visible = sideTabsVisible and not side.Hidden
            SetAlpha(side.Tab, alpha)

            side.TopTarget = math.clamp(side.TopTarget or 0, 0, TopMax(side))
            side.TopScroll = side.TopScroll or 0

            for index, topId in ipairs(side.TopOrder) do
                local top = side.Tops[topId]
                local selected = active and topId == side.SelectedTop

                top.Tab.X = TAB_MARGIN + (index - 1) * (TAB_WIDTH + TAB_GAP) - side.TopScroll
                top.Tab.Selected = selected
                top.Tab.OnScroll = ScrollTop
                ApplyTop(top.Tab)
                top.Tab.Wrapper.Visible = active
                SetAlpha(top.Tab, EdgeAlpha(top.Tab.X, TAB_WIDTH, tFirst, tLast))

                top.Page.Root.Visible = selected
            end
        end
    end

    -- Glide the strips toward where they were scrolled to.
    local RunService = game:GetService("RunService")
    local Env = (type(getgenv) == "function" and getgenv()) or shared
    local watchdog = Env.DawnsWatchdog
    local guard = watchdog and watchdog.Guard or function(_, fn) return fn end
    local glide = RunService.RenderStepped:Connect(guard("Tab scrolling (layout.lua)", function(dt)
        local moved = false
        local k = 1 - math.exp(-SMOOTH * dt)

        if math.abs(sideTarget - sideScroll) > 0.3 then
            sideScroll = sideScroll + (sideTarget - sideScroll) * k
            moved = true
        elseif sideScroll ~= sideTarget then
            sideScroll = sideTarget
            moved = true
        end

        local side = sides[currentSide]
        if side and side.TopTarget then
            local cur = side.TopScroll or 0
            if math.abs(side.TopTarget - cur) > 0.3 then
                side.TopScroll = cur + (side.TopTarget - cur) * k
                moved = true
            elseif cur ~= side.TopTarget then
                side.TopScroll = side.TopTarget
                moved = true
            end
        end

        if moved then Refresh() end
    end))
    panel.Destroying:Connect(function() glide:Disconnect() end)

    panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() Refresh() end)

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

        tab.X = 0 -- set by Refresh (scrolling)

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
        if watchdog and watchdog.Note then pcall(watchdog.Note, "TAB", "Side tab: " .. tostring(id)) end

        if not sides[id].Hidden then
            local slot = 0
            for _, sid in ipairs(sideOrder) do
                if sid == id then break end
                if not sides[sid].Hidden then slot = slot + 1 end
            end
            local first, last = SideRegion()
            local pos = slot * (SIDE_HEIGHT + SIDE_GAP)
            if pos < sideTarget then sideTarget = pos
            elseif pos + SIDE_HEIGHT > sideTarget + (last - first) then sideTarget = pos + SIDE_HEIGHT - (last - first) end
            sideTarget = math.clamp(sideTarget, 0, SideMax())
        end

        Refresh()
    end

    function layout:SelectTop(sideId, id)
        local side = sides[sideId]

        assert(side and side.Tops[id], "Unknown top tab")

        side.SelectedTop = id
        if watchdog and watchdog.Note then pcall(watchdog.Note, "TAB", "Top tab: " .. tostring(sideId) .. " > " .. tostring(id)) end

        local index = table.find(side.TopOrder, id)
        if index then
            local first, last = TopRegion()
            local pos = (index - 1) * (TAB_WIDTH + TAB_GAP)
            local target = side.TopTarget or 0
            if pos < target then target = pos
            elseif pos + TAB_WIDTH > target + (last - first) then target = pos + TAB_WIDTH - (last - first) end
            side.TopTarget = math.clamp(target, 0, TopMax(side))
        end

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

        Refresh() -- re-apply the edge fades
    end

    -- Side tab ids from top to bottom.
    function layout:GetSideIds()
        return table.clone(sideOrder)
    end

    return layout
end
