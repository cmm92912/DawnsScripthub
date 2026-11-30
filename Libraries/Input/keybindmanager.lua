
-- Dawn's Scriptbase
-- Libraries/Input/keybindmanager.lua

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local KeybindManager = {}
KeybindManager.__index = KeybindManager

local ModifierKeys = {
    Ctrl = {
        Enum.KeyCode.LeftControl,
        Enum.KeyCode.RightControl
    },

    Shift = {
        Enum.KeyCode.LeftShift,
        Enum.KeyCode.RightShift
    },

    Alt = {
        Enum.KeyCode.LeftAlt,
        Enum.KeyCode.RightAlt
    }
}

local function NormalizeModifiers(modifiers)
    modifiers = modifiers or {}

    return {
        Ctrl = modifiers.Ctrl == true,
        Shift = modifiers.Shift == true,
        Alt = modifiers.Alt == true
    }
end

local function GetInputKey(input)
    if input.UserInputType == Enum.UserInputType.Keyboard then
        return input.KeyCode
    end

    return input.UserInputType
end

local function IsModifierDown(name)
    for _, key in ipairs(ModifierKeys[name]) do
        if UserInputService:IsKeyDown(key) then
            return true
        end
    end

    return false
end

-- key: the bound key itself. If it's a modifier (a bare LeftShift bind),
-- its own modifier group is skipped, or holding it would block the bind.
local function ModifiersMatch(modifiers, exact, key)
    for name, required in pairs(modifiers) do
        local isOwnKey = key ~= nil and table.find(ModifierKeys[name], key) ~= nil

        if not isOwnKey then
            local down = IsModifierDown(name)

            if required and not down then
                return false
            end

            if exact and down ~= required then
                return false
            end
        end
    end

    return true
end

local function SameModifiers(a, b)
    return a.Ctrl == b.Ctrl
        and a.Shift == b.Shift
        and a.Alt == b.Alt
end

local function Invoke(callback, ...)
    if type(callback) ~= "function" then
        return
    end

    local success, err = pcall(callback, ...)

    if not success then
        warn("[KeybindManager] " .. tostring(err))
    end
end

-- Constructor

function KeybindManager.new()
    local self = setmetatable({}, KeybindManager)

    self.Bindings = {}
    self.ActiveBindings = {}
    self.Connections = {}

    self.Enabled = true
    self.Destroyed = false

    self:_ConnectEvents()

    return self
end

-- Internal connection management

function KeybindManager:_Connect(signal, callback)
    local connection = signal:Connect(callback)

    table.insert(self.Connections, connection)

    return connection
end

function KeybindManager:_CanActivate(binding, processed)
    if not self.Enabled or not binding.Enabled then
        return false
    end

    local typing = UserInputService:GetFocusedTextBox() ~= nil

    -- Typed keys arrive as processed; AllowWhileTyping lets them through.
    if processed and not binding.AllowProcessed
        and not (typing and binding.AllowWhileTyping) then

        return false
    end

    if typing and not binding.AllowWhileTyping then
        return false
    end

    return ModifiersMatch(
        binding.Modifiers,
        binding.ExactModifiers,
        binding.Key
    )
end

function KeybindManager:_Release(name)
    local active = self.ActiveBindings[name]

    if not active then
        return
    end

    self.ActiveBindings[name] = nil

    local binding = self.Bindings[name]

    if binding then
        Invoke(
            binding.OnRelease,
            os.clock() - active.StartTime,
            active.Input
        )
    end
end

function KeybindManager:_ReleaseAll()
    local names = {}

    for name in pairs(self.ActiveBindings) do
        table.insert(names, name)
    end

    for _, name in ipairs(names) do
        self:_Release(name)
    end
end

-- Input handling

