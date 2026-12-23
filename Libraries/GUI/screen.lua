local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Screen = {}
Screen.__index = Screen

function Screen.new(options)
    options = options or {}

    local parent = options.Parent

    -- Overlay screens sit above everything, the Roblox menu included: the executor's hidden
    -- UI container (or CoreGui) instead of PlayerGui, top display order, drawn over the menu blur.
    if not parent and options.Overlay then
        if type(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and hui then parent = hui end
        end
        if not parent then
            local ok, core = pcall(function() return game:GetService("CoreGui") end)
            if ok and core and pcall(function() local _ = core.Name end) then
                -- Only use CoreGui if we can actually put things in it.
                local test = Instance.new("Folder")
                if pcall(function() test.Parent = core end) then parent = core end
                test:Destroy()
            end
        end
    end

    if not parent then
        local player = Players.LocalPlayer

        assert(player, "Screen must be created on the client")

        parent = player:WaitForChild("PlayerGui")
    end

    local instance = Instance.new("ScreenGui")

    instance.Name = options.Name or "DawnScreen"
    instance.ResetOnSpawn = options.ResetOnSpawn == true
    instance.IgnoreGuiInset = options.IgnoreGuiInset == true
    instance.DisplayOrder = options.DisplayOrder or (options.Overlay and 999999 or 0)
    if options.Overlay then
        pcall(function() instance.OnTopOfCoreBlur = true end)
    end
    instance.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    instance.Enabled = options.Enabled ~= false

    local root = Instance.new("Frame")

    root.Name = "Root"
    root.Size = UDim2.fromScale(1, 1)
    root.BackgroundTransparency = 1
    root.BorderSizePixel = 0
    root.Parent = instance

    local self = setmetatable({
        Instance = instance,
        Root = root,

        _destroyed = false,
        _connections = {},
        _viewportConnection = nil,
        _scaleController = nil
    }, Screen)

    instance.Parent = parent

    return self
end

function Screen:GetInstance()
    return self.Instance
end

function Screen:GetRoot()
    return self.Root
end

function Screen:IsDestroyed()
    return self._destroyed
end

function Screen:IsVisible()
    return not self._destroyed
        and self.Instance.Enabled
end

function Screen:Show()
    if not self._destroyed then
        self.Instance.Enabled = true
    end

    return self
end

function Screen:Hide()
    if not self._destroyed then
        self.Instance.Enabled = false
    end

    return self
end

function Screen:Toggle()
    if self:IsVisible() then
        return self:Hide()
    end

    return self:Show()
end

function Screen:SetDisplayOrder(order)
    if not self._destroyed then
        self.Instance.DisplayOrder = order
    end

    return self
end

function Screen:GetDisplayOrder()
    if self._destroyed then
        return nil
    end

    return self.Instance.DisplayOrder
end

function Screen:SetIgnoreGuiInset(enabled)
    if not self._destroyed then
        self.Instance.IgnoreGuiInset = enabled == true
    end

    return self
end

function Screen:GetSize()
    if self._destroyed then
        return Vector2.zero
    end

    return self.Root.AbsoluteSize
end

function Screen:GetPosition()
    if self._destroyed then
        return Vector2.zero
    end

    return self.Root.AbsolutePosition
end

function Screen:ToLocalPosition(position)
    return position - self:GetPosition()
end

function Screen:ToScreenPosition(position)
    return position + self:GetPosition()
end

function Screen:Add(component)
    assert(not self._destroyed, "Screen is destroyed")

    local instance = component

    if type(component) == "table" then
        instance = component:GetInstance()
    end

    assert(
        typeof(instance) == "Instance"
        and instance:IsA("GuiObject"),
        "Expected a GuiObject"
    )

    instance.Parent = self.Root

    return component
end

function Screen:Connect(signal, callback)
    assert(not self._destroyed, "Screen is destroyed")

    local connection = signal:Connect(callback)

    table.insert(self._connections, connection)

    return connection
end

function Screen:BindScale(controller, scaleModule)
    assert(not self._destroyed, "Screen is destroyed")

    self:UnbindScale()

    self._scaleController = controller

    local function update()
        if self._destroyed then
            return
        end

        scaleModule.Apply(controller)
    end

    local function bindCamera()
        if self._viewportConnection then
            self._viewportConnection:Disconnect()
            self._viewportConnection = nil
        end

        local camera = Workspace.CurrentCamera

        if camera then
            self._viewportConnection =
                camera:GetPropertyChangedSignal(
                    "ViewportSize"
                ):Connect(update)
        end

        update()
    end

    self._cameraConnection =
        Workspace:GetPropertyChangedSignal(
            "CurrentCamera"
        ):Connect(bindCamera)

    self._scaleModule = scaleModule

    bindCamera()

    return self
end

function Screen:UnbindScale()
    if self._viewportConnection then
        self._viewportConnection:Disconnect()
        self._viewportConnection = nil
    end

    if self._cameraConnection then
        self._cameraConnection:Disconnect()
        self._cameraConnection = nil
    end

    if self._scaleController and self._scaleModule then
        self._scaleModule.Remove(self._scaleController)
    end

    self._scaleController = nil
    self._scaleModule = nil

    return self
end

function Screen:Clear()
    if not self._destroyed then
        self:UnbindScale()
        self.Root:ClearAllChildren()
    end

    return self
end

function Screen:Destroy()
    if self._destroyed then
        return
    end

    self._destroyed = true

    self:UnbindScale()

    for _, connection in ipairs(self._connections) do
        connection:Disconnect()
    end

    table.clear(self._connections)

    self.Instance:Destroy()

    self.Instance = nil
    self.Root = nil
end

return Screen
