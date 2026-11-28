local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Focus = {}

local focused = nil
local activeWindow = nil
local registered = {}

local changed = Instance.new("BindableEvent")

Focus.OnChanged = changed.Event

local function unwrap(component)
    if type(component) == "table" then
        return component:GetInstance()
    end

    return component
end

local function isAvailable(instance)
    if not instance or not instance.Parent then
        return false
    end

    local current = instance

    while current do
        if current:IsA("GuiObject") then
            if not current.Visible
                or not current.Interactable then

                return false
            end
        elseif current:IsA("LayerCollector") then
            if not current.Enabled then
                return false
            end
        end

        current = current.Parent
    end

    return true
end

function Focus.Register(component)
    local instance = unwrap(component)

    assert(
        typeof(instance) == "Instance"
        and instance:IsA("GuiObject"),
        "Expected a GuiObject"
    )

    if registered[instance] then
        return component
    end

    local entry = {
        Component = component,
        OriginalSelectable = instance.Selectable
    }

    registered[instance] = entry

    instance.Selectable = true

    entry.Connection = instance.Destroying:Connect(function()
        Focus.Unregister(instance)
    end)

    return component
end

function Focus.Unregister(component)
    local instance = unwrap(component)
    local entry = registered[instance]

    if not entry then
        return false
    end

    registered[instance] = nil

    entry.Connection:Disconnect()

    if focused == instance then
        Focus.Clear()
    end

    instance.Selectable = entry.OriginalSelectable

    return true
end

function Focus.Set(component)
    local instance = unwrap(component)

    if not registered[instance]
        or not isAvailable(instance) then

        return false
    end

    if focused == instance then
        return true
    end

    local previous = focused

    focused = instance

    GuiService.SelectedObject = instance

    changed:Fire(instance, previous)

    return true
end

function Focus.Get()
    if focused and not isAvailable(focused) then
        Focus.Clear()
    end

    return focused
end

function Focus.GetComponent()
    local instance = Focus.Get()
    local entry = registered[instance]

    return entry and entry.Component or nil
end

function Focus.Has(component)
    return Focus.Get() == unwrap(component)
end

function Focus.Clear()
    local previous = focused

    if not previous then
        return
    end

    focused = nil

    if GuiService.SelectedObject == previous then
        GuiService.SelectedObject = nil
    end

    changed:Fire(nil, previous)
end

function Focus.CaptureText(component)
    local instance = unwrap(component)

    if not instance
        or not instance:IsA("TextBox")
        or not isAvailable(instance) then

        return false
    end

    instance:CaptureFocus()

    return true
end

function Focus.ReleaseText()
    local textBox = UserInputService:GetFocusedTextBox()

    if textBox then
        textBox:ReleaseFocus()
    end
end

function Focus.IsTyping()
    return UserInputService:GetFocusedTextBox() ~= nil
end

function Focus.SetActiveWindow(window)
    activeWindow = window
end

function Focus.GetActiveWindow()
    return activeWindow
end

function Focus.IsActiveWindow(window)
    return activeWindow == window
end

function Focus.ClearActiveWindow(window)
    if window == nil or activeWindow == window then
        activeWindow = nil
    end
end

function Focus.GetRegistered()
    local components = {}

    for _, entry in pairs(registered) do
        table.insert(components, entry.Component)
    end

    return components
end

function Focus.Reset()
    Focus.Clear()
    Focus.ClearActiveWindow()

    local instances = {}

    for instance in pairs(registered) do
        table.insert(instances, instance)
    end

    for _, instance in ipairs(instances) do
        Focus.Unregister(instance)
    end
end

return Focus
