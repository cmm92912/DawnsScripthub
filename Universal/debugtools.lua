-- Dawn's Scriptbase
-- Universal/debugtools.lua
-- Universal > Debug, below Dump / Record: research tools for any game.
--
--   Target            one object the other tools work on: type a path, click it in the world,
--                     or pick it in the Explorer.
--   Explorer          browse the game tree; shows properties + attributes of the selection.
--   Watch             logs every property / attribute / child change on the target (and inside it).
--   Connections       every function hooked to the target's signals, with the script it's from;
--                     call them, or turn them off and on.
--   Script dump       one script: decompiled code + its live upvalues, constants and env.
--   Remote spy        live remotes (out, optionally in) with full arguments and the script that sent them.
--   Find what does X  searches script constants, live tables and the instance tree for a word or number.
--   Anti-cheat scan   flags scripts that kick, report, or watch your speed / jump / body movers.
--   Kick catcher      blocks kicks from the game's scripts; logs + notifies the reason and the script.
--   Input logger      keys the game binds (ContextActionService + UserInputService), live key log.
--
-- Everything saves to Dawn's Scripthub/Dumps/ with the game's name in the file name.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local LocalPlayer = Players.LocalPlayer

return function(Dawn, tools)
    local GUI = Dawn.GUI
    local ui = Dawn.UI
    local list = tools.List
    local alive = true
    Dawn.AddCleanup(function() alive = false end)

    local settings = Dawn.GameConfig.Section("DebugTools")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {SpyOn = false, SpyIncoming = false, SpyIgnore = "", KickCatch = false, InputLog = false, NotifyPos = {}})

    local function Stamp() return os.date("%Y-%m-%d %H-%M-%S") end
    local function WriteFile(kind, text)
        local name = tools.GameName and tools.GameName() or ""
        local path = Dawn.Storage.WriteText("Dumps/" .. (name ~= "" and (name .. " ") or "") .. kind .. " " .. Stamp() .. ".txt", text)
        if not path and type(setclipboard) == "function" then
            setclipboard(text)
            return "clipboard"
        end
        return path
    end

    local notifier
    pcall(function()
        notifier = Dawn.Fetch("Universal/notifier.lua")(Dawn, {Name = "Tools", Settings = settings.NotifyPos, Save = Save})
        Dawn.AddCleanup(function() notifier.Destroy() end)
    end)
    local function Notify(title, text)
        pcall(Dawn.Log, "Event", title .. ": " .. text)
        if notifier then pcall(notifier.Notify, title, text) end
    end

    -- helpers -----------------------------------------------------------------------------------
    local function Path(inst)
        if typeof(inst) ~= "Instance" then return tostring(inst) end
        local ok, full = pcall(function() return inst:GetFullName() end)
        return ok and full or inst.Name
    end

    local function Ser(v, depth, seen)
        depth = depth or 0
        local t = typeof(v)
        if t == "string" then return string.format("%q", #v > 200 and (v:sub(1, 200) .. "...") or v)
        elseif t == "Instance" then return Path(v)
        elseif t == "table" then
            seen = seen or {}
            if seen[v] then return "{<cycle>}" end
            if depth >= 3 then return "{...}" end
            seen[v] = true
            local parts, n = {}, 0
            for k, val in pairs(v) do
                n = n + 1
                if n > 25 then table.insert(parts, "...") break end
                local key = type(k) == "string" and k or ("[" .. Ser(k, depth + 1, seen) .. "]")
                table.insert(parts, key .. " = " .. Ser(val, depth + 1, seen))
            end
            return "{" .. table.concat(parts, ", ") .. "}"
        elseif t == "buffer" then
            local ok, len = pcall(buffer.len, v)
            local bytes = {}
            if ok then for i = 0, math.min(len, 48) - 1 do table.insert(bytes, string.format("%02X", buffer.readu8(v, i))) end end
            return "buffer(" .. tostring(len) .. ")[" .. table.concat(bytes, " ") .. (ok and len > 48 and " ..." or "") .. "]"
        end
        return tostring(v)
    end

    local function SerArgs(args, n)
        local out = {}
        for i = 1, (n or #args) do out[i] = Ser(args[i]) end
        return table.concat(out, ", ")
    end

    local function ScriptOf(fn)
        local ok, src = pcall(debug.info, fn, "s")
        if ok and src then return src end
        return "?"
    end

    local function CallerName()
        if type(getcallingscript) == "function" then
            local ok, s = pcall(getcallingscript)
            if ok and s then return Path(s) end
        end
        return "?"
    end

    local function ResolvePath(text)
        text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^game%.", "")
        if text == "" then return nil end
        local node
        for part in text:gmatch("[^%.]+") do
            if not node then
                local ok, svc = pcall(game.GetService, game, part)
                node = ok and svc or game:FindFirstChild(part)
                if part == "LocalPlayer" then node = LocalPlayer end
            else
                node = node:FindFirstChild(part)
            end
            if not node then return nil end
        end
        return node
    end

    -- A text box that shows the last lines of a log.
    local function LogBox(parent, order, height)
        local box = ui.Label(parent, "", order, {Faded = true, Height = height or 130, TextSize = 12})
        box.Font = Enum.Font.Code
        box.TextYAlignment = Enum.TextYAlignment.Top
        box.TextTruncate = Enum.TextTruncate.AtEnd
        local lines, all = {}, {}
        local api = {}
        function api.Add(line)
            table.insert(all, line)
            if #all > 5000 then table.remove(all, 1) end
            table.insert(lines, line)
            if #lines > 9 then table.remove(lines, 1) end
            box.Text = table.concat(lines, "\n")
        end
        function api.Clear() lines, all = {}, {} box.Text = "" end
        function api.All() return all end
        return api
    end

    local function Field(parent, placeholder, order, initial)
        return GUI.CreateWidget("TextField", parent, {
            Name = placeholder, Text = initial or "", Placeholder = placeholder, MaxLength = 300,
            Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order,
        })
    end

    local hooks = {} -- namecall listeners: function(self, method, args, n) -> blockResult? (true = block)

    local HOOKED_METHODS = {FireServer = true, InvokeServer = true, Fire = true, Invoke = true, Kick = true, kick = true}

    -- The hook is only put in while the Remote spy or the Kick catcher is on, and taken out
    -- when both are off: some games (Linglox) bait for namecall hooks and kick right away.
    local old, hooked = nil, false
    local function SetHook(want)
        if type(hookmetamethod) ~= "function" then return end
        if want and not hooked then
            hooked = true
            old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if alive and #hooks > 0 and not checkcaller() then
                local method = getnamecallmethod()
                if not HOOKED_METHODS[method] then return old(self, ...) end
                local n = select("#", ...)
                local args = {...}
                for _, h in ipairs(hooks) do
                    local ok, block = pcall(h, self, method, args, n)
                    if ok and block then return nil end
                end
            end
            return old(self, ...)
            end))
        elseif not want and hooked and old then
            hooked = false
            pcall(hookmetamethod, game, "__namecall", old)
        end
    end
    local function UpdateHook()
        SetHook(alive and (settings.SpyOn or settings.KickCatch) and true or false)
    end
    Dawn.AddCleanup(function() SetHook(false) end)

    local order = 10
    local function NextOrder() order = order + 1 return order end

    -- Target ----------------------------------------------------------------------------------
    local target = nil
    local targetListeners = {}
    local targetSection = ui.Section(list, "Target (for Explorer / Watch / Connections / Script dump)", NextOrder(), "Tools.Target", true)
    local targetLabel = ui.Label(targetSection, "No target. Type a path, click something, or pick it in the Explorer.", 1, {Faded = true, Height = 34})
    local pathField = Field(targetSection, "Path, e.g. Workspace.Trees.Normal_1", 2)

    local function SetTarget(inst)
        target = inst
        targetLabel.Text = inst and ("Target: " .. Path(inst) .. "  [" .. inst.ClassName .. "]") or "No target."
        for _, fn in ipairs(targetListeners) do pcall(fn, inst) end
    end

    pathField.OnSubmitted:Connect(function()
        local inst = ResolvePath(pathField:GetText())
        if inst then SetTarget(inst) else targetLabel.Text = "Couldn't find that path." end
    end)
    ui.Button(targetSection, "Use typed path", 3, function()
        local inst = ResolvePath(pathField:GetText())
        if inst then SetTarget(inst) else targetLabel.Text = "Couldn't find that path." end
    end)
    ui.Button(targetSection, "Click something in the world", 4, function()
        targetLabel.Text = "Click a part in the world..."
        task.spawn(function()
            local mouse = LocalPlayer:GetMouse()
            mouse.Button1Down:Wait()
            local hit = mouse.Target
            if hit then SetTarget(hit) else targetLabel.Text = "Nothing there. Try again." end
        end)
    end)
    ui.Button(targetSection, "Target: go up to the parent", 5, function()
        if target and target.Parent then SetTarget(target.Parent) end
    end)

    -- Explorer --------------------------------------------------------------------------------
    local exSection = ui.Section(list, "Explorer", NextOrder(), "Tools.Explorer", false)
    local exInfo = ui.Label(exSection, "", 1, {Faded = true, Height = 110, TextSize = 12})
    exInfo.Font = Enum.Font.Code
    exInfo.TextYAlignment = Enum.TextYAlignment.Top
    local exRows = Instance.new("Frame")
    exRows.BackgroundTransparency = 1
    exRows.Size = UDim2.new(1, 0, 0, 0)
    exRows.AutomaticSize = Enum.AutomaticSize.Y
    exRows.LayoutOrder = 3
    exRows.Parent = exSection
    local exLayout = Instance.new("UIListLayout")
    exLayout.SortOrder = Enum.SortOrder.LayoutOrder
    exLayout.Padding = UDim.new(0, 2)
    exLayout.Parent = exRows

    local COMMON_PROPS = {"Position", "Size", "CFrame", "Transparency", "CanCollide", "Anchored", "Value", "Text",
        "Enabled", "Visible", "Health", "MaxHealth", "WalkSpeed", "JumpPower", "MaxActivationDistance", "HoldDuration",
        "ActionText", "ObjectText", "Disabled", "Material", "BrickColor", "Color", "Locked", "Archivable", "Adornee"}

    local function ShowInfo(inst)
        if not inst then exInfo.Text = "Pick a target to browse from it, or start at the top." return end
        local lines = {Path(inst) .. "  [" .. inst.ClassName .. "]"}
        local props = {}
        for _, p in ipairs(COMMON_PROPS) do
            local ok, v = pcall(function() return inst[p] end)
            if ok and v ~= nil then
                table.insert(props, p .. "=" .. Ser(v))
            end
        end
        if #props > 0 then table.insert(lines, table.concat(props, "  ")) end
        local attrs = {}
        for k, v in pairs(inst:GetAttributes()) do table.insert(attrs, k .. "=" .. Ser(v)) end
        table.sort(attrs)
        if #attrs > 0 then table.insert(lines, "Attributes: " .. table.concat(attrs, "  ")) end
        local tags = {}
        pcall(function() tags = inst:GetTags() end)
        if #tags > 0 then table.insert(lines, "Tags: " .. table.concat(tags, ", ")) end
        exInfo.Text = table.concat(lines, "\n")
    end

    local function DrawChildren(inst)
        for _, c in ipairs(exRows:GetChildren()) do if not c:IsA("UIListLayout") then c:Destroy() end end
        local kids
        if inst then kids = inst:GetChildren() else kids = game:GetChildren() end
        table.sort(kids, function(a, b) return a.Name:lower() < b.Name:lower() end)
        for i, kid in ipairs(kids) do
            if i > 80 then
                ui.Label(exRows, ("... and %d more"):format(#kids - 80), i, {Faded = true})
                break
            end
            local n = 0
            pcall(function() n = #kid:GetChildren() end)
            ui.Button(exRows, ("%s  [%s]%s"):format(kid.Name, kid.ClassName, n > 0 and ("  (" .. n .. ")") or ""), i, function()
                SetTarget(kid)
            end)
        end
    end

    local exOpen = false
    ui.Button(exSection, "Refresh / browse from the target", 2, function()
        exOpen = true
        ShowInfo(target)
        DrawChildren(target)
    end)
    table.insert(targetListeners, function(inst)
        if exOpen then ShowInfo(inst) DrawChildren(inst) end
    end)
    ShowInfo(nil)

    -- Watch -----------------------------------------------------------------------------------
    local watchSection = ui.Section(list, "Watch the target", NextOrder(), "Tools.Watch", false)
    local watchStatus = ui.Label(watchSection, "Not watching.", 1, {Faded = true})
    local watchLog = LogBox(watchSection, 5)
    local watchConns = {}
    local watchStart = 0

    local function StopWatch()
        for _, c in ipairs(watchConns) do pcall(function() c:Disconnect() end) end
        watchConns = {}
        watchStatus.Text = "Not watching."
    end

    local function WatchOne(inst, root)
        local rel = inst == root and inst.Name or inst:GetFullName():sub(#root:GetFullName() + 2)
        local function line(s) watchLog.Add(("%6.2fs  %s"):format(os.clock() - watchStart, s)) end
        table.insert(watchConns, inst.Changed:Connect(function(prop)
            if prop == "Parent" or prop == "Name" then return end
            local ok, v = pcall(function() return inst[prop] end)
            line(rel .. "." .. prop .. " = " .. (ok and Ser(v) or "?"))
        end))
        table.insert(watchConns, inst.AttributeChanged:Connect(function(a)
            line(rel .. " @" .. a .. " = " .. Ser(inst:GetAttribute(a)))
        end))
    end

    ui.Button(watchSection, "Start watching the target (and everything inside it)", 2, function()
        StopWatch()
        if not target then watchStatus.Text = "Set a target first." return end
        local root = target
        watchStart = os.clock()
        watchLog.Clear()
        local count = 0
        WatchOne(root, root)
        for _, d in ipairs(root:GetDescendants()) do
            count = count + 1
            if count > 400 then break end
            WatchOne(d, root)
        end
        table.insert(watchConns, root.DescendantAdded:Connect(function(d)
            watchLog.Add(("%6.2fs  ADDED   %s [%s]"):format(os.clock() - watchStart, Path(d), d.ClassName))
            if #watchConns < 1200 then WatchOne(d, root) end
        end))
        table.insert(watchConns, root.DescendantRemoving:Connect(function(d)
            watchLog.Add(("%6.2fs  REMOVED %s [%s]"):format(os.clock() - watchStart, Path(d), d.ClassName))
        end))
        table.insert(watchConns, root.AncestryChanged:Connect(function()
            watchLog.Add(("%6.2fs  TARGET moved to %s"):format(os.clock() - watchStart, Path(root.Parent)))
        end))
        watchStatus.Text = ("Watching %s (%d objects inside)"):format(Path(root), math.min(count, 400))
    end)
    ui.Button(watchSection, "Stop", 3, StopWatch)
    ui.Button(watchSection, "Save watch log", 4, function()
        local p = WriteFile("Watch", "Target: " .. Path(target) .. "\n\n" .. table.concat(watchLog.All(), "\n"))
        watchStatus.Text = "Saved to " .. tostring(p)
    end)
    Dawn.AddCleanup(StopWatch)

    -- Connections ---------------------------------------------------------------------------
    local SIGNALS = {"Triggered", "TriggerEnded", "PromptButtonHoldBegan", "PromptButtonHoldEnded", "Activated",
        "Deactivated", "Equipped", "Unequipped", "OnClientEvent", "OnClientInvoke", "MouseClick", "MouseButton1Click",
        "MouseButton1Down", "Activated", "FocusLost", "Touched", "TouchEnded", "Changed", "ChildAdded", "ChildRemoved",
        "AttributeChanged", "Event", "Died", "HealthChanged", "StateChanged"}

    local connSection = ui.Section(list, "Connections on the target", NextOrder(), "Tools.Connections", false)
    local connLog = LogBox(connSection, 6, 150)
    local connStatus = ui.Label(connSection, "", 1, {Faded = true})
    local found = {}

    local function ListConnections()
        found = {}
        connLog.Clear()
        if not target then connStatus.Text = "Set a target first." return end
        if type(getconnections) ~= "function" then connStatus.Text = "Your executor has no getconnections." return end
        local seen = {}
        for _, name in ipairs(SIGNALS) do
            if not seen[name] then
                seen[name] = true
                local ok, sig = pcall(function() return target[name] end)
                if ok and typeof(sig) == "RBXScriptSignal" then
                    local ok2, conns = pcall(getconnections, sig)
                    if ok2 then
                        for _, c in ipairs(conns) do
                            local fn = c.Function
                            table.insert(found, {Signal = name, Conn = c})
                            connLog.Add(("%s  ->  %s%s"):format(name, fn and ScriptOf(fn) or "(engine / C function)",
                                (c.Enabled == false) and "  [off]" or ""))
                        end
                    end
                end
            end
        end
        connStatus.Text = ("%d connections on %s"):format(#found, target.Name)
    end

    ui.Button(connSection, "List connections", 2, ListConnections)
    ui.Button(connSection, "Call them all (like the signal fired)", 3, function()
        for _, f in ipairs(found) do
            pcall(function() if f.Conn.Function then task.spawn(f.Conn.Function) else f.Conn:Fire() end end)
        end
        connStatus.Text = "Called " .. #found .. " connections."
    end)
    ui.Button(connSection, "Turn them all off", 4, function()
        for _, f in ipairs(found) do pcall(function() f.Conn:Disable() end) end
        connStatus.Text = "Turned off " .. #found .. " connections."
    end)
    ui.Button(connSection, "Turn them all back on", 5, function()
        for _, f in ipairs(found) do pcall(function() f.Conn:Enable() end) end
        connStatus.Text = "Turned on " .. #found .. " connections."
    end)

    -- Script dump -----------------------------------------------------------------------------
    local sdSection = ui.Section(list, "Script dump (target must be a script)", NextOrder(), "Tools.ScriptDump", false)
    local sdStatus = ui.Label(sdSection, "Target a LocalScript or ModuleScript (Explorer or a path), then dump it.", 1, {Faded = true, Height = 34})

    ui.Button(sdSection, "Dump the target script (code + live upvalues + constants)", 2, function()
        if not target or not target:IsA("LuaSourceContainer") then sdStatus.Text = "The target isn't a script." return end
        sdStatus.Text = "Dumping..."
        task.spawn(function()
            local out = {"Script: " .. Path(target) .. "  [" .. target.ClassName .. "]", ""}
            if type(getsenv) == "function" and target:IsA("LocalScript") then
                local ok, env = pcall(getsenv, target)
                if ok and env then
                    table.insert(out, "== Script environment (globals the script set) ==")
                    for k, v in pairs(env) do table.insert(out, "  " .. tostring(k) .. " = " .. Ser(v)) end
                    table.insert(out, "")
                end
            end
            if type(getgc) == "function" then
                table.insert(out, "== Live functions from this script ==")
                local want = target:GetFullName()
                local n = 0
                for _, fn in ipairs(getgc()) do
                    if type(fn) == "function" and (not iscclosure or not iscclosure(fn)) then
                        local ok, src = pcall(debug.info, fn, "s")
                        if ok and src == want then
                            n = n + 1
                            if n > 300 then break end
                            local name = select(2, pcall(debug.info, fn, "n")) or ""
                            local line = select(2, pcall(debug.info, fn, "l")) or "?"
                            table.insert(out, ("-- function %s (line %s)"):format(name ~= "" and name or "<anonymous>", tostring(line)))
                            if debug.getupvalues then
                                local okU, ups = pcall(debug.getupvalues, fn)
                                if okU then for i, v in pairs(ups) do table.insert(out, ("   upvalue %s = %s"):format(tostring(i), Ser(v))) end end
                            end
                            if debug.getconstants then
                                local okC, consts = pcall(debug.getconstants, fn)
                                if okC then
                                    local cs = {}
                                    for _, c in pairs(consts) do if type(c) == "string" or type(c) == "number" then table.insert(cs, Ser(c)) end end
                                    if #cs > 0 then table.insert(out, "   constants: " .. table.concat(cs, ", ")) end
                                end
                            end
                        end
                    end
                end
                table.insert(out, "")
            end
            if type(decompile) == "function" then
                local ok, code = pcall(decompile, target)
                table.insert(out, "== Decompiled ==")
                table.insert(out, ok and code or ("(failed: " .. tostring(code) .. ")"))
            end
            local p = WriteFile("Script " .. target.Name, table.concat(out, "\n"))
            sdStatus.Text = "Saved to " .. tostring(p)
        end)
    end)

    -- Remote spy ------------------------------------------------------------------------------
    local spySection = ui.Section(list, "Remote spy", NextOrder(), "Tools.Spy", false)
    local spyStatus = ui.Label(spySection, "", 1, {Faded = true})
    local spyLog = LogBox(spySection, 7, 150)
    local spyStart = os.clock()
    local spyCount = 0
    local ignore = {}
    local function ParseIgnore()
        ignore = {}
        for item in tostring(settings.SpyIgnore):gmatch("[^,]+") do
            ignore[(item:gsub("^%s+", ""):gsub("%s+$", ""))] = true
        end
    end
    ParseIgnore()

    local REMOTE_METHODS = {FireServer = true, InvokeServer = true, Fire = true, Invoke = true}
    table.insert(hooks, function(self, method, args, n)
        if not settings.SpyOn or not REMOTE_METHODS[method] or typeof(self) ~= "Instance" then return end
        if not (self:IsA("RemoteEvent") or self:IsA("RemoteFunction") or self:IsA("UnreliableRemoteEvent")
            or ((method == "Fire" or method == "Invoke") and (self:IsA("BindableEvent") or self:IsA("BindableFunction")))) then return end
        if ignore[self.Name] then return end
        spyCount = spyCount + 1
        local caller = CallerName()
        local tb = debug.traceback("", 2):gsub("\n%s*", " | "):sub(1, 300)
        local line = ("%7.2fs OUT %s:%s(%s)  <- %s"):format(os.clock() - spyStart, Path(self), method, SerArgs(args, n), caller)
        task.spawn(function()
            spyLog.Add(line)
            table.insert(spyLog.All(), "            trace:" .. tb)
            spyStatus.Text = spyCount .. " calls logged"
        end)
    end)

    local inConns = {}
    local function HookIncoming(remote)
        if inConns[remote] then return end
        if remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent") then
            inConns[remote] = remote.OnClientEvent:Connect(function(...)
                if not settings.SpyOn or not settings.SpyIncoming or ignore[remote.Name] then return end
                spyCount = spyCount + 1
                spyLog.Add(("%7.2fs IN  %s(%s)"):format(os.clock() - spyStart, Path(remote), SerArgs({...}, select("#", ...))))
            end)
        end
    end
    local function UpdateIncoming()
        if settings.SpyIncoming then
            for _, d in ipairs(game:GetDescendants()) do pcall(HookIncoming, d) end
        else
            for r, c in pairs(inConns) do c:Disconnect() inConns[r] = nil end
        end
    end
    local addConn = game.DescendantAdded:Connect(function(d)
        if settings.SpyIncoming then pcall(HookIncoming, d) end
    end)
    Dawn.AddCleanup(function()
        addConn:Disconnect()
        for _, c in pairs(inConns) do c:Disconnect() end
    end)

    ui.Toggle(spySection, "Spy on remotes (outgoing + the script that sent it)", settings, "SpyOn", 2, function(on)
        if on then spyStart = os.clock() end
        UpdateHook()
    end)
    ui.Toggle(spySection, "Also log incoming (server -> you)", settings, "SpyIncoming", 3, UpdateIncoming)
    local ignoreField = Field(spySection, "Ignore remotes by name (comma separated)", 4, settings.SpyIgnore)
    ignoreField.OnChanged:Connect(function(t) settings.SpyIgnore = tostring(t or "") Save() ParseIgnore() end)
    ui.Button(spySection, "Save spy log (with tracebacks)", 5, function()
        local p = WriteFile("Remote Spy", table.concat(spyLog.All(), "\n"))
        spyStatus.Text = "Saved to " .. tostring(p)
    end)
    ui.Button(spySection, "Clear", 6, function() spyLog.Clear() spyCount = 0 spyStatus.Text = "" end)
    if type(hookmetamethod) ~= "function" then spyStatus.Text = "Your executor can't hook, so only incoming works." end
    UpdateIncoming()

    -- Find what does X ------------------------------------------------------------------------
    local findSection = ui.Section(list, "Find what does X", NextOrder(), "Tools.Find", false)
    ui.Label(findSection, "Searches every loaded script's strings and numbers, live tables, and object names / attributes / tags.", 1, {Faded = true, Height = 34})
    local findField = Field(findSection, "Word or number, e.g. ShadowBanEvent, Health, 24.1", 2)
    local findStatus = ui.Label(findSection, "", 4, {Faded = true})
    local findLog = LogBox(findSection, 5, 150)

    ui.Button(findSection, "Search (saves the full list)", 3, function()
        local query = tostring(findField:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if query == "" then return end
        local qnum = tonumber(query)
        local lq = query:lower()
        findLog.Clear()
        findStatus.Text = "Searching..."
        task.spawn(function()
            local results = {}
            local function hit(s) table.insert(results, s) if #results <= 9 then findLog.Add(s) end end
            local function match(v)
                if type(v) == "string" then return v:lower():find(lq, 1, true) ~= nil end
                if type(v) == "number" and qnum then return v == qnum end
                return false
            end
            if type(getgc) == "function" then
                local perScript = {}
                for i, obj in ipairs(getgc(true)) do
                    if i % 4000 == 0 then task.wait() end
                    if type(obj) == "function" and debug.getconstants and (not iscclosure or not iscclosure(obj)) then
                        local ok, consts = pcall(debug.getconstants, obj)
                        if ok then
                            for _, c in pairs(consts) do
                                if match(c) then
                                    local src = ScriptOf(obj)
                                    local name = select(2, pcall(debug.info, obj, "n")) or ""
                                    local key = src .. "|" .. tostring(name)
                                    if not perScript[key] then
                                        perScript[key] = true
                                        hit(("CODE   %s  in function %s"):format(src, name ~= "" and name or "<anonymous>"))
                                    end
                                    break
                                end
                            end
                        end
                    elseif type(obj) == "table" then
                        local ok = pcall(function()
                            for k, v in pairs(obj) do
                                if match(k) or match(v) then
                                    hit(("TABLE  key %s = %s   (table %s)"):format(Ser(k), Ser(v), tostring(obj)))
                                    break
                                end
                            end
                        end)
                    end
                end
            end
            for i, d in ipairs(game:GetDescendants()) do
                if i % 5000 == 0 then task.wait() end
                local ok = pcall(function()
                    if d.Name:lower():find(lq, 1, true) then hit("OBJECT " .. Path(d) .. " [" .. d.ClassName .. "]") end
                    for k, v in pairs(d:GetAttributes()) do
                        if match(k) or match(v) then hit(("ATTR   %s @%s = %s"):format(Path(d), k, Ser(v))) end
                    end
                end)
            end
            local okT, allTags = pcall(function() return game:GetService("CollectionService"):GetAllTags() end)
            for _, tag in ipairs(okT and allTags or {}) do
                if tag:lower():find(lq, 1, true) then hit("TAG    " .. tag) end
            end
            local p = WriteFile("Find " .. query:sub(1, 20):gsub("[^%w ]", ""), "Search: " .. query .. "\n\n" .. table.concat(results, "\n"))
            findStatus.Text = ("%d results, saved to %s"):format(#results, tostring(p))
        end)
    end)

    -- Anti-cheat scan -------------------------------------------------------------------------
    local acSection = ui.Section(list, "Anti-cheat scan", NextOrder(), "Tools.AntiCheat", false)
    ui.Label(acSection, "Flags scripts that kick, report, or check things exploits change. Higher score = more suspicious.", 1, {Faded = true, Height = 34})
    local acStatus = ui.Label(acSection, "", 3, {Faded = true})
    local acLog = LogBox(acSection, 4, 150)

    local SIGNS = {
        Kick = 5, kick = 5, Ban = 4, ban = 3, AutoReport = 6, ShadowBan = 6, Report = 2, Exploit = 4, exploit = 4,
        Exploiter = 5, Cheat = 4, cheat = 4, Flag = 2, Detect = 3, detected = 3, Violation = 4, Punish = 4,
        WalkSpeed = 2, JumpPower = 2, JumpHeight = 1, BodyPosition = 3, BodyVelocity = 3, BodyGyro = 3, Torque = 3,
        LinearVelocity = 2, AlignPosition = 2, SetStateEnabled = 3, GetStateEnabled = 3, HipHeight = 2, Gravity = 1,
        getnamecallmethod = 5, hookmetamethod = 5, hookfunction = 5, getgc = 4, getconnections = 4, checkcaller = 5,
        newcclosure = 4, Drawing = 3, syn = 3, identifyexecutor = 5, getexecutorname = 5, KRNL_LOADED = 5,
        CoreGui = 2, gethui = 4, DescendantAdded = 1, Heartbeat = 1, ["__namecall"] = 6, ["__index"] = 2,
        GetFocusedTextBox = 1, LogService = 3, MessageOut = 3, ScriptContext = 3, Error = 1,
    }

    local function ScanText()
        if type(getgc) ~= "function" or not debug.getconstants then return "(your executor can't read script constants)", 0 end
        do
            local scores = {} -- [script] = {Score, Hits = {sign = true}}
            for i, fn in ipairs(getgc()) do
                if i % 4000 == 0 then task.wait() end
                if type(fn) == "function" and (not iscclosure or not iscclosure(fn)) then
                    local ok, consts = pcall(debug.getconstants, fn)
                    if ok then
                        local src
                        for _, c in pairs(consts) do
                            if type(c) == "string" and SIGNS[c] then
                                src = src or ScriptOf(fn)
                                local s = scores[src]
                                if not s then s = {Score = 0, Hits = {}} scores[src] = s end
                                if not s.Hits[c] then s.Hits[c] = true s.Score = s.Score + SIGNS[c] end
                            end
                        end
                    end
                end
            end
            local ranked = {}
            for src, s in pairs(scores) do
                if s.Score >= 5 and not src:find("CoreGui", 1, true) and not src:find("CorePackages", 1, true)
                    and src:sub(1, 5) ~= "Dawn/" then
                    local hits = {}
                    for h in pairs(s.Hits) do table.insert(hits, h) end
                    table.sort(hits)
                    table.insert(ranked, {Src = src, Score = s.Score, Hits = hits})
                end
            end
            table.sort(ranked, function(a, b) return a.Score > b.Score end)
            local out = {}
            for _, r in ipairs(ranked) do
                table.insert(out, ("%3d  %s   [%s]"):format(r.Score, r.Src, table.concat(r.Hits, ", ")))
            end
            return table.concat(out, "\n"), #ranked
        end
    end

    ui.Button(acSection, "Scan (saves the full report)", 2, function()
        acStatus.Text = "Scanning..."
        acLog.Clear()
        task.spawn(function()
            local text, n = ScanText()
            local i = 0
            for line in text:gmatch("[^\n]+") do i = i + 1 if i > 9 then break end acLog.Add(line) end
            local p = WriteFile("AntiCheat Scan", text)
            acStatus.Text = ("%d suspicious scripts, saved to %s"):format(n, tostring(p))
        end)
    end)

    -- Kick catcher ----------------------------------------------------------------------------
    local kcSection = ui.Section(list, "Kick catcher", NextOrder(), "Tools.Kick", false)
    ui.Label(kcSection, "Blocks kicks from the game's own scripts and tells you why + which script. The server can still kick you, and some games treat a blocked kick as proof, so only use it while researching.", 1, {Faded = true, Height = 46})
    local kcLog = LogBox(kcSection, 4, 90)
    table.insert(hooks, function(self, method, args)
        if settings.KickCatch and (method == "Kick" or method == "kick") and self == LocalPlayer then
            local reason = tostring(args[1])
            local caller = CallerName()
            local tb = debug.traceback("", 2):gsub("\n%s*", " | "):sub(1, 300)
            task.spawn(function()
                kcLog.Add(os.date("%H:%M:%S") .. "  \"" .. reason .. "\"  <- " .. caller)
                table.insert(kcLog.All(), "    trace:" .. tb)
                Notify("Kick blocked", "\"" .. reason .. "\" from " .. caller)
            end)
            return true
        end
    end)
    ui.Toggle(kcSection, "Catch kicks", settings, "KickCatch", 2, function() UpdateHook() end)
    -- Saved as on from last time: hook again now. Off by default, so nothing is hooked on join.
    UpdateHook()
    ui.Button(kcSection, "Save kick log", 3, function()
        local p = WriteFile("Kicks", table.concat(kcLog.All(), "\n"))
        Notify("Kick log", "Saved to " .. tostring(p))
    end)
    if notifier then pcall(notifier.BuildSettings, kcSection, 5) end

    -- Input logger ----------------------------------------------------------------------------
    local inSection = ui.Section(list, "Input logger", NextOrder(), "Tools.Input", false)
    local inStatus = ui.Label(inSection, "", 1, {Faded = true})
    local inLog = LogBox(inSection, 5, 150)

    local function BindsText()
        local out = {"== ContextActionService binds =="}
        local ok, binds = pcall(function() return ContextActionService:GetAllBoundActionInfo() end)
        if ok then
            for name, info in pairs(binds) do
                local keys = {}
                for _, k in ipairs(info.inputTypes or {}) do table.insert(keys, (tostring(k):gsub("Enum%.%a+%.", ""))) end
                table.insert(out, ("%s  keys: %s  priority: %s"):format(name, table.concat(keys, ", "), tostring(info.priorityLevel)))
            end
        end
        table.insert(out, "")
        table.insert(out, "== UserInputService listeners (game scripts) ==")
        if type(getconnections) == "function" then
            for _, sig in ipairs({"InputBegan", "InputEnded", "InputChanged"}) do
                local okC, conns = pcall(getconnections, UserInputService[sig])
                if okC then
                    local isExec = isexecutorclosure or is_synapse_function or isourclosure
                    for _, c in ipairs(conns) do
                        local fn = c.Function
                        if fn and not (isExec and select(2, pcall(isExec, fn)) == true) then
                            table.insert(out, sig .. "  ->  " .. ScriptOf(fn))
                        end
                    end
                end
            end
        end
        return table.concat(out, "\n"), out
    end

    ui.Button(inSection, "List the game's key binds (saves them)", 2, function()
        local text, out = BindsText()
        inLog.Clear()
        for i = 1, math.min(9, #out) do inLog.Add(out[i]) end
        local p = WriteFile("Input Binds", text)
        inStatus.Text = "Saved to " .. tostring(p)
    end)

    local keyConns = {}
    local function UpdateInputLog()
        for _, c in ipairs(keyConns) do c:Disconnect() end
        keyConns = {}
        if not settings.InputLog then return end
        local t0 = os.clock()
        table.insert(keyConns, UserInputService.InputBegan:Connect(function(input, processed)
            if input.UserInputType == Enum.UserInputType.MouseMovement then return end
            local key = input.KeyCode ~= Enum.KeyCode.Unknown and input.KeyCode.Name or input.UserInputType.Name
            local box = UserInputService:GetFocusedTextBox()
            inLog.Add(("%6.2fs DOWN %s%s%s"):format(os.clock() - t0, key, processed and "  (taken by the game/UI)" or "",
                box and ("  typing in " .. box.Name) or ""))
        end))
        table.insert(keyConns, UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement then return end
            local key = input.KeyCode ~= Enum.KeyCode.Unknown and input.KeyCode.Name or input.UserInputType.Name
            inLog.Add(("%6.2fs UP   %s"):format(os.clock() - t0, key))
        end))
    end
    ui.Toggle(inSection, "Live key log", settings, "InputLog", 3, UpdateInputLog)
    ui.Button(inSection, "Save key log", 4, function()
        local p = WriteFile("Input Log", table.concat(inLog.All(), "\n"))
        inStatus.Text = "Saved to " .. tostring(p)
    end)
    UpdateInputLog()
    Dawn.AddCleanup(function() for _, c in ipairs(keyConns) do c:Disconnect() end end)

    -- Dump All ------------------------------------------------------------------------------
    -- One file with a heading per part, instead of a file per button.
    ui.Defaults(settings, {AllRecord = true, AllCode = true})
    local allSection = ui.Section(list, "Dump All (everything into one file)", 0, "Tools.DumpAll", true)
    local allStatus = ui.Label(allSection, "Game dump, recording (uses the Record length), client code, anti-cheat scan, key binds, and every log from the tools below.", 1, {Faded = true, Height = 46})
    ui.Toggle(allSection, "Include a recording", settings, "AllRecord", 2, Save)
    ui.Toggle(allSection, "Include client code (slow in big games)", settings, "AllCode", 3, Save)
    local allBusy = false
    ui.Button(allSection, "Dump All", 4, function()
        if allBusy then return end
        allBusy = true
        task.spawn(function()
            local parts = {}
            local function Part(title, fn)
                allStatus.Text = title .. "..."
                local ok, text = pcall(fn)
                table.insert(parts, {Title = title, Text = ok and tostring(text or "") or ("(failed: " .. tostring(text) .. ")")})
            end
            local function Log(title, box)
                local all = box.All()
                table.insert(parts, {Title = title, Text = #all > 0 and table.concat(all, "\n") or "(empty)"})
            end
            Part("Game dump", function() return tools.DumpText() end)
            if settings.AllRecord then
                Part("Recording", function()
                    return tools.RecordText(function(msg) allStatus.Text = "Recording: " .. tostring(msg) end)
                end)
            end
            Part("Anti-cheat scan", function() return (ScanText()) end)
            Part("Key binds", function() return (BindsText()) end)
            Log("Remote spy log", spyLog)
            Log("Watch log" .. (target and (" (" .. Path(target) .. ")") or ""), watchLog)
            Log("Kick log", kcLog)
            Log("Input log", inLog)
            if settings.AllCode then
                Part("Client code", function()
                    return (tools.ClientCodeText(function(msg) allStatus.Text = msg end))
                end)
            end
            local name = tools.GameName and tools.GameName() or ""
            local out = {"Dawn's Scripthub - Dump All", "Game: " .. name .. "   PlaceId " .. game.PlaceId .. "   GameId " .. game.GameId,
                "Time: " .. os.date("%Y-%m-%d %H:%M:%S"), "", "Contents:"}
            for i, part in ipairs(parts) do table.insert(out, ("  %d. %s"):format(i, part.Title)) end
            for i, part in ipairs(parts) do
                table.insert(out, "")
                table.insert(out, ("#################### %d. %s ####################"):format(i, part.Title))
                table.insert(out, "")
                table.insert(out, part.Text)
            end
            local p = WriteFile("Dump All", table.concat(out, "\n"))
            allStatus.Text = "Saved to " .. tostring(p)
            Notify("Dump All", "Saved to " .. tostring(p))
            allBusy = false
        end)
    end)

    return {SetTarget = SetTarget, GetTarget = function() return target end}
end
