-- Dawn's Scriptbase
-- Universal/keyremap.lua
-- Universal > Main > Game key remap (saved per game).
--
-- A rule says: when you press <From>, the game sees <To> instead, or nothing at all.
-- Only the game's scripts are affected:
--   * Dawn's own keybinds and the menu are executor code, so they're never touched.
--   * While you're typing in any text box (chat, in-game fields) every key goes through
--     exactly as normal, and text boxes themselves never see remapped keys.
--
-- How it works:
--   UserInputService.InputBegan/Ended/Changed: each game connection is swapped for one that
--     passes a remapped copy of the input (or drops it). Rescanned every 2s for new ones.
--   UserInputService:IsKeyDown: answers for the remapped keys.
--   ContextActionService: new binds get the remapped keys; blocked keys are sunk for binds
--     that already exist.

local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local SIGNALS = {"InputBegan", "InputEnded", "InputChanged"}
local SINK_ACTION = "DawnsKeyRemapSink"

return function(Dawn, parent, order)
    local ui = Dawn.UI
    local settings = Dawn.GameConfig.Section("KeyRemap")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {Enabled = true})
    if type(settings.Rules) ~= "table" then settings.Rules = {} end

    local alive = true
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Key remap] " .. msg) end

    -- rules -----------------------------------------------------------------------------------
    local map = {}      -- [Enum.KeyCode From] = Enum.KeyCode To | false (blocked)
    local reverse = {}  -- [Enum.KeyCode To] = {From, ...}

    local function Rebuild()
        map, reverse = {}, {}
        for _, rule in ipairs(settings.Rules) do
            local from = Enum.KeyCode[rule.From]
            if from then
                local to = rule.To ~= "None" and Enum.KeyCode[rule.To] or false
                map[from] = to
                if to then
                    reverse[to] = reverse[to] or {}
                    table.insert(reverse[to], from)
                end
            end
        end
    end
    Rebuild()

    local function Active() return alive and settings.Enabled and next(map) ~= nil end
    local function Typing() return UserInputService:GetFocusedTextBox() ~= nil end

    -- Returns the input the game should see: the real one, a remapped copy, or nil (dropped).
    local function Translate(input)
        if not Active() or Typing() then return input end
        local ok, key = pcall(function() return input.KeyCode end)
        if not ok or key == nil or key == Enum.KeyCode.Unknown then return input end
        local to = map[key]
        if to == nil then return input end
        if to == false then return nil end
        return setmetatable({}, {
            __index = function(_, k)
                if k == "KeyCode" then return to end
                local v = input[k]
                if type(v) == "function" then
                    return function(_, ...) return v(input, ...) end
                end
                return v
            end,
            __tostring = function() return tostring(to) end,
        })
    end

    -- Is this a function the game wrote (not executor code like Dawn's)?
    local isExec = isexecutorclosure or is_synapse_function or isourclosure or checkclosure
    -- Game scripts' functions report their script's path as their source; executor code
    -- (Dawn included) doesn't. Both checks have to agree before a connection is touched.
    local GAME_ROOTS = {"Players.", "ReplicatedFirst", "ReplicatedStorage", "StarterPlayer", "StarterGui", "Workspace", "Chat"}
    local function FromGameScript(fn)
        local ok, src = pcall(debug.info, fn, "s")
        if not ok or type(src) ~= "string" then return false end
        for _, root in ipairs(GAME_ROOTS) do
            if src:sub(1, #root) == root then return true end
        end
        return false
    end

    local function IsGame(fn)
        if type(fn) ~= "function" then return false end
        if not FromGameScript(fn) then return false end
        if isExec then
            local ok, res = pcall(isExec, fn)
            return ok and not res
        end
        return false
    end

    -- UserInputService signals ----------------------------------------------------------------
    local wrapped = {} -- [original connection] = our replacement connection
    local wrapFns = setmetatable({}, {__mode = "k"}) -- our replacement functions

    local function Scan()
        if type(getconnections) ~= "function" or not isExec then return end
        for _, name in ipairs(SIGNALS) do
            local signal = UserInputService[name]
            local ok, conns = pcall(getconnections, signal)
            if ok then
                for _, c in ipairs(conns) do
                    if not wrapped[c] then
                        local fn = c.Function
                        if fn and not wrapFns[fn] and IsGame(fn) then
                            pcall(function() c:Disable() end)
                            local replacement = function(input, processed, ...)
                                local seen = Translate(input)
                                if seen ~= nil then return fn(seen, processed, ...) end
                            end
                            wrapFns[replacement] = true
                            wrapped[c] = signal:Connect(replacement)
                        end
                    end
                end
            end
        end
    end

    local function Unwrap()
        for c, mine in pairs(wrapped) do
            pcall(function() mine:Disconnect() end)
            pcall(function() c:Enable() end)
        end
        wrapped = {}
    end

    -- IsKeyDown + ContextActionService binds (one namecall hook) ------------------------------
    local function WrapHandler(handler)
        return function(action, state, input, ...)
            local seen = Translate(input)
            if seen == nil then return Enum.ContextActionResult.Pass end
            return handler(action, state, seen, ...)
        end
    end

    local function RemapKeys(...)
        -- keep non-keys (mouse/gamepad enums) as they are; swap keys by the rules
        local out, seen = {}, {}
        local function add(k) if not seen[k] then seen[k] = true table.insert(out, k) end end
        for _, k in ipairs({...}) do
            if typeof(k) == "EnumItem" and k.EnumType == Enum.KeyCode then
                if map[k] == nil then add(k) end -- a key with its own rule no longer triggers itself
                for _, from in ipairs(reverse[k] or {}) do add(from) end
            else
                add(k)
            end
        end
        return out
    end

    -- Only hooked while there are rules and remapping is on (Linglox-style games bait for
    -- namecall hooks and kick right away).
    local old, hooked = nil, false
    local function SetHook(want)
        if type(hookmetamethod) ~= "function" then return end
        if want and not hooked then
        hooked = true
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if not checkcaller() and Active() then
                local m = getnamecallmethod()
                if self == UserInputService and m == "IsKeyDown" and not Typing() then
                    local key = ...
                    if typeof(key) == "EnumItem" then
                        if reverse[key] then
                            for _, from in ipairs(reverse[key]) do
                                if old(self, from) then return true end
                            end
                        end
                        if map[key] ~= nil then return false end
                    end
                elseif self == ContextActionService and (m == "BindAction" or m == "BindActionAtPriority") then
                    local args = {...}
                    if m == "BindAction" then
                        local name, fn, touch = args[1], args[2], args[3]
                        if type(fn) == "function" then
                            return old(self, name, WrapHandler(fn), touch, unpack(RemapKeys(select(4, ...))))
                        end
                    else
                        local name, fn, touch, prio = args[1], args[2], args[3], args[4]
                        if type(fn) == "function" then
                            return old(self, name, WrapHandler(fn), touch, prio, unpack(RemapKeys(select(5, ...))))
                        end
                    end
                end
            end
            return old(self, ...)
        end))
        elseif not want and hooked and old then
            hooked = false
            pcall(hookmetamethod, game, "__namecall", old)
        end
    end

    -- Binds that already existed: blocked keys get sunk above them.
    local function UpdateSink()
        pcall(function() ContextActionService:UnbindAction(SINK_ACTION) end)
        if not Active() then return end
        local blocked = {}
        for from, to in pairs(map) do
            if to == false then table.insert(blocked, from) end
        end
        if #blocked > 0 then
            ContextActionService:BindActionAtPriority(SINK_ACTION, function()
                if Typing() then return Enum.ContextActionResult.Pass end
                return Enum.ContextActionResult.Sink
            end, false, 100000, unpack(blocked))
        end
    end

    local function Apply()
        Rebuild()
        SetHook(Active())
        if Active() then Scan() else Unwrap() end
        UpdateSink()
    end

    task.spawn(function()
        while alive do
            if Active() then pcall(Scan) end
            task.wait(2)
        end
    end)

    -- UI ----------------------------------------------------------------------------------------
    local section = ui.Section(parent, "Game key remap (this game)", order, "Universal.KeyRemap", false)
    ui.Toggle(section, "Remap keys for the game", settings, "Enabled", 1, Apply)
    ui.Label(section, "Your menu keybinds and typing (chat, text boxes) always work normally.", 2, {Faded = true, Height = 30})
    if not isExec or type(getconnections) ~= "function" then
        ui.Label(section, "This executor can't tell game code from Dawn's, so only blocking and IsKeyDown work here.", 3, {Faded = true, Height = 30})
    end

    local status = ui.Label(section, "", 4, {Faded = true})
    local rows = Instance.new("Frame")
    rows.BackgroundTransparency = 1
    rows.Size = UDim2.new(1, 0, 0, 0)
    rows.AutomaticSize = Enum.AutomaticSize.Y
    rows.LayoutOrder = 6
    rows.Parent = section
    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout.Parent = rows

    local function DrawRules()
        for _, child in ipairs(rows:GetChildren()) do
            if not child:IsA("UIListLayout") then child:Destroy() end
        end
        for i, rule in ipairs(settings.Rules) do
            local row = Instance.new("Frame")
            row.BackgroundTransparency = 1
            row.Size = UDim2.new(1, 0, 0, 32)
            row.LayoutOrder = i
            row.Parent = rows
            local text = rule.To == "None"
                and ("%s  →  blocked"):format(rule.From)
                or ("%s  →  game sees %s"):format(rule.From, rule.To)
            local label = ui.Label(row, text, 0)
            label.Size = UDim2.new(1, -100, 1, 0)
            local remove = ui.Button(row, "Remove", 1, function()
                table.remove(settings.Rules, i)
                Save()
                Apply()
                DrawRules()
            end, 90)
            local inst = remove.GetInstance and remove:GetInstance() or remove
            pcall(function()
                inst.AnchorPoint = Vector2.new(1, 0)
                inst.Position = UDim2.fromScale(1, 0)
            end)
        end
        status.Text = #settings.Rules == 0 and "No rules yet." or (#settings.Rules .. " rule(s).")
    end

    -- Add a rule: press the key you'll press, then the key the game should see (Backspace = block).
    local capturing = false
    local function NextKey()
        while true do
            local input = UserInputService.InputBegan:Wait()
            if not Typing() and input.UserInputType == Enum.UserInputType.Keyboard then
                return input.KeyCode
            end
        end
    end

    ui.Button(section, "Add rule", 5, function()
        if capturing then return end
        capturing = true
        task.spawn(function()
            status.Text = "Press the key you'll press... (Escape cancels)"
            task.wait(0.15)
            local from = NextKey()
            if from == Enum.KeyCode.Escape then capturing = false DrawRules() return end
            status.Text = ("%s: now press the key the game should see, or Backspace to block it"):format(from.Name)
            local to = NextKey()
            if to == Enum.KeyCode.Escape then capturing = false DrawRules() return end
            for i = #settings.Rules, 1, -1 do
                if settings.Rules[i].From == from.Name then table.remove(settings.Rules, i) end
            end
            table.insert(settings.Rules, {From = from.Name, To = to == Enum.KeyCode.Backspace and "None" or to.Name})
            Save()
            Apply()
            DrawRules()
            capturing = false
        end)
    end)

    DrawRules()
    Apply()

    return {
        Destroy = function()
            alive = false
            SetHook(false)
            Unwrap()
            pcall(function() ContextActionService:UnbindAction(SINK_ACTION) end)
        end,
    }
end
