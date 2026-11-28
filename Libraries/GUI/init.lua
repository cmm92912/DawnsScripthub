local function Initialize(Dependencies)
    assert(type(Dependencies) == "table", "Expected dependency table")

    local GUI = {}

    local function GetDependency(name)
        local dependency = Dependencies[name]

        assert(
            type(dependency) == "table",
            "Missing or invalid GUI dependency: " .. name
        )

        return dependency
    end

    -- Infrastructure systems

    local Systems = {
        Component = GetDependency("Component"),
        Event = GetDependency("Event"),
        Cleanup = GetDependency("Cleanup"),
        Theme = GetDependency("Theme"),
        Animation = GetDependency("Animation"),
        Bounds = GetDependency("Bounds"),
        Scale = GetDependency("Scale"),
        Layout = GetDependency("Layout"),
        Container = GetDependency("Container"),
        Input = GetDependency("Input"),
        Clipping = GetDependency("Clipping"),
        State = GetDependency("State"),
        Focus = GetDependency("Focus"),
        Screen = GetDependency("Screen"),
        Manager = GetDependency("Manager")
    }

    -- Renderer initialization

    local Renderer = GetDependency("Renderer")

    Renderer.Initialize(Systems)

    Systems.Renderer = Renderer

    for name, system in pairs(Systems) do
        GUI[name] = system
    end

    GUI.Systems = table.freeze(Systems)

    -- Widget registration

    local Widgets = {
        Button = GetDependency("Button"),
        Checkbox = GetDependency("Checkbox"),
        Switch = GetDependency("Switch"),
        Label = GetDependency("Label"),
        TextField = GetDependency("TextField"),
        Slider = GetDependency("Slider"),
        Dropdown = GetDependency("Dropdown"),
        ColorPicker = GetDependency("ColorPicker"),
        ScrollPanel = GetDependency("ScrollPanel"),
        TabPanel = GetDependency("TabPanel"),
        ProgressBar = GetDependency("ProgressBar"),
        Tooltip = GetDependency("Tooltip"),
        NumberField = GetDependency("NumberField"),
        KeybindSelector = GetDependency("KeybindSelector"),
        Window = GetDependency("Window"),
        Collapsible = GetDependency("Collapsible"),
        Notification = GetDependency("Notification"),
        Dialog = GetDependency("Dialog"),
        ContextMenu = GetDependency("ContextMenu")
    }

    GUI.Widgets = table.freeze(Widgets)

-- Screen creation

function GUI.CreateScreen(properties, parent)
    local screen = Renderer.Screen(properties)

    screen.Parent = parent
        or game:GetService("Players")
            .LocalPlayer:WaitForChild("PlayerGui")

    return screen
end

function GUI.CreateManagedScreen(options)
    return Renderer.CreateManagedScreen(options)
end

-- Infrastructure constructors

function GUI.CreateComponent(className, properties, parent)
    return Renderer.CreateComponent(
        className,
        properties,
        parent
    )
end

function GUI.CreateContainer(parent, properties)
    return Renderer.CreateContainer(
        parent,
        properties
    )
end

function GUI.CreateState(defaultValue, validator)
    return Renderer.CreateState(
        defaultValue,
        validator
    )
end

function GUI.CreateEvent()
    return Renderer.CreateEvent()
end

function GUI.CreateCleanup()
    return Renderer.CreateCleanup()
end

-- Primitive constructors

function GUI.CreateBox(parent, properties)
    return Renderer.Box(parent, properties)
end

function GUI.CreateRoundedBox(parent, properties, radius)
    return Renderer.RoundedBox(
        parent,
        properties,
        radius
    )
end

function GUI.CreateText(parent, properties)
    return Renderer.Text(parent, properties)
end

function GUI.CreateTextBox(parent, properties)
    return Renderer.TextBox(parent, properties)
end

function GUI.CreateTextButton(parent, properties)
    return Renderer.TextButton(parent, properties)
end

function GUI.CreateImage(parent, properties)
    return Renderer.Image(parent, properties)
end

function GUI.CreateImageButton(parent, properties)
    return Renderer.ImageButton(parent, properties)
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