function KeybindManager:_ConnectEvents()
    self:_Connect(
        UserInputService.InputBegan,
        function(input, processed)
            local key = GetInputKey(input)

            for name, binding in pairs(self.Bindings) do
                if binding.Key == key
                    and not self.ActiveBindings[name]
                    and self:_CanActivate(binding, processed) then

                    self.ActiveBindings[name] = {
                        Input = input,
                        StartTime = os.clock()
                    }

                    Invoke(binding.OnPress, input)
                end
            end
        end
    )

    self:_Connect(
        UserInputService.InputEnded,
        function(input)
            local key = GetInputKey(input)
            local released = {}

            for name in pairs(self.ActiveBindings) do
                local binding = self.Bindings[name]

                if not binding
                    or binding.Key == key
                    or not ModifiersMatch(
                        binding.Modifiers,
                        binding.ExactModifiers,
                        binding.Key
                    ) then

                    table.insert(released, name)
                end
            end

            for _, name in ipairs(released) do
                self:_Release(name)
            end
        end
    )

    self:_Connect(
        RunService.Heartbeat,
        function(deltaTime)
            local released = {}

            for name, active in pairs(self.ActiveBindings) do
                local binding = self.Bindings[name]

                if not binding
                    or not self:_CanActivate(binding, false) then

                    table.insert(released, name)

                elseif binding.OnHold then
                    Invoke(
                        binding.OnHold,
                        deltaTime,
                        os.clock() - active.StartTime,
                        active.Input
                    )
                end
            end

            for _, name in ipairs(released) do
                self:_Release(name)
            end
        end
    )

    self:_Connect(
        UserInputService.WindowFocusReleased,
        function()
            self:_ReleaseAll()
        end
    )
end

-- Registration

function KeybindManager:Register(name, options)
    assert(not self.Destroyed, "Manager is destroyed")
    assert(type(name) == "string", "Invalid binding name")
    assert(type(options) == "table", "Invalid binding options")
    assert(typeof(options.Key) == "EnumItem", "Invalid key")
    assert(not self.Bindings[name], "Binding already exists: " .. name)

    local binding = {
        Name = name,

        Key = options.Key,
        Modifiers = NormalizeModifiers(options.Modifiers),

        Enabled = options.Enabled ~= false,
        ExactModifiers = options.ExactModifiers ~= false,

        AllowProcessed = options.AllowProcessed == true,
        AllowWhileTyping = options.AllowWhileTyping == true,

        OnPress = options.OnPress,
        OnRelease = options.OnRelease,
        OnHold = options.OnHold
    }

    self.Bindings[name] = binding

    return binding
end

function KeybindManager:Unregister(name)
    if not self.Bindings[name] then
        return false
    end

    self:_Release(name)
    self.Bindings[name] = nil

    return true
end

function KeybindManager:Get(name)
    return self.Bindings[name]
end

function KeybindManager:GetAll()
    return table.clone(self.Bindings)
end

function KeybindManager:Exists(name)
    return self.Bindings[name] ~= nil
end

-- Runtime modification

function KeybindManager:SetKey(name, key, modifiers)
    local binding = self.Bindings[name]

    if not binding then
        return false
    end

    assert(typeof(key) == "EnumItem", "Invalid key")

    self:_Release(name)

    binding.Key = key

    if modifiers ~= nil then
        binding.Modifiers = NormalizeModifiers(modifiers)
    end

    return true
end

function KeybindManager:SetModifiers(name, modifiers)
    local binding = self.Bindings[name]

    if not binding then
        return false
    end

    self:_Release(name)

    binding.Modifiers = NormalizeModifiers(modifiers)

    return true
end

function KeybindManager:SetCallbacks(name, callbacks)
    local binding = self.Bindings[name]

    if not binding then
        return false
    end

    binding.OnPress = callbacks.OnPress
    binding.OnRelease = callbacks.OnRelease
    binding.OnHold = callbacks.OnHold

    return true
end

-- Enable and disable

function KeybindManager:SetEnabled(name, enabled)
    local binding = self.Bindings[name]

    if not binding then
        return false
    end

    binding.Enabled = enabled == true

    if not binding.Enabled then
        self:_Release(name)
    end

    return true
end

function KeybindManager:IsEnabled(name)
    local binding = self.Bindings[name]

    return binding ~= nil and binding.Enabled
