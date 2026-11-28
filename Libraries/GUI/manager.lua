local Manager = {}

local registered = {}
local registrationOrder = {}

local function isDestroyed(component)
    return type(component.IsDestroyed) == "function"
        and component:IsDestroyed()
end

function Manager.Register(name, component, replace)
    assert(type(name) == "string", "Expected a name")
    assert(name ~= "", "Name cannot be empty")
    assert(type(component) == "table", "Expected a component")
    assert(type(component.Destroy) == "function",
        "Component must support destruction")

    assert(not isDestroyed(component),
        "Cannot register a destroyed component")

    local existing = registered[name]

    if existing == component then
        return component
    end

    if existing then
        if not replace and not isDestroyed(existing) then
            return nil, "Component already registered: " .. name
        end

        Manager.Remove(name, true)
    end

    for existingName, entry in pairs(registered) do
        if entry == component then
            return nil, "Component already registered as "
                .. existingName
        end
    end

    registered[name] = component
    table.insert(registrationOrder, name)

    return component
end

function Manager.Get(name)
    local component = registered[name]

    if component and isDestroyed(component) then
        Manager.Remove(name, false)
        return nil
    end

    return component
end

function Manager.Exists(name)
    return Manager.Get(name) ~= nil
end

function Manager.Remove(name, shouldDestroy)
    local component = registered[name]

    if not component then
        return false
    end

    registered[name] = nil

    local index = table.find(registrationOrder, name)

    if index then
        table.remove(registrationOrder, index)
    end

    if shouldDestroy ~= false
        and not isDestroyed(component) then

        local success, message = pcall(function()
            component:Destroy()
        end)

        if not success then
            warn("[Dawn GUI] Destruction failed: "
                .. tostring(message))
        end
    end

    return true
end

function Manager.Show(name)
    local component = Manager.Get(name)

    if not component or not component.Show then
        return false
    end

    component:Show()

    return true
end

function Manager.Hide(name)
    local component = Manager.Get(name)

    if not component or not component.Hide then
        return false
    end

    component:Hide()

    return true
end

function Manager.Toggle(name)
    local component = Manager.Get(name)

    if not component then
        return false
    end

    if component.Toggle then
        component:Toggle()
        return true
    end

    if component.IsVisible then
        if component:IsVisible() then
            return Manager.Hide(name)
        end

        return Manager.Show(name)
    end

    return false
end

function Manager.Prune()
    local names = table.clone(registrationOrder)

    for _, name in ipairs(names) do
        local component = registered[name]

        if component and isDestroyed(component) then
            Manager.Remove(name, false)
        end
    end
end

function Manager.GetNames()
    Manager.Prune()

    return table.clone(registrationOrder)
end

function Manager.GetAll()
    Manager.Prune()

    return table.clone(registered)
end

function Manager.Count()
    Manager.Prune()

    return #registrationOrder
end

function Manager.ShowAll()
    for _, name in ipairs(Manager.GetNames()) do
        Manager.Show(name)
    end
end

function Manager.HideAll()
    for _, name in ipairs(Manager.GetNames()) do
        Manager.Hide(name)
    end
end

function Manager.BringToFront(name)
    local component = Manager.Get(name)

    if not component
        or not component.SetDisplayOrder
        or not component.GetDisplayOrder then

        return false
    end

    local highest = 0

    for _, entry in pairs(Manager.GetAll()) do
        if entry.GetDisplayOrder then
            highest = math.max(
                highest,
                entry:GetDisplayOrder() or 0
            )
        end
    end

    component:SetDisplayOrder(highest + 1)

    return true
end

function Manager.Destroy(name)
    return Manager.Remove(name, true)
end

function Manager.DestroyAll()
    local names = Manager.GetNames()

    for index = #names, 1, -1 do
        Manager.Destroy(names[index])
    end
end

return Manager
