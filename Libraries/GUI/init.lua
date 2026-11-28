local GUI = {}

local Root = script

local Systems = {
    Component = require(Root.component),
    Event = require(Root.event),
    Cleanup = require(Root.cleanup),
    Theme = require(Root.theme),
    Animation = require(Root.animation),
    Bounds = require(Root.bounds),
    Scale = require(Root.scale),
    Layout = require(Root.layout),
    Container = require(Root.container),
    Input = require(Root.input),
    Clipping = require(Root.clipping),
    State = require(Root.state),
    Focus = require(Root.focus),
    Screen = require(Root.screen),
    Manager = require(Root.manager)
}

local Renderer = require(Root.renderer)

Renderer.Initialize(Systems)

Systems.Renderer = Renderer

for name, system in pairs(Systems) do
    GUI[name] = system
end

GUI.Systems = table.freeze(Systems)

local Widgets = {
    Button = require(Root.widgets.button)
}

GUI.Widgets = Widgets

function GUI.CreateScreen(properties, parent)
    local screen = Renderer.Screen(properties)

    screen.Parent = parent
        or game:GetService("Players").LocalPlayer
            :WaitForChild("PlayerGui")

    return screen
end

function GUI.CreateManagedScreen(options)
    return Renderer.CreateManagedScreen(options)
end

function GUI.CreateComponent(className, properties, parent)
    return Renderer.CreateComponent(
        className,
        properties,
        parent
    )
end

function GUI.CreateContainer(parent, properties)
    return Renderer.CreateContainer(parent, properties)
end

function GUI.CreateState(defaultValue, validator)
    return Renderer.CreateState(defaultValue, validator)
end

function GUI.CreateEvent()
    return Renderer.CreateEvent()
end

function GUI.CreateCleanup()
    return Renderer.CreateCleanup()
end

function GUI.CreateButton(parent, options)
    return Widgets.Button.Create(Renderer, parent, options)
end

function GUI.CreateBox(parent, properties)
    return Renderer.Box(parent, properties)
end

function GUI.CreateRoundedBox(parent, properties, radius)
    return Renderer.RoundedBox(parent, properties, radius)
end

function GUI.CreateText(parent, properties)
    return Renderer.Text(parent, properties)
end

function GUI.CreateTextBox(parent, properties)
    return Renderer.TextBox(parent, properties)
end

function GUI.CreateScroll(parent, properties)
    return Renderer.Scroll(parent, properties)
end

function GUI.CreateCorner(parent, radius)
    return Renderer.Corner(parent, radius)
end

function GUI.CreateStroke(parent, properties)
    return Renderer.Stroke(parent, properties)
end

function GUI.CreatePadding(parent, properties)
    return Renderer.Padding(parent, properties)
end

function GUI.CreateListLayout(parent, properties)
    return Renderer.ListLayout(parent, properties)
end

function GUI.CreateGridLayout(parent, properties)
    return Renderer.GridLayout(parent, properties)
end

function GUI.CreateGradient(parent, properties)
    return Renderer.Gradient(parent, properties)
end

function GUI.Register(name, component, replace)
    return Systems.Manager.Register(
        name,
        component,
        replace
    )
end

function GUI.Get(name)
    return Systems.Manager.Get(name)
end

function GUI.Destroy(component)
    if type(component) == "string" then
        return Systems.Manager.Destroy(component)
    end

    Renderer.Destroy(component)
end

function GUI.DestroyAll()
    Systems.Focus.Reset()
    Systems.Manager.DestroyAll()
end

return GUI
