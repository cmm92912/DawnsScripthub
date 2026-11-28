local Event = {}
Event.__index = Event

function Event.new()
    local self = setmetatable({}, Event)

    self._bindable = Instance.new("BindableEvent")
    self._destroyed = false

    return self
end

function Event:Connect(callback)
    assert(not self._destroyed, "Event is destroyed")
    assert(type(callback) == "function", "Expected a function")

    return self._bindable.Event:Connect(callback)
end

function Event:Once(callback)
    assert(not self._destroyed, "Event is destroyed")
    assert(type(callback) == "function", "Expected a function")

    return self._bindable.Event:Once(callback)
end

function Event:Fire(...)
    if self._destroyed then
        return
    end

    self._bindable:Fire(...)
end

function Event:Wait()
    assert(not self._destroyed, "Event is destroyed")

    return self._bindable.Event:Wait()
end

function Event:IsDestroyed()
    return self._destroyed
end

function Event:Destroy()
    if self._destroyed then
        return
    end

    self._destroyed = true

    self._bindable:Destroy()
    self._bindable = nil
end

return Event