function GUI.CreateAspectRatio(parent, properties)
    return Renderer.AspectRatio(parent, properties)
end

function GUI.CreateSizeConstraint(parent, properties)
    return Renderer.SizeConstraint(parent, properties)
end

-- Generic widget constructor

function GUI.CreateWidget(widgetType, parent, options)
    local widget = Widgets[widgetType]

    assert(
        widget,
        "Unknown GUI widget: " .. tostring(widgetType)
    )

    return widget.Create(
        Renderer,
        parent,
        options
    )
end

function GUI.HasWidget(widgetType)
    return Widgets[widgetType] ~= nil
end

function GUI.GetWidget(widgetType)
    return Widgets[widgetType]
end

function GUI.GetWidgetNames()
    local names = {}

    for name in pairs(Widgets) do
        table.insert(names, name)
    end

    table.sort(names)

    return names
end

-- Widget constructors

function GUI.CreateButton(parent, options)
    return Widgets.Button.Create(Renderer, parent, options)
end

function GUI.CreateCheckbox(parent, options)
    return Widgets.Checkbox.Create(Renderer, parent, options)
end

function GUI.CreateSwitch(parent, options)
    return Widgets.Switch.Create(Renderer, parent, options)
end

function GUI.CreateLabel(parent, options)
    return Widgets.Label.Create(Renderer, parent, options)
end

function GUI.CreateTextField(parent, options)
    return Widgets.TextField.Create(Renderer, parent, options)
end

function GUI.CreateSlider(parent, options)
    return Widgets.Slider.Create(Renderer, parent, options)
end

function GUI.CreateDropdown(parent, options)
    return Widgets.Dropdown.Create(Renderer, parent, options)
end

function GUI.CreateColorPicker(parent, options)
    return Widgets.ColorPicker.Create(Renderer, parent, options)
end

function GUI.CreateScrollPanel(parent, options)
    return Widgets.ScrollPanel.Create(Renderer, parent, options)
end

function GUI.CreateTabPanel(parent, options)
    return Widgets.TabPanel.Create(Renderer, parent, options)
end

function GUI.CreateProgressBar(parent, options)
    return Widgets.ProgressBar.Create(Renderer, parent, options)
end

function GUI.CreateTooltip(parent, options)
    return Widgets.Tooltip.Create(Renderer, parent, options)
end

function GUI.CreateNumberField(parent, options)
    return Widgets.NumberField.Create(Renderer, parent, options)
end

function GUI.CreateKeybindSelector(parent, options)
    return Widgets.KeybindSelector.Create(Renderer, parent, options)
end

function GUI.CreateWindow(parent, options)
    return Widgets.Window.Create(Renderer, parent, options)
end

function GUI.CreateCollapsible(parent, options)
    return Widgets.Collapsible.Create(Renderer, parent, options)
end

function GUI.CreateNotification(parent, options)
    return Widgets.Notification.Create(Renderer, parent, options)
end

function GUI.CreateDialog(parent, options)
    return Widgets.Dialog.Create(Renderer, parent, options)
end

function GUI.CreateContextMenu(parent, options)
    return Widgets.ContextMenu.Create(Renderer, parent, options)
end

-- Constructor aliases

GUI.CreateToggle = GUI.CreateSwitch
GUI.CreateCollapsibleSection = GUI.CreateCollapsible
GUI.Notify = GUI.CreateNotification

-- Specialized dialog constructors

function GUI.Alert(parent, options)
    return Widgets.Dialog.Alert(
        Renderer,
        parent,
        options
    )
end

function GUI.Confirm(parent, options)
    return Widgets.Dialog.Confirm(
        Renderer,
        parent,
        options
    )
end

-- Notification utilities

function GUI.GetNotifications(screen, placement)
    return Widgets.Notification.GetAll(
        screen,
        placement
    )
end

function GUI.CountNotifications(screen, placement)
    return Widgets.Notification.Count(
        screen,
        placement
    )
end

function GUI.DismissNotifications(screen, placement, instant)
    return Widgets.Notification.DismissAll(
        screen,
        placement,
        instant
    )
end