end

function KeybindManager:IsHeld(name)
    return self.ActiveBindings[name] ~= nil
end

function KeybindManager:SetManagerEnabled(enabled)
    self.Enabled = enabled == true

    if not self.Enabled then
        self:_ReleaseAll()
    end
end

function KeybindManager:IsManagerEnabled()
    return self.Enabled
end

-- Conflict detection

function KeybindManager:GetConflicts(key, modifiers, exclude)
    modifiers = NormalizeModifiers(modifiers)

    local conflicts = {}

    for name, binding in pairs(self.Bindings) do
        if name ~= exclude
            and binding.Key == key
            and SameModifiers(binding.Modifiers, modifiers) then

            table.insert(conflicts, name)
        end
    end

    table.sort(conflicts)

    return conflicts
end

function KeybindManager:HasConflict(key, modifiers, exclude)
    return #self:GetConflicts(key, modifiers, exclude) > 0
end

-- Human-readable keybind names

function KeybindManager:GetDisplayName(name)
    local binding = self.Bindings[name]

    if not binding then
        return nil
    end

    local parts = {}

    if binding.Modifiers.Ctrl then
        table.insert(parts, "Ctrl")
    end

    if binding.Modifiers.Shift then
        table.insert(parts, "Shift")
    end

    if binding.Modifiers.Alt then
        table.insert(parts, "Alt")
    end

    local keyName = binding.Key.Name

    local aliases = {
        MouseButton1 = "LMB",
        MouseButton2 = "RMB",
        MouseButton3 = "MMB",
        LeftControl = "Left Ctrl",
        RightControl = "Right Ctrl",
        LeftShift = "Left Shift",
        RightShift = "Right Shift",
        LeftAlt = "Left Alt",
        RightAlt = "Right Alt"
    }

    table.insert(parts, aliases[keyName] or keyName)

    return table.concat(parts, " + ")
end

-- Serialization

function KeybindManager:Export()
    local data = {}

    for name, binding in pairs(self.Bindings) do
        data[name] = {
            Key = binding.Key.Name,
            KeyType = tostring(binding.Key.EnumType),

            Modifiers = table.clone(binding.Modifiers),

            Enabled = binding.Enabled,
            ExactModifiers = binding.ExactModifiers,

            AllowProcessed = binding.AllowProcessed,
            AllowWhileTyping = binding.AllowWhileTyping
        }
    end

    return data
end

function KeybindManager:Import(data)
    assert(type(data) == "table", "Invalid import data")

    local imported = {}
    local skipped = {}

    for name, options in pairs(data) do
        local binding = self.Bindings[name]

        if binding and type(options) == "table" then
            local success, key = pcall(function()
                if options.KeyType == "Enum.KeyCode" then
                    return Enum.KeyCode[options.Key]

                elseif options.KeyType == "Enum.UserInputType" then
                    return Enum.UserInputType[options.Key]
                end

                return nil
            end)

            if success and typeof(key) == "EnumItem" then
                self:_Release(name)

                binding.Key = key
                binding.Modifiers =
                    NormalizeModifiers(options.Modifiers)

                binding.Enabled = options.Enabled ~= false

                binding.ExactModifiers =
                    options.ExactModifiers ~= false

                binding.AllowProcessed =
                    options.AllowProcessed == true

                binding.AllowWhileTyping =
                    options.AllowWhileTyping == true

                table.insert(imported, name)
            else
                table.insert(skipped, name)
            end
        else
            table.insert(skipped, name)
        end
    end

    return imported, skipped
end

-- Cleanup

function KeybindManager:Clear()
    self:_ReleaseAll()
    table.clear(self.Bindings)
end

function KeybindManager:Destroy()
    if self.Destroyed then
        return
    end

    self.Destroyed = true
    self.Enabled = false

    self:Clear()

    for _, connection in ipairs(self.Connections) do
        connection:Disconnect()
    end

    table.clear(self.Connections)
end

return KeybindManager
