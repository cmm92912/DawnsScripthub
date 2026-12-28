-- Dawn's Scriptbase
-- Games/Generic Roleplay/gui.lua   ([UPD] generic roleplay gaem.)
--
-- Anti-cheat (client side): PlayerScripts.gb and Controllers.Character.{99D54EE2...} watch your
-- character and send ShadowBanEvent:FireServer("AutoReport", {shouldBan = true, ...}), then call
-- LocalPlayer:Kick("WS"/"JS"/"BP"/"TQ"/"DS") 5-30s later. Triggers: WalkSpeed >= 24.1,
-- JumpPower > 50, BodyPosition P >= 100000, a Torque, or the Dead state disabled.
-- The guard drops those reports and any Kick the game's own scripts call on you.
--
-- Trees: Workspace.Trees.<Type>_<n> parts (invisible hitboxes) with attributes
--   TreeType = Normal | Money | Fruit | IS_WINTER (IS_WINTER = the winter presents, "Chop with an axe")
--   Health / MaxHealth, Reward, RewardType.
-- Chopping is the Axe tool's normal swing (the server decides the hit). The client only adds a
-- 0.5s lock (ClickToolController sets tool.Enabled = false). Fast chop keeps the tool enabled and
-- swings for you; the server may still have its own limit per swing.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("GenericRP")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {
        Guard = true, BlockKick = true,
        FastChop = false, AutoSwing = false, SwingRate = 8, SwingRange = 12,
        EspPresent = true, EspFruit = true, EspMoney = false, EspNormal = false,
        EspLabels = true, EspRange = 1000,
    })

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "GenericRPMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[generic roleplay] " .. msg) end
    local alive = true
    tab:Add(function() alive = false end)

    local function Root()
        local c = LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart")
    end

    -- Anti-report guard ---------------------------------------------------------------------
    local blocked = 0
    local guardStatus
    local BLOCK_KINDS = {AutoReport = true, JoinExploiter = true}

    local function Note(what)
        blocked = blocked + 1
        log("Event", "Blocked " .. what)
        if guardStatus then guardStatus.Text = ("Blocked so far: %d (last: %s)"):format(blocked, what) end
    end

    if type(hookmetamethod) == "function" then
        local old
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if alive and not checkcaller() then
                local m = getnamecallmethod()
                if m == "FireServer" and settings.Guard and typeof(self) == "Instance" and self.Name == "ShadowBanEvent" then
                    local kind = ...
                    if BLOCK_KINDS[kind] then
                        task.spawn(Note, "ShadowBanEvent " .. tostring(kind))
                        return nil
                    end
                elseif (m == "Kick" or m == "kick") and settings.BlockKick and self == LocalPlayer then
                    local reason = select(1, ...)
                    task.spawn(Note, "Kick(" .. tostring(reason) .. ")")
                    return nil
                end
            end
            return old(self, ...)
        end))
    else
        log("Warn", "This executor has no hookmetamethod, so the anti-report guard can't run")
    end

    -- Tree ESP -------------------------------------------------------------------------------
    local KINDS = {
        IS_WINTER = {Key = "EspPresent", Name = "Present", Color = Color3.fromRGB(255, 70, 90)},
        Fruit = {Key = "EspFruit", Name = "Fruit tree", Color = Color3.fromRGB(255, 170, 40)},
        Money = {Key = "EspMoney", Name = "Money tree", Color = Color3.fromRGB(90, 255, 120)},
        Normal = {Key = "EspNormal", Name = "Tree", Color = Color3.fromRGB(160, 120, 80)},
    }

    local gui = Instance.new("ScreenGui")
    gui.Name = "DawnsGenericRPEsp"
    gui.ResetOnSpawn = false
    gui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() gui:Destroy() end)

    local marks = {}
    local function Unmark(p)
        local m = marks[p]
        if m then m.Box:Destroy() m.Bill:Destroy() marks[p] = nil end
    end

    local function Mark(p, kind, dist)
        local m = marks[p]
        if not m then
            local box = Instance.new("BoxHandleAdornment")
            box.Adornee = p
            box.AlwaysOnTop = true
            box.ZIndex = 2
            box.Transparency = 0.6
            box.Parent = gui
            local bill = Instance.new("BillboardGui")
            bill.Adornee = p
            bill.AlwaysOnTop = true
            bill.Size = UDim2.fromOffset(140, 30)
            bill.Parent = gui
            local t = Instance.new("TextLabel")
            t.BackgroundTransparency = 1
            t.Size = UDim2.fromScale(1, 1)
            t.Font = Enum.Font.GothamBold
            t.TextSize = 12
            t.TextStrokeTransparency = 0.3
            t.Parent = bill
            m = {Box = box, Bill = bill, Text = t}
            marks[p] = m
        end
        m.Box.Size = p.Size
        m.Box.Color3 = kind.Color
        m.Bill.StudsOffset = Vector3.new(0, p.Size.Y / 2 + 1.5, 0)
        m.Bill.Enabled = settings.EspLabels
        m.Text.TextColor3 = kind.Color
        local hp, max = p:GetAttribute("Health"), p:GetAttribute("MaxHealth")
        local reward, rtype = p:GetAttribute("Reward"), p:GetAttribute("RewardType")
        m.Text.Text = ("%s%s\n%s%dm"):format(
            kind.Name,
            reward and (" ($" .. tostring(reward) .. (rtype and rtype ~= "Money" and (" " .. rtype) or "") .. ")") or "",
            (hp and max) and ("%d/%d hp  "):format(hp, max) or "",
            dist)
    end

    local function TreeFolder() return Workspace:FindFirstChild("Trees") end

    local acc = 0
    local espLoop = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.4 then return end
        acc = 0
        local keep = {}
        local root = Root()
        local folder = TreeFolder()
        if folder and root then
            for _, p in ipairs(folder:GetChildren()) do
                if p:IsA("BasePart") then
                    local kind = KINDS[p:GetAttribute("TreeType")]
                    local hp = p:GetAttribute("Health")
                    if kind and settings[kind.Key] and not (type(hp) == "number" and hp <= 0) then
                        local d = (p.Position - root.Position).Magnitude
                        if d <= settings.EspRange then
                            keep[p] = true
                            Mark(p, kind, math.floor(d))
                        end
                    end
                end
            end
        end
        for p in pairs(marks) do
            if not keep[p] or not p.Parent then Unmark(p) end
        end
    end)
    tab:Add(function() espLoop:Disconnect() for p in pairs(marks) do Unmark(p) end end)

    -- Fast chop / harvest ------------------------------------------------------------------
    -- Works for every click tool (Axe, Sickle for rice, Hammer, FishingNet).
    local function HeldTool()
        local c = LocalPlayer.Character
        return c and c:FindFirstChildOfClass("Tool")
    end

    local TOOL_TARGETS = {
        Axe = function(root)
            local folder = TreeFolder()
            if not folder then return false end
            for _, p in ipairs(folder:GetChildren()) do
                local hp = p:GetAttribute("Health")
                if p:IsA("BasePart") and not (type(hp) == "number" and hp <= 0)
                    and (p.Position - root.Position).Magnitude <= settings.SwingRange + p.Size.Magnitude / 2 then
                    return true
                end
            end
            return false
        end,
        Sickle = function(root)
            for _, tag in ipairs({"Rice", "GroundRice"}) do
                for _, r in ipairs(CollectionService:GetTagged(tag)) do
                    local pos = r:IsA("BasePart") and r.Position or (r:IsA("Model") and r:GetPivot().Position)
                    if pos and (pos - root.Position).Magnitude <= settings.SwingRange then return true end
                end
            end
            return false
        end,
    }

    local function ToolKind(tool)
        for kind in pairs(TOOL_TARGETS) do
            if CollectionService:HasTag(tool, kind) or tool.Name:find(kind) then return kind end
        end
        return nil
    end

    task.spawn(function()
        while alive do
            task.wait(1 / math.max(1, settings.SwingRate))
            local tool = HeldTool()
            if tool then
                if settings.FastChop and not tool.Enabled then
                    tool.Enabled = true -- undo the game's 0.5s click lock
                end
                if settings.AutoSwing then
                    local root = Root()
                    local kind = ToolKind(tool)
                    if root and kind and TOOL_TARGETS[kind](root) then
                        if settings.FastChop then tool.Enabled = true end
                        pcall(tool.Activate, tool)
                    end
                end
            end
        end
    end)

    -- UI ---------------------------------------------------------------------------------------
    local guard = ui.Section(list, "Anti-report", 1, "GenericRP.Guard", true)
    ui.Toggle(guard, "Block auto-ban reports (AutoReport / JoinExploiter)", settings, "Guard", 1, Save)
    ui.Toggle(guard, "Block kicks from the game's scripts", settings, "BlockKick", 2, Save)
    ui.Label(guard, "This stops the game's own detector on your side. Server checks can still catch you, so keep speed and jump reasonable.", 3, {Faded = true, Height = 44})
    guardStatus = ui.Label(guard, "Blocked so far: 0", 4, {Faded = true})

    local chop = ui.Section(list, "Chopping & harvesting", 2, "GenericRP.Chop", true)
    ui.Toggle(chop, "Fast chop (removes the swing cooldown on axe / sickle / any tool)", settings, "FastChop", 1, Save)
    ui.Toggle(chop, "Auto swing (swings for you when a tree or rice is in reach)", settings, "AutoSwing", 2, Save)
    ui.Slider(chop, "Swings per second", settings, "SwingRate", 3, {Min = 1, Max = 30}, Save)
    ui.Slider(chop, "Auto swing reach (studs)", settings, "SwingRange", 4, {Min = 4, Max = 30}, Save)
    ui.Label(chop, "Hold the axe (or sickle for rice). If the server limits swings, faster than its limit won't do more damage.", 5, {Faded = true, Height = 30})

    local esp = ui.Section(list, "ESP", 3, "GenericRP.Esp", true)
    ui.Toggle(esp, "Presents (winter trees)", settings, "EspPresent", 1, Save)
    ui.Toggle(esp, "Fruit trees", settings, "EspFruit", 2, Save)
    ui.Toggle(esp, "Money trees", settings, "EspMoney", 3, Save)
    ui.Toggle(esp, "Normal trees", settings, "EspNormal", 4, Save)
    ui.Toggle(esp, "Show labels (reward, health, distance)", settings, "EspLabels", 5, Save)
    ui.Slider(esp, "ESP range (studs)", settings, "EspRange", 6, {Min = 50, Max = 3000, Step = 50}, Save)
end
