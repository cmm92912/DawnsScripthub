local Container = {}
Container.__index = Container

local function unwrap(component)
    if type(component) == "table" then
        return component:GetInstance()
    end

    return component
end

local function destroy(component)
    component:Destroy()
end

function Container.new(instance)
    assert(
        typeof(instance) == "Instance"
        and instance:IsA("GuiObject"),
        "Expected a GuiObject"
    )

    return setmetatable({
        Instance = instance,
        _children = {},
        _destroyed = false
    }, Container)
end

function Container:GetInstance()
    return self.Instance
end

function Container:IsDestroyed()
    return self._destroyed
end

function Container:Add(component, name)
    assert(not self._destroyed, "Container is destroyed")

    local instance = unwrap(component)

    assert(
        typeof(instance) == "Instance"
        and instance:IsA("GuiObject"),
        "Expected a GUI component"
    )

    assert(
        instance ~= self.Instance
        and not self.Instance:IsDescendantOf(instance),
        "Circular parenting is not allowed"
    )

    for _, entry in ipairs(self._children) do
        assert(
            unwrap(entry.Component) ~= instance,
            "Component already registered"
        )
    end

    name = name or instance.Name

    instance.Parent = self.Instance

    table.insert(self._children, {
        Name = name,
        Component = component
    })

    return component
end

function Container:Remove(component, shouldDestroy)
    if self._destroyed then
        return false
    end

    for index, entry in ipairs(self._children) do
        if entry.Component == component
            or unwrap(entry.Component) == component then

            table.remove(self._children, index)

            if shouldDestroy then
                destroy(entry.Component)
            else
                local instance = unwrap(entry.Component)

                if instance then
                    instance.Parent = nil
                end
            end

            return true
        end
    end

    return false
end

function Container:GetChild(name)
    for _, entry in ipairs(self._children) do
        if entry.Name == name then
            return entry.Component
        end
    end

    return nil
end

function Container:GetChildren()
    local children = {}

    for _, entry in ipairs(self._children) do
        table.insert(children, entry.Component)
    end

    return children
end

function Container:Contains(component)
    for _, entry in ipairs(self._children) do
        if entry.Component == component
            or unwrap(entry.Component) == component then

            return true
        end
    end

    return false
end

function Container:Count()
    return #self._children
end

function Container:IsEmpty()
    return #self._children == 0
end

function Container:SetOrder(component, order)
    assert(not self._destroyed, "Container is destroyed")
    assert(self:Contains(component), "Component not registered")

    unwrap(component).LayoutOrder = order

    return self
end

function Container:Reorder()
    assert(not self._destroyed, "Container is destroyed")

    for index, entry in ipairs(self._children) do
        local instance = unwrap(entry.Component)

        if instance then
            instance.LayoutOrder = index
        end
    end

    return self
end

function Container:Show()
    if not self._destroyed then
        self.Instance.Visible = true
    end

    return self
end

function Container:Hide()
    if not self._destroyed then
        self.Instance.Visible = false
    end

    return self
end

function Container:SetClipping(enabled)
    if not self._destroyed then
        self.Instance.ClipsDescendants = enabled == true
    end

    return self
end

function Container:Clear(shouldDestroy)
    local children = self._children

    self._children = {}

    for index = #children, 1, -1 do
        local component = children[index].Component

        if shouldDestroy ~= false then
            destroy(component)
        else
            local instance = unwrap(component)

            if instance then
                instance.Parent = nil
            end
        end
    end

    return self
end

function Container:Destroy()
    if self._destroyed then
        return
    end

    self._destroyed = true

    self:Clear(true)

    self.Instance:Destroy()
    self.Instance = nil
end

return Container
