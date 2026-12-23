-- Dawn's Scriptbase
-- Universal/restore.lua

local UserInputService = game:GetService("UserInputService")

local ICON_SIZE = 48
local ICON_RADIUS = 12
local DRAG_THRESHOLD = 5

return function(GUI, GuiData, RestoreFunction)
    local mainScreen = GuiData.Screen
    local mainInstance = mainScreen:GetInstance()

    local restoreScreen = GUI.CreateManagedScreen({
        Name = "DawnsRestore",
        Parent = mainInstance.Parent,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = mainInstance.DisplayOrder + 1,
        Overlay = true
    })

    local root = restoreScreen:GetRoot()
    local connections = {}

    local icon = Instance.new("TextButton")

    icon.Name = "RestoreIcon"
    icon.AnchorPoint = Vector2.new(0, 0.5)
    icon.Position = UDim2.new(0, 20, 0.5, 0)
    icon.Size = UDim2.fromOffset(ICON_SIZE, ICON_SIZE)

    icon.BackgroundColor3 = Color3.fromHex("1E1E4E")
    icon.BackgroundTransparency = 0.35
    icon.BorderSizePixel = 0

    icon.Text = "D"
    icon.TextSize = 24
    icon.Font = Enum.Font.GothamBold
    icon.TextColor3 = Color3.fromHex("DEDAF5")
    icon.TextTransparency = 0.35

    icon.AutoButtonColor = false
    icon.Active = true
    icon.Parent = root

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, ICON_RADIUS)
    corner.Parent = icon

    local outline = GUI.CreateStroke(icon, {
        Color = Color3.fromHex("1971C2"),
        Thickness = 3,
        Transparency = 0.35,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })

    local iconEnabled = true
    local keybindEnabled = true
    local operation = nil

    local function Connect(signal, callback)
        local connection = signal:Connect(callback)
        table.insert(connections, connection)
        return connection
    end

    local function UpdateVisibility()
        if iconEnabled and not mainScreen:IsVisible() then
            restoreScreen:Show()
        else
            operation = nil
            restoreScreen:Hide()
        end
    end

    local function Restore()
        if not mainScreen:IsVisible() then
            RestoreFunction()
        end
    end

    local function OnKeybind()
        if keybindEnabled then
            Restore()
        end
    end

    local function GetPosition(input)
        return Vector2.new(
            input.Position.X,
            input.Position.Y
        )
    end

    local function SetIconPosition(position)
        local rootPosition = root.AbsolutePosition
        local rootSize = root.AbsoluteSize

        local x = math.clamp(
            position.X - rootPosition.X,
            0,
            math.max(0, rootSize.X - ICON_SIZE)
        )

        local y = math.clamp(
            position.Y - rootPosition.Y,
            0,
            math.max(0, rootSize.Y - ICON_SIZE)
        )

        icon.AnchorPoint = Vector2.zero
        icon.Position = UDim2.fromOffset(x, y)
    end

    -- Begin icon interaction.

    Connect(icon.InputBegan, function(input)
        if input.UserInputType
            ~= Enum.UserInputType.MouseButton1 then

            return
        end

        operation = {
            Mouse = GetPosition(input),
            Position = icon.AbsolutePosition,
            Dragged = false
        }
    end)

    -- Drag the icon.

    Connect(UserInputService.InputChanged, function(input)
        if not operation then
            return
        end

        if input.UserInputType
            ~= Enum.UserInputType.MouseMovement then

            return
        end

        local delta = GetPosition(input) - operation.Mouse

        if delta.Magnitude >= DRAG_THRESHOLD then
            operation.Dragged = true
        end

        if operation.Dragged then
            SetIconPosition(operation.Position + delta)
        end
    end)

    -- Distinguish clicking from dragging.

    Connect(UserInputService.InputEnded, function(input)
        if input.UserInputType
            ~= Enum.UserInputType.MouseButton1 then

            return
        end

        if not operation then
            return
        end

        local dragged = operation.Dragged
        operation = nil

        if not dragged then
            local mouse = GetPosition(input)
            local position = icon.AbsolutePosition
            local size = icon.AbsoluteSize

            if mouse.X >= position.X
                and mouse.X <= position.X + size.X
                and mouse.Y >= position.Y
                and mouse.Y <= position.Y + size.Y then

                Restore()
            end
        end
    end)

    Connect(UserInputService.WindowFocusReleased, function()
        operation = nil
    end)

    -- Keep the icon inside the viewport.

    Connect(root:GetPropertyChangedSignal("AbsoluteSize"), function()
        SetIconPosition(icon.AbsolutePosition)
    end)

    -- Synchronize visibility automatically.

    Connect(
        mainInstance:GetPropertyChangedSignal("Enabled"),
        UpdateVisibility
    )

    -- Cleanup.

    local function Cleanup()
        operation = nil

        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end

        table.clear(connections)

        restoreScreen:Destroy()
    end

    Connect(mainInstance.Destroying, Cleanup)

    UpdateVisibility()

    return {
        Screen = restoreScreen,
        Icon = icon,
        Outline = outline,

        Restore = Restore,
        OnKeybind = OnKeybind,
        Cleanup = Cleanup,

        SetIconEnabled = function(enabled)
            iconEnabled = enabled == true
            UpdateVisibility()
        end,

        SetKeybindEnabled = function(enabled)
            keybindEnabled = enabled == true
        end,

        IsIconEnabled = function()
            return iconEnabled
        end,

        IsKeybindEnabled = function()
            return keybindEnabled
        end
    }
end
