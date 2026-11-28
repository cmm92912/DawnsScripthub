local Renderer = {}

local Systems = nil

local function unwrap(component)
    if type(component) == "table" then
        return component:GetInstance()
    end

    return component
end

local function applyProperties(instance, properties)
    for property, value in pairs(properties or {}) do
        instance[property] = value
    end

    return instance
end

local function requireSystems()
    assert(Systems, "Renderer has not been initialized")
    return Systems
end

function Renderer.Initialize(systems)
    assert(type(systems) == "table", "Expected GUI systems")

    Systems = systems

    return Renderer
end

function Renderer.GetSystems()
    return requireSystems()
end

function Renderer.ApplyProperties(instance, properties)
    return applyProperties(unwrap(instance), properties)
end

function Renderer.Create(className, properties, parent)
    local instance = Instance.new(className)

    local success, message = pcall(function()
        applyProperties(instance, properties)

        if parent then
            instance.Parent = unwrap(parent)
        end
    end)

    if not success then
        instance:Destroy()
        error(message, 2)
    end

    return instance
end

function Renderer.Wrap(instance)
    local systems = requireSystems()

    return systems.Component.new(instance)
end

function Renderer.CreateComponent(className, properties, parent)
    local instance = Renderer.Create(
        className,
        properties,
        parent
    )

    return Renderer.Wrap(instance)
end

function Renderer.CreateContainer(parent, properties)
    local systems = requireSystems()

    local instance = Renderer.Box(parent, properties)

    return systems.Container.new(instance)
end

function Renderer.CreateManagedScreen(options)
    local systems = requireSystems()

    return systems.Screen.new(options)
end

function Renderer.CreateState(defaultValue, validator)
    local systems = requireSystems()

    return systems.State.new(defaultValue, validator)
end

function Renderer.CreateEvent()
    return requireSystems().Event.new()
end

function Renderer.CreateCleanup()
    return requireSystems().Cleanup.new()
end

function Renderer.ResolveTheme(widgetType, overrides, themeName)
    return requireSystems().Theme.Resolve(
        widgetType,
        overrides,
        themeName
    )
end

function Renderer.Screen(properties)
    local defaults = {
        Name = "DawnGUI",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling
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

    Renderer.Corner(frame, radius or 8)

    return frame
end

function Renderer.Text(parent, properties)
    return Renderer.Create("TextLabel", properties, parent)
end

function Renderer.TextButton(parent, properties)
    return Renderer.Create("TextButton", properties, parent)
end

function Renderer.TextBox(parent, properties)
    return Renderer.Create("TextBox", properties, parent)
end

function Renderer.Image(parent, properties)
    return Renderer.Create("ImageLabel", properties, parent)
end

function Renderer.ImageButton(parent, properties)
    return Renderer.Create("ImageButton", properties, parent)
end

function Renderer.Scroll(parent, properties)
    return Renderer.Create("ScrollingFrame", properties, parent)
end

function Renderer.Corner(parent, radius)
    if type(radius) == "number" then
        radius = UDim.new(0, radius)
    end

    return Renderer.Create("UICorner", {
        CornerRadius = radius or UDim.new(0, 8)
    }, parent)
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

function Renderer.GridLayout(parent, properties)
    return Renderer.Create("UIGridLayout", properties, parent)
end

function Renderer.Gradient(parent, properties)
    return Renderer.Create("UIGradient", properties, parent)
end

function Renderer.AspectRatio(parent, properties)
    return Renderer.Create(
        "UIAspectRatioConstraint",
        properties,
        parent
    )
end

function Renderer.SizeConstraint(parent, properties)
    return Renderer.Create(
        "UISizeConstraint",
        properties,
        parent
    )
end

function Renderer.GetBounds(component)
    local systems = requireSystems()

    return systems.Bounds.FromInstance(unwrap(component))
end

function Renderer.GetVisibleBounds(component)
    return requireSystems().Clipping.GetVisibleBounds(component)
end

function Renderer.SetClipping(component, enabled)
    return requireSystems().Clipping.Set(component, enabled)
end

function Renderer.Animate(component, properties, options)
    return requireSystems().Animation.Play(
        unwrap(component),
        properties,
        options
    )
end

function Renderer.Destroy(component)
    if not component then
        return
    end

    if Systems then
        local instance = unwrap(component)

        if instance then
            Systems.Animation.CancelAll(instance)
        end
    end

    component:Destroy()
end

return Renderer
