-- Dawn's Scriptbase
-- Universal/recorder.lua
-- Records what happens for a few seconds and saves it to
-- "Dawn's Scripthub/Dumps/<label> Recording <date>.txt":
--   OUT     remotes your client sends (needs hookmetamethod; skipped if missing)
--   IN      remotes the server sends you (OnClientEvent)
--   VALUE   value object changes under the watched roots
--   ATTR    attribute changes under the watched roots
--   ADDED / REMOVED   objects added to / removed from the watched folders
--   STATE   your humanoid's state changes
--
-- Usage: local Record = Dawn.Fetch("Universal/recorder.lua")
--        Record(Dawn, {Label, Duration, ValueRoots = {...}, AddRemoveRoots = {...},
--                      OnStatus = function(text) end})

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MAX_EVENTS = 5000
local MAX_ADD_REMOVE = 3000
-- Repeating things (gun fire, effects) are cut after this many per kind, so they
-- don't use up the limit before the interesting stuff happens.
local MAX_PER_KIND = 6

local function Format(value, depth)
    depth = depth or 0

    local kind = typeof(value)

    if kind == "Instance" then
        local ok, name = pcall(function() return value:GetFullName() end)

        return ok and name or tostring(value)
    elseif kind == "string" then
        return string.format("%q", value)
    elseif kind == "table" then
        if depth >= 2 then
            return "{...}"
        end

        local parts = {}
        local count = 0

        for key, item in pairs(value) do
            count = count + 1

            if count > 20 then
                table.insert(parts, "...")
                break
            end

            table.insert(parts, tostring(key) .. "=" .. Format(item, depth + 1))
        end

        return "{" .. table.concat(parts, ", ") .. "}"
    end

    return tostring(value)
end

local function FormatArgs(args)
    local parts = {}

    for index = 1, args.n or #args do
        parts[index] = Format(args[index])
    end

    return table.concat(parts, ", ")
end