function GUI.PauseNotifications(screen, placement)
    return Widgets.Notification.PauseAll(
        screen,
        placement
    )
end

function GUI.ResumeNotifications(screen, placement)
    return Widgets.Notification.ResumeAll(
        screen,
        placement
    )
end

-- Dialog utilities

function GUI.GetActiveDialogs(screen)
    return Widgets.Dialog.GetActive(screen)
end

function GUI.GetTopDialog(screen)
    return Widgets.Dialog.GetTop(screen)
end

function GUI.CountDialogs(screen)
    return Widgets.Dialog.Count(screen)
end

function GUI.CloseDialogs(screen, instant)
    return Widgets.Dialog.CloseAll(
        screen,
        instant
    )
end

-- Context menu utilities

function GUI.GetActiveContextMenu(screen)
    return Widgets.ContextMenu.GetActive(screen)
end

function GUI.CloseContextMenu(screen)
    return Widgets.ContextMenu.CloseActive(screen)
end

function GUI.CloseContextMenus()
    return Widgets.ContextMenu.CloseAll()
end

-- Theme utilities

function GUI.RegisterTheme(name, properties, baseName)
    return Systems.Theme.Register(
        name,
        properties,
        baseName
    )
end

function GUI.GetTheme(name)
    return Systems.Theme.Get(name)
end

function GUI.SetTheme(name)
    return Systems.Theme.SetActive(name)
end

function GUI.GetActiveTheme()
    return Systems.Theme.GetActive()
end

function GUI.GetThemeNames()
    return Systems.Theme.GetNames()
end

function GUI.RemoveTheme(name)
    return Systems.Theme.Remove(name)
end

-- Animation utilities

function GUI.Animate(component, properties, options)
    return Renderer.Animate(
        component,
        properties,
        options
    )
end

function GUI.SetAnimationsEnabled(enabled)
    return Systems.Animation.SetEnabled(enabled)
end

function GUI.AreAnimationsEnabled()
    return Systems.Animation.IsEnabled()
end

function GUI.SetAnimationSpeed(speed)
    return Systems.Animation.SetSpeed(speed)
end

function GUI.GetAnimationSpeed()
    return Systems.Animation.GetSpeed()
end

-- Geometry utilities

function GUI.GetBounds(component)
    return Renderer.GetBounds(component)
end

function GUI.GetVisibleBounds(component)
    return Renderer.GetVisibleBounds(component)
end

function GUI.SetClipping(component, enabled)
    return Renderer.SetClipping(
        component,
        enabled
    )
end

-- Component management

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

function GUI.Exists(name)
    return Systems.Manager.Exists(name)
end

function GUI.Remove(name, shouldDestroy)
    return Systems.Manager.Remove(
        name,
        shouldDestroy
    )
end

function GUI.GetRegisteredNames()
    return Systems.Manager.GetNames()
end

function GUI.GetRegistered()
    return Systems.Manager.GetAll()
end

function GUI.CountRegistered()
    return Systems.Manager.Count()
end

function GUI.Show(name)
    return Systems.Manager.Show(name)
end

function GUI.Hide(name)
    return Systems.Manager.Hide(name)
end

function GUI.Toggle(name)
    return Systems.Manager.Toggle(name)
end

function GUI.ShowAll()
    return Systems.Manager.ShowAll()
end

function GUI.HideAll()
    return Systems.Manager.HideAll()
end

function GUI.BringToFront(name)
    return Systems.Manager.BringToFront(name)
end

function GUI.Prune()
    return Systems.Manager.Prune()
end

-- Destruction

function GUI.Destroy(component)
    if type(component) == "string" then
        return Systems.Manager.Destroy(component)
    end

    return Renderer.Destroy(component)
end

function GUI.DestroyAll()
    Widgets.ContextMenu.CloseAll()

    local dialogs = Widgets.Dialog.GetActive()

    for index = #dialogs, 1, -1 do
        dialogs[index]:Destroy()
    end

    local notifications = Widgets.Notification.GetAll()

    for _, notification in ipairs(notifications) do
        notification:Destroy()
    end

    Systems.Focus.Reset()
    Systems.Manager.DestroyAll()
end

    return GUI
end

return Initialize
