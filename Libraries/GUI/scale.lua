local Scale = {}

local referenceSize = Vector2.new(1920, 1080)

local minimumScale = 0.5
local maximumScale = 2

local multiplier = 1
local mode = "Fit"

function Scale.SetReferenceSize(width, height)
    assert(width > 0 and height > 0,
        "Reference dimensions must be positive")

    referenceSize = Vector2.new(width, height)
end

function Scale.GetReferenceSize()
    return referenceSize
end

function Scale.SetLimits(minimum, maximum)
    assert(minimum > 0 and maximum >= minimum,
        "Invalid scale limits")

    minimumScale = minimum
    maximumScale = maximum
end

function Scale.GetLimits()
    return minimumScale, maximumScale
end

function Scale.SetMultiplier(value)
    assert(value > 0, "Multiplier must be positive")

    multiplier = value
end

function Scale.GetMultiplier()
    return multiplier
end

function Scale.SetMode(value)
    assert(
        value == "Fit"
        or value == "Fill"
        or value == "Width"
        or value == "Height"
        or value == "Fixed",
        "Invalid scaling mode"
    )

    mode = value
end

function Scale.GetMode()
    return mode
end

function Scale.GetViewportSize()
    local camera = workspace.CurrentCamera

    if not camera then
        return referenceSize
    end

    return camera.ViewportSize
end

function Scale.Calculate(viewportSize)
    viewportSize = viewportSize or Scale.GetViewportSize()

    local x = viewportSize.X / referenceSize.X
    local y = viewportSize.Y / referenceSize.Y

    local result

    if mode == "Fit" then
        result = math.min(x, y)

    elseif mode == "Fill" then
        result = math.max(x, y)

    elseif mode == "Width" then
        result = x

    elseif mode == "Height" then
        result = y

    else
        result = 1
    end

    return math.clamp(
        result * multiplier,
        minimumScale,
        maximumScale
    )
end

function Scale.Apply(instance, value)
    assert(instance:IsA("GuiObject"),
        "Expected a GuiObject")

    local controller = instance:FindFirstChild("DawnScale")

    if not controller then
        controller = Instance.new("UIScale")
        controller.Name = "DawnScale"
        controller.Parent = instance
    end

    controller.Scale = value or Scale.Calculate()

    return controller
end

function Scale.Remove(instance)
    local controller = instance:FindFirstChild("DawnScale")

    if controller then
        controller:Destroy()
        return true
    end

    return false
end

function Scale.ToPixels(value, factor)
    return value * (factor or Scale.Calculate())
end

function Scale.FromPixels(value, factor)
    return value / (factor or Scale.Calculate())
end

return Scale
