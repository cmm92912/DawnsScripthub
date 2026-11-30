-- Dawn's Scriptbase
-- Universal/notifier.lua
-- Notifications for one game (or feature), with their own position setting:
-- a placement dropdown (corners / centers / Custom) and a "Drag to move"
-- switch that shows a sample you drag anywhere. Saved in the settings table
-- you pass (e.g. a section of the game's config file).
--
-- Usage:
--   local CreateNotifier = Dawn.Fetch("Universal/notifier.lua")
--   local notifier = CreateNotifier(Dawn, {Name = "FTF", Settings = section, Save = fn})
--   notifier.Notify("Title", "Text")
--   notifier.BuildSettings(parentFrame, firstLayoutOrder)
--   tab:Add(notifier.Destroy)

local UserInputService = game:GetService("UserInputService")

local WIDTH = 360
local SAMPLE_HEIGHT = 64

local PLACEMENTS = {
    {Text = "Top right", Value = "TopRight"},
    {Text = "Top left", Value = "TopLeft"},
    {Text = "Top center", Value = "TopCenter"},
    {Text = "Bottom right", Value = "BottomRight"},
    {Text = "Bottom left", Value = "BottomLeft"},
    {Text = "Bottom center", Value = "BottomCenter"},
    {Text = "Custom (dragged)", Value = "Custom"}
}

return function(Dawn, options)
    local GUI = Dawn.GUI
    local style = Dawn.Style
    local settings = options.Settings
    local save = options.Save or function() end
    local name = tostring(options.Name or "Game")

    if type(settings.Placement) ~= "string" then settings.Placement = "TopRight" end
    if type(settings.X) ~= "number" then settings.X = 0.5 end
    if type(settings.Y) ~= "number" then settings.Y = 0.1 end

    local screen = nil
    local sample = nil
    local dragConnections = {}

    local function Screen()
        if not screen or not screen.Parent then
            screen = Instance.new("ScreenGui")
            screen.Name = "DawnsNotify_" .. name
            screen.ResetOnSpawn = false
            screen.IgnoreGuiInset = true
            screen.DisplayOrder = 50
            screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end

        return screen
    end

    -- A custom spot uses the top or bottom "center" stack (depending on which
    -- half of the screen it's in) and moves that stack to the spot.
    local function Resolve()
        if settings.Placement ~= "Custom" then
            return settings.Placement, nil
        end

        local top = settings.Y < 0.5

        return top and "TopCenter" or "BottomCenter", top
    end

    local function MoveHost(placement, top)
        local host = screen and screen:FindFirstChild("DawnNotifications_" .. placement)

        if host then
            host.AnchorPoint = Vector2.new(0.5, top and 0 or 1)
            host.Position = UDim2.fromScale(settings.X, settings.Y)
        end
    end

    local api = {}

    function api.Notify(title, text, kind)
        local placement, top = Resolve()

        pcall(function()
            GUI.Notify(Screen(), {
                Title = title,
                Text = text or "",
                Type = kind or "Info",
                Duration = 4,
                Placement = placement
            })
        end)

        if top ~= nil then
            MoveHost(placement, top)
        end
    end

    -- Drag sample ------------------------------------------------------------

    local function StopDragging()
        for _, connection in ipairs(dragConnections) do
            connection:Disconnect()
        end

        table.clear(dragConnections)

        if sample then
            sample:Destroy()
            sample = nil
        end
    end

    local function ShowSample()
        StopDragging()

        local parent = Screen()

        sample = Instance.new("TextButton")
        sample.Name = "NotificationPositionSample"
        sample.AutoButtonColor = false
        sample.Text = name .. " notifications\nDrag me, then turn \"Drag to move\" off"
        sample.TextSize = 14
        sample.Font = Enum.Font.GothamMedium
        sample.TextColor3 = style.Text
        sample.BackgroundColor3 = style.Fill
        sample.BackgroundTransparency = 0.15
        sample.Size = UDim2.fromOffset(WIDTH, SAMPLE_HEIGHT)
        sample.ZIndex = 600
        sample.Parent = parent

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 10)
        corner.Parent = sample

        local stroke = Instance.new("UIStroke")
        stroke.Color = style.Selected
        stroke.Thickness = 2
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = sample

        local function Place()
            local top = settings.Y < 0.5

            sample.AnchorPoint = Vector2.new(0.5, top and 0 or 1)
            sample.Position = UDim2.fromScale(settings.X, settings.Y)
        end

        -- Start from wherever notifications show now.
        if settings.Placement ~= "Custom" then
            local placement = settings.Placement
            local top = placement:find("Top") ~= nil

            settings.X = placement:find("Left") and 0.15 or placement:find("Right") and 0.85 or 0.5
            settings.Y = top and 0.02 or 0.98
        end

        Place()

        local dragging = nil

        table.insert(dragConnections, sample.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then

                dragging = {
                    Start = Vector2.new(input.Position.X, input.Position.Y),
                    X = settings.X,
                    Y = settings.Y
                }
            end
        end))

        table.insert(dragConnections, UserInputService.InputChanged:Connect(function(input)
            if not dragging then
                return
            end

            if input.UserInputType ~= Enum.UserInputType.MouseMovement
                and input.UserInputType ~= Enum.UserInputType.Touch then
                return
            end

            local size = parent.AbsoluteSize
            local delta = Vector2.new(input.Position.X, input.Position.Y) - dragging.Start

            settings.X = math.clamp(dragging.X + delta.X / math.max(size.X, 1), 0, 1)
            settings.Y = math.clamp(dragging.Y + delta.Y / math.max(size.Y, 1), 0, 1)
            settings.Placement = "Custom"

            Place()
        end))

        table.insert(dragConnections, UserInputService.InputEnded:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch) then

                dragging = nil
                save()
            end
        end))
    end

    -- Settings UI --------------------------------------------------------------

    function api.BuildSettings(parent, order)
        local ui = Dawn.UI

        local dropdown = ui.Choice(parent, "Notification position", settings, "Placement", order, PLACEMENTS, function()
            save()

            if sample then
                ShowSample()
            end
        end)

        local dragSwitch = GUI.CreateWidget("Switch", parent, {
            Name = "DragNotifications",
            Text = "Drag to move",
            Value = false,
            Size = UDim2.new(1, 0, 0, 32),
            LayoutOrder = order + 1
        })

        dragSwitch.OnChanged:Connect(function(on)
            if on then
                ShowSample()
            else
                StopDragging()

                if settings.Placement == "Custom" then
                    dropdown:SetValue("Custom", true)
                end

                save()
                api.Notify("Notifications", "They'll show up here now.")
            end
        end)

        return dropdown, dragSwitch
    end

    function api.Destroy()
        StopDragging()

        if screen then
            screen:Destroy()
            screen = nil
        end
    end

    api.IsDragging = function()
        return sample ~= nil
    end

    return api
end