return function(Dawn, options)
    options = options or {}

    local duration = math.max(options.Duration or 3, 0.1)
    local status = options.OnStatus or function() end

    local events = {}
    local connections = {}
    local recording = true
    local started = os.clock()
    local addRemoveCount = 0

    local function Add(kind, text)
        if not recording or #events >= MAX_EVENTS then
            return
        end

        table.insert(events, {Time = os.clock() - started, Kind = kind, Text = text})
    end

    local function Connect(signal, callback)
        local ok, connection = pcall(function()
            return signal:Connect(callback)
        end)

        if ok and connection then
            table.insert(connections, connection)
        end
    end

    local function Name(instance)
        return Format(instance)
    end

    -- IN: remotes the server fires at you
    for _, root in ipairs({ReplicatedStorage, Workspace}) do
        for _, remote in ipairs(root:GetDescendants()) do
            if remote:IsA("RemoteEvent") then
                Connect(remote.OnClientEvent, function(...)
                    Add("IN", Name(remote) .. "(" .. FormatArgs(table.pack(...)) .. ")")
                end)
            end
        end
    end

    -- VALUE / ATTR: everything under the watched roots
    local watched = 0

    local function Watch(instance)
        watched = watched + 1

        if instance:IsA("ValueBase") then
            Connect(instance.Changed, function(value)
                Add("VALUE", Name(instance) .. " = " .. Format(value))
            end)
        end

        Connect(instance.AttributeChanged, function(attribute)
            local ok, value = pcall(function() return instance:GetAttribute(attribute) end)

            Add("ATTR", Name(instance) .. " @" .. attribute .. " = " .. Format(ok and value or "?"))
        end)
    end

    for _, root in ipairs(options.ValueRoots or {}) do
        if root then
            Watch(root)

            for _, instance in ipairs(root:GetDescendants()) do
                Watch(instance)
            end
        end
    end

    -- ADDED / REMOVED
    local kindCounts = {}
    local hidden = {}

    -- Groups an object with the top-level thing it belongs to under the root
    -- (Workspace.Fire.Smoke counts as "Fire").
    local function Kind(root, instance)
        local top = instance

        while top.Parent and top.Parent ~= root do
            top = top.Parent
        end

        return top.Name .. " [" .. top.ClassName .. "]"
    end

    local function AddRemove(kind, root, instance)
        addRemoveCount = addRemoveCount + 1

        local key = kind .. " " .. Kind(root, instance)

        kindCounts[key] = (kindCounts[key] or 0) + 1

        -- A whole object (with its children) arriving at once is one "time".
        if kindCounts[key] > MAX_PER_KIND * 8 then
            hidden[key] = (hidden[key] or 0) + 1
            return
        end

        if addRemoveCount <= MAX_ADD_REMOVE then
            Add(kind, Name(instance) .. " [" .. instance.ClassName .. "]")
        end
    end

    for _, root in ipairs(options.AddRemoveRoots or {}) do
        if root then
            Connect(root.DescendantAdded, function(instance)
                pcall(AddRemove, "ADDED", root, instance)
            end)

            Connect(root.DescendantRemoving, function(instance)
                pcall(AddRemove, "REMOVED", root, instance)
            end)
        end
    end

    -- STATE: your humanoid
    local character = Players.LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")

    if humanoid then
        Connect(humanoid.StateChanged, function(old, new)
            Add("STATE", tostring(old) .. " -> " .. tostring(new))
        end)
    end

    -- OUT: remotes you send. Only the call is noted inside the hook; it's
    -- formatted after recording so the hook stays fast.
    local outgoing = {}
    local oldNamecall = nil
    local hooked = false

    local mode = options.Outgoing or "Safe"
    local REMOTE_CLASSES = {RemoteEvent = true, RemoteFunction = true, UnreliableRemoteEvent = true}

    if mode ~= "Off" and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local wrap = type(newcclosure) == "function" and newcclosure or function(f) return f end

        local ok = pcall(function()
            oldNamecall = hookmetamethod(game, "__namecall", wrap(function(self, ...)
                -- Safe mode: anything that isn't a remote goes straight through untouched.
                if mode == "Safe" and (typeof(self) ~= "Instance" or not REMOTE_CLASSES[self.ClassName]) then
                    return oldNamecall(self, ...)
                end
                if recording and not (type(checkcaller) == "function" and checkcaller()) then
                    local method = getnamecallmethod()

                    if method == "FireServer" or method == "InvokeServer" then
                        table.insert(outgoing, {
                            Time = os.clock() - started,
                            Remote = self,
                            Method = method,
                            Args = table.pack(...)
                        })
                    end
                end

                return oldNamecall(self, ...)
            end))
        end)

        hooked = ok and oldNamecall ~= nil
    end

    -- Record
    local remaining = duration

    while remaining > 0 do
        status("Recording... " .. string.format("%.1f", remaining) .. "s")

        local step = math.min(remaining, 0.25)

        task.wait(step)
        remaining = remaining - step
    end

    recording = false

    if hooked then
        pcall(function()
            hookmetamethod(game, "__namecall", oldNamecall)
        end)
    end

    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end

    for _, call in ipairs(outgoing) do
        table.insert(events, {
            Time = call.Time,
            Kind = "OUT",
            Text = Name(call.Remote) .. ":" .. call.Method .. "(" .. FormatArgs(call.Args) .. ")"
        })
    end

    table.sort(events, function(a, b)
        return a.Time < b.Time
    end)

    -- Save
    local okName, placeInfo = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
    end)
    local lines = {
        "Dawn's Scripthub recording",
        "Label: " .. tostring(options.Label or "none"),
        "Game: " .. tostring(okName and placeInfo and placeInfo.Name or "unknown"),
        "Date: " .. os.date("%Y-%m-%d %H:%M:%S"),
        "PlaceId: " .. tostring(game.PlaceId),
        "Length: " .. duration .. "s",
        "Watching " .. watched .. " objects",
        "Outgoing remotes: " .. (hooked and ("recorded (" .. mode .. " mode)")
            or (mode == "Off" and "off (hook disabled)" or "NOT recorded (your executor has no hookmetamethod)")),
        ""
    }

    if #events == 0 then
        table.insert(lines, "(nothing happened)")
    end

    for _, event in ipairs(events) do
        table.insert(lines, string.format("%6.3fs  %-7s %s", event.Time, event.Kind, event.Text))
    end

    if #events >= MAX_EVENTS then
        table.insert(lines, "... stopped at " .. MAX_EVENTS .. " events")
    end

    local hiddenKeys = {}

    for key in pairs(hidden) do
        table.insert(hiddenKeys, key)
    end

    table.sort(hiddenKeys)

    if #hiddenKeys > 0 then
        table.insert(lines, "")
        table.insert(lines, "Repeats left out (after the first few):")

        for _, key in ipairs(hiddenKeys) do
            table.insert(lines, "  " .. key .. "  x" .. hidden[key] .. " more")
        end
    end

    local label = tostring(options.Label or "Recording"):gsub("[^%w%s%-_]", "")
    local name = "Dumps/" .. label .. " Recording " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt"
    local text = table.concat(lines, "\n")
    local path = (not options.NoSave) and Dawn.Storage.WriteText(name, text) or nil

    if path then
        Dawn.Log("Event", "Recording saved: " .. path .. " (" .. #events .. " events)")
    end

    return path, #events, text, hooked
end
