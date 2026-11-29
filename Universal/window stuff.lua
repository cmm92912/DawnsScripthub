-- Dawn's Scriptbase
-- Universal/window stuff.lua

local UserInputService = game:GetService("UserInputService")

local EDGE_SIZE = 6
local CORNER_SIZE = 12

local MIN_WIDTH = 360
local MIN_HEIGHT = 240
local VISIBLE_MARGIN = 40

return function(GUI, GuiData)
    local panel = GuiData.Panel
    local parent = panel.Parent

    local connections = {}
    local operation = nil

    local function Connect(signal, callback)
        local connection = signal:Connect(callback)
        table.insert(connections, connection)
        return connection
    end

    local function GetMousePosition(input)
        return Vector2.new(input.Position.X, input.Position.Y)
    end

    local function GetResizeDirection(position)
        local relative = position - panel.AbsolutePosition
        local size = panel.AbsoluteSize

        local left = relative.X <= EDGE_SIZE
        local right = relative.X >= size.X - EDGE_SIZE
        local top = relative.Y <= EDGE_SIZE
        local bottom = relative.Y >= size.Y - EDGE_SIZE

        local nearLeft = relative.X <= CORNER_SIZE
        local nearRight = relative.X >= size.X - CORNER_SIZE
        local nearTop = relative.Y <= CORNER_SIZE
        local nearBottom = relative.Y >= size.Y - CORNER_SIZE

        if nearLeft and nearTop then
            return -1, -1
        elseif nearRight and nearTop then
            return 1, -1
        elseif nearLeft and nearBottom then
            return -1, 1
        elseif nearRight and nearBottom then
            return 1, 1
        end

        local x = left and -1 or right and 1 or 0
        local y = top and -1 or bottom and 1 or 0

        return x, y
    end

    local function IsOverControl(position)
        for _, object in ipairs(panel:GetDescendants()) do
            if object:IsA("GuiObject") then
                local interactive =
                    object:IsA("GuiButton")
                    or object:IsA("TextBox")
                    or object:IsA("ScrollingFrame")
                    or object.Active

                if interactive then
                    local visible = object.Visible
                    local ancestor = object.Parent

                    while visible and ancestor and ancestor ~= panel do
                        if ancestor:IsA("GuiObject") then
                            visible = ancestor.Visible
                        end

                        ancestor = ancestor.Parent
                    end

                    if visible then
                        local pos = object.AbsolutePosition
                        local size = object.AbsoluteSize

                        if position.X >= pos.X
                            and position.X <= pos.X + size.X
                            and position.Y >= pos.Y
                            and position.Y <= pos.Y + size.Y then

                            return true
                        end
                    end
                end
            end
        end

        return false
    end

    local function SetBounds(x, y, width, height)
        local parentPosition = parent.AbsolutePosition
        local anchor = panel.AnchorPoint

        panel.Size = UDim2.fromOffset(width, height)

        panel.Position = UDim2.fromOffset(
            x - parentPosition.X + width * anchor.X,
            y - parentPosition.Y + height * anchor.Y
        )
    end

    panel.Active = true

    -- Begin dragging or resizing.

    Connect(panel.InputBegan, function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
            return
        end

        if operation then
            return
        end

        local mouse = GetMousePosition(input)

        if IsOverControl(mouse) then
            return
        end

        local resizeX, resizeY = GetResizeDirection(mouse)

        operation = {
            Mode = (resizeX ~= 0 or resizeY ~= 0)
                and "Resize" or "Drag",

            Mouse = mouse,
            Position = panel.AbsolutePosition,
            Size = panel.AbsoluteSize,

            ResizeX = resizeX,
            ResizeY = resizeY
        }
    end)

    -- Update the active operation.

    Connect(UserInputService.InputChanged, function(input)
        if not operation then
            return
        end

        if input.UserInputType ~= Enum.UserInputType.MouseMovement then
            return
        end

        local delta = GetMousePosition(input) - operation.Mouse

        local x = operation.Position.X
        local y = operation.Position.Y

        local width = operation.Size.X
        local height = operation.Size.Y

        if operation.Mode == "Drag" then
            x += delta.X
            y += delta.Y

            local parentPosition = parent.AbsolutePosition
            local parentSize = parent.AbsoluteSize

            local marginX = math.min(VISIBLE_MARGIN, parentSize.X)
            local marginY = math.min(VISIBLE_MARGIN, parentSize.Y)

            x = math.clamp(
                x,
                parentPosition.X - width + marginX,
                parentPosition.X + parentSize.X - marginX
            )

            y = math.clamp(
                y,
                parentPosition.Y,
                parentPosition.Y + parentSize.Y - marginY
            )

        elseif operation.Mode == "Resize" then
            local resizeX = operation.ResizeX
            local resizeY = operation.ResizeY

            if resizeX == -1 then
                width = math.max(MIN_WIDTH, width - delta.X)
                x = operation.Position.X + operation.Size.X - width

            elseif resizeX == 1 then
                width = math.max(MIN_WIDTH, width + delta.X)
            end

            if resizeY == -1 then
                height = math.max(MIN_HEIGHT, height - delta.Y)
                y = operation.Position.Y + operation.Size.Y - height

            elseif resizeY == 1 then
                height = math.max(MIN_HEIGHT, height + delta.Y)
            end
        end

        SetBounds(x, y, width, height)
    end)

    -- End the active operation.

    Connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            operation = nil
        end
    end)

    Connect(UserInputService.WindowFocusReleased, function()
        operation = nil
    end)

    -- Disconnect everything when the panel is destroyed.

    local function Cleanup()
        operation = nil

        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end

        table.clear(connections)
    end

    Connect(panel.Destroying, Cleanup)

    return {
        Cleanup = Cleanup,

        IsDragging = function()
            return operation ~= nil and operation.Mode == "Drag"
        end,

        IsResizing = function()
            return operation ~= nil and operation.Mode == "Resize"
        end
    }
end
