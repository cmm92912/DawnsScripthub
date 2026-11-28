local Component = {}
Component.__index = Component

function Component.new(instance)
    assert(typeof(instance) == "Instance", "Expected an Instance")

    local self = setmetatable({}, Component)

    self.Instance = instance
    self.Enabled = true
    self.Destroyed = false
    self.Connections = {}
    self.InitialProperties = {}

    return self
end

function Component:GetInstance()
    return self.Instance
end

function Component:IsDestroyed()
    return self.Destroyed
end

function Component:Show()
    if not self.Destroyed then
        self.Instance.Visible = true
    end
    return self
end

function Component:Hide()
    if not self.Destroyed then
        self.Instance.Visible = false
    end
    return self
end

function Component:Enable()
    if not self.Destroyed then
        self.Enabled = true
        self.Instance.Interactable = true
    end
    return self
end

function Component:Disable()
    if not self.Destroyed then
        self.Enabled = false
        self.Instance.Interactable = false
    end
    return self
end

function Component:IsEnabled()
    return self.Enabled and not self.Destroyed
end

function Component:SetProperty(property, value)
    if self.Destroyed then
        return self
    end

    if self.InitialProperties[property] == nil then
        self.InitialProperties[property] = {
            Value = self.Instance[property]
        }
    end

    self.Instance[property] = value
    return self
end

function Component:GetProperty(property)
    if self.Destroyed then
        return nil
    end

    return self.Instance[property]
end

function Component:SetProperties(properties)
    for property, value in pairs(properties) do
        self:SetProperty(property, value)
    end

    return self
end

function Component:SetParent(parent)
    if type(parent) == "table" then
        parent = parent:GetInstance()
    end

    return self:SetProperty("Parent", parent)
end

function Component:Connect(signal, callback)
    assert(not self.Destroyed, "Component is destroyed")

    local connection = signal:Connect(callback)

    table.insert(self.Connections, connection)

    return connection
end

function Component:DisconnectAll()
    for _, connection in ipairs(self.Connections) do
        connection:Disconnect()
    end

    table.clear(self.Connections)
end

function Component:Reset()
    if self.Destroyed then
        return self
    end

    for property, entry in pairs(self.InitialProperties) do
        self.Instance[property] = entry.Value
    end

    return self
end

function Component:Destroy()
    if self.Destroyed then
        return
    end

    self.Destroyed = true
    self.Enabled = false

    self:DisconnectAll()

    self.Instance:Destroy()
    self.Instance = nil

    table.clear(self.InitialProperties)
end

return Component
