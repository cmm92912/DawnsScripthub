local Cleanup = {}
Cleanup.__index = Cleanup

local function dispose(resource, method)
    if method then
        resource[method](resource)
        return
    end

    local kind = typeof(resource)

    if kind == "RBXScriptConnection" then
        resource:Disconnect()

    elseif kind == "Instance" then
        if resource:IsA("Tween") then
            resource:Cancel()
        end

        resource:Destroy()

    elseif kind == "function" then
        resource()

    elseif kind == "thread" then
        if coroutine.status(resource) ~= "dead" then
            task.cancel(resource)
        end

    elseif kind == "table" then
        if type(resource.Destroy) == "function" then
            resource:Destroy()
        elseif type(resource.Disconnect) == "function" then
            resource:Disconnect()
        else
            error("Unsupported cleanup resource")
        end

    else
        error("Unsupported resource type: " .. kind)
    end
end

local function safeDispose(resource, method)
    local success, message = pcall(dispose, resource, method)

    if not success then
        warn("[Dawn GUI] Cleanup failed: " .. tostring(message))
    end
end

function Cleanup.new()
    return setmetatable({
        _resources = {},
        _destroyed = false,
        _cleaning = false
    }, Cleanup)
end

function Cleanup:Add(resource, method)
    assert(resource ~= nil, "Expected a resource")

    if self._destroyed or self._cleaning then
        safeDispose(resource, method)
        return resource
    end

    table.insert(self._resources, {
        Resource = resource,
        Method = method
    })

    return resource
end

function Cleanup:Remove(resource, shouldDispose)
    for index = #self._resources, 1, -1 do
        local entry = self._resources[index]

        if entry.Resource == resource then
            table.remove(self._resources, index)

            if shouldDispose ~= false then
                safeDispose(entry.Resource, entry.Method)
            end

            return true
        end
    end

    return false
end

function Cleanup:Connect(signal, callback)
    assert(not self._destroyed, "Cleanup manager is destroyed")

    return self:Add(signal:Connect(callback))
end

function Cleanup:Count()
    return #self._resources
end

function Cleanup:IsDestroyed()
    return self._destroyed
end

function Cleanup:Clean()
    if self._cleaning then
        return
    end

    self._cleaning = true

    while #self._resources > 0 do
        local entry = table.remove(self._resources)

        safeDispose(entry.Resource, entry.Method)
    end

    self._cleaning = false
end

function Cleanup:Destroy()
    if self._destroyed then
        return
    end

    self._destroyed = true
    self:Clean()
end

return Cleanup
