local UserInputService = game:GetService("UserInputService")

local Input = {}

function Input.IsKeyboard(input)
    return input.UserInputType == Enum.UserInputType.Keyboard
end

function Input.IsMouse(input)
    local inputType = input.UserInputType

    return inputType == Enum.UserInputType.MouseButton1
        or inputType == Enum.UserInputType.MouseButton2
        or inputType == Enum.UserInputType.MouseButton3
        or inputType == Enum.UserInputType.MouseMovement
        or inputType == Enum.UserInputType.MouseWheel
end

function Input.IsTouch(input)
    return input.UserInputType == Enum.UserInputType.Touch
end

function Input.IsGamepad(input)
    return string.match(input.UserInputType.Name, "^Gamepad") ~= nil
end

function Input.IsPrimary(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

function Input.IsSecondary(input)
    return input.UserInputType == Enum.UserInputType.MouseButton2
end

function Input.IsKeyDown(keyCode)
    return UserInputService:IsKeyDown(keyCode)
end

function Input.IsMouseDown(button)
    return UserInputService:IsMouseButtonPressed(
        button or Enum.UserInputType.MouseButton1
    )
end

function Input.GetMousePosition()
    return UserInputService:GetMouseLocation()
end

function Input.GetPosition(input)
    return Vector2.new(
        input.Position.X,
        input.Position.Y
    )
end

function Input.GetFocusedTextBox()
    return UserInputService:GetFocusedTextBox()
end

function Input.IsTyping()
    return Input.GetFocusedTextBox() ~= nil
end

function Input.GetModifiers()
    return {
        Shift = Input.IsKeyDown(Enum.KeyCode.LeftShift)
            or Input.IsKeyDown(Enum.KeyCode.RightShift),

        Control = Input.IsKeyDown(Enum.KeyCode.LeftControl)
            or Input.IsKeyDown(Enum.KeyCode.RightControl),

        Alt = Input.IsKeyDown(Enum.KeyCode.LeftAlt)
            or Input.IsKeyDown(Enum.KeyCode.RightAlt)
    }
end

function Input.GetIdentifier(input)
    if input.KeyCode ~= Enum.KeyCode.Unknown then
        return input.KeyCode
    end

    return input.UserInputType
end

function Input.GetDisplayName(identifier)
    local names = {
        MouseButton1 = "LMB",
        MouseButton2 = "RMB",
        MouseButton3 = "MMB",

        LeftControl = "Left Ctrl",
        RightControl = "Right Ctrl",

        LeftShift = "Left Shift",
        RightShift = "Right Shift",

        LeftAlt = "Left Alt",
        RightAlt = "Right Alt"
    }

    return names[identifier.Name] or identifier.Name
end

function Input.Matches(input, identifier)
    return Input.GetIdentifier(input) == identifier
end

function Input.IsPointerInside(instance, position)
    position = position or Input.GetMousePosition()

    local origin = instance.AbsolutePosition
    local size = instance.AbsoluteSize

    return position.X >= origin.X
        and position.X < origin.X + size.X
        and position.Y >= origin.Y
        and position.Y < origin.Y + size.Y
end

function Input.Bind(guiObject, eventName, callback)
    assert(
        typeof(guiObject) == "Instance"
        and guiObject:IsA("GuiObject"),
        "Expected a GuiObject"
    )

    assert(
        type(callback) == "function",
        "Expected a callback"
    )

    local allowedEvents = {
        InputBegan = true,
        InputChanged = true,
        InputEnded = true,
        MouseEnter = true,
        MouseLeave = true,
        MouseMoved = true,
        Activated = guiObject:IsA("GuiButton")
    }

    assert(
        allowedEvents[eventName],
        "Unsupported GUI input event: " .. tostring(eventName)
    )

    return guiObject[eventName]:Connect(callback)
end

function Input.OnPrimary(guiObject, callback)
    return Input.Bind(guiObject, "InputBegan", function(input)
        if Input.IsPrimary(input) then
            callback(input)
        end
    end)
end

function Input.OnSecondary(guiObject, callback)
    return Input.Bind(guiObject, "InputBegan", function(input)
        if Input.IsSecondary(input) then
            callback(input)
        end
    end)
end

return Input
