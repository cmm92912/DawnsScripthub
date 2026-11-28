local State = {}
State.__index = State

function State.new(defaultValue, validator)
    local self = setmetatable({
        _value = defaultValue,
        _default = defaultValue,
        _validator = validator,
        _destroyed = false,
        _changed = Instance.new("BindableEvent")
    }, State)

    if validator then
        assert(
            validator(defaultValue),
            "Invalid default state value"
        )
    end

    return self
end

function State:Get()
    return self._value
end

function State:GetDefault()
    return self._default
end

function State:IsDestroyed()
    return self._destroyed
end

function State:IsDefault()
    return self._value == self._default
end

function State:Validate(value)
    if not self._validator then
        return true
    end

    return self._validator(value) == true
end

function State:Set(value, silent)
    assert(not self._destroyed, "State is destroyed")

    if not self:Validate(value) then
        return false, "Invalid state value"
    end

    local previous = self._value

    if previous == value then
        return true
    end

    self._value = value

    if not silent then
        self._changed:Fire(value, previous)
    end

    return true
end

function State:SetDefault(value, reset)
    assert(not self._destroyed, "State is destroyed")

    if not self:Validate(value) then
        return false, "Invalid default value"
    end

    self._default = value

    if reset then
        return self:Reset()
    end

    return true
end

function State:SetValidator(validator)
    assert(not self._destroyed, "State is destroyed")

    assert(
        validator == nil or type(validator) == "function",
        "Expected a validator function"
    )

    if validator then
        if not validator(self._value)
            or not validator(self._default) then

            return false, "Existing state is invalid"
        end
    end

    self._validator = validator

    return true
end

function State:Update(callback, silent)
    assert(type(callback) == "function", "Expected a function")

    return self:Set(
        callback(self._value),
        silent
    )
end

function State:Toggle(silent)
    assert(
        type(self._value) == "boolean",
        "Toggle requires a boolean state"
    )

    return self:Set(not self._value, silent)
end

function State:Reset(silent)
    return self:Set(self._default, silent)
end

function State:Connect(callback)
    assert(not self._destroyed, "State is destroyed")

    return self._changed.Event:Connect(callback)
end

function State:Once(callback)
    assert(not self._destroyed, "State is destroyed")

    return self._changed.Event:Once(callback)
end

function State:Destroy()
    if self._destroyed then
        return
    end

    self._destroyed = true

    self._changed:Destroy()

    self._changed = nil
    self._validator = nil
    self._value = nil
    self._default = nil
end

return State
