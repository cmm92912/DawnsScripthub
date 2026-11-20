
local Renderer = {}

local function applyProperties(instance, properties)
    for property, value in pairs(properties or {}) do
        instance[property] = value
    end
    return instance
end

function Renderer.Create(className, properties, parent)
    local instance = Instance.new(className)
    applyProperties(instance, properties)

    if parent then
        instance.Parent = parent
    end

    return instance
end

function Renderer.Screen(properties)
    local defaults = {
        Name = "DawnGUI",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }

    for property, value in pairs(properties or {}) do
        defaults[property] = value
    end

    return Renderer.Create("ScreenGui", defaults)
end

function Renderer.Box(parent, properties)
    return Renderer.Create("Frame", properties, parent)
end

function Renderer.RoundedBox(parent, properties, radius)
    local frame = Renderer.Box(parent, properties)

    Renderer.Create("UICorner", {
        CornerRadius = radius or UDim.new(0, 8),
    }, frame)

    return frame
end

function Renderer.Text(parent, properties)
    return Renderer.Create("TextLabel", properties, parent)
end

function Renderer.Stroke(parent, properties)
    return Renderer.Create("UIStroke", properties, parent)
end

function Renderer.Padding(parent, properties)
    return Renderer.Create("UIPadding", properties, parent)
end

function Renderer.ListLayout(parent, properties)
    return Renderer.Create("UIListLayout", properties, parent)
end

function Renderer.Scroll(parent, properties)
    return Renderer.Create("ScrollingFrame", properties, parent)
end

function Renderer.Destroy(instance)
    if instance then
        instance:Destroy()
    end
end

return Renderer

