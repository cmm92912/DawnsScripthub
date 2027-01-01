-- Dawn's Scriptbase
-- Games/Obby Thingamasilly/gui.lua   (obby with a thingamasilly at the end!!)
--
-- PlaceId 99497171199324 / GameId 8413523250.
--
-- How the game works (from the dump):
--   * workspace.Stages is a folder of numbered stage Models ("-1", "-2", ... counting up toward 0
--     and beyond). Each has a "Start" SpawnLocation. ReplicatedStorage.PlayerAt (IntValue, set by
--     the SERVER) is the stage you're credited at, and respawning drops you at Stages[PlayerAt].Start.
--   * You ADVANCE by touching a "Beacon.Hitbox" the server spawns for your current stage; that touch
--     is what tells the server to bump PlayerAt. So progress is server-authoritative.
--   * workspace.toendpart is the finish marker. workspace.thingamasilly is the green chaser entity.
--
-- ANTI-CHEAT (important): the game runs a heartbeat (HiExploiter:InvokeServer every 2s) and can fire
-- L4WLE55NE55 at the client to force a self-kick. So this tab does NOTHING server-side and sends no
-- remotes. Everything here is a pure-client PivotTo (the same move the game does to you on respawn)
-- plus a read-only distance readout. Teleporting your position does not touch a beacon, so it will NOT
-- credit skipped stages -- it just moves your body. Use it to get unstuck, scout ahead, or see the end.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

local function root()
    local char = LocalPlayer.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart), char
end

local function Teleport(cframe)
    local _, char = root()
    if not (char and cframe) then return false end
    pcall(function() char:PivotTo(cframe + Vector3.new(0, 3, 0)) end)
    return true
end

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("ObbyThingamasilly")
    ui.Defaults(settings, {JumpSize = "1"})

    local alive = true
    tab:Add(function() alive = false end)

    local function Stages()
        return Workspace:FindFirstChild("Stages")
    end

    local function CurrentStage()
        local at = ReplicatedStorage:FindFirstChild("PlayerAt")
        return at and tonumber(at.Value)
    end

    local function StageStart(n)
        local folder = Stages()
        local model = folder and folder:FindFirstChild(tostring(n))
        return model and model:FindFirstChild("Start")
    end

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "ObbyMain")

    -- ===== Teleports =====
    local tp = ui.Section(list, "Teleport", 1, "Obby.Teleport", true)

    ui.Button(tp, "Unstuck (go to my current stage)", 1, function()
        local n = CurrentStage()
        local start = n and StageStart(n)
        if start then
            Teleport(start.CFrame)
        else
            Dawn.Log("Warning", "Obby: couldn't find your current stage's start.")
        end
    end)

    ui.Button(tp, "Teleport to the end", 2, function()
        local endPart = Workspace:FindFirstChild("toendpart")
        if endPart then
            Teleport(endPart.CFrame)
        else
            Dawn.Log("Warning", "Obby: toendpart isn't in the workspace right now.")
        end
    end)

    -- Scout ahead / back: pivot to the Start of a stage offset from your current one, for whatever
    -- stages exist in the folder. Position only -- no stage credit.
    local function JumpSize() return tonumber(settings.JumpSize) or 1 end

    ui.Button(tp, "Scout forward (current + jump)", 3, function()
        local n = CurrentStage()
        if not n then Dawn.Log("Warning", "Obby: no PlayerAt value found.") return end
        local start = StageStart(n + JumpSize())
        if start then Teleport(start.CFrame) else Dawn.Log("Warning", "Obby: stage " .. (n + JumpSize()) .. " isn't loaded.") end
    end)

    ui.Button(tp, "Scout back (current - jump)", 4, function()
        local n = CurrentStage()
        if not n then Dawn.Log("Warning", "Obby: no PlayerAt value found.") return end
        local start = StageStart(n - JumpSize())
        if start then Teleport(start.CFrame) else Dawn.Log("Warning", "Obby: stage " .. (n - JumpSize()) .. " isn't loaded.") end
    end)

    ui.Choice(tp, "Jump size", settings, "JumpSize",
        5,
        {{Text = "1 stage", Value = "1"}, {Text = "3 stages", Value = "3"}, {Text = "5 stages", Value = "5"}, {Text = "10 stages", Value = "10"}},
        nil)

    ui.Label(tp, "Teleports move your body only (same as the game's respawn). They do NOT bank skipped stages -- to actually advance you still touch the beacon. Sends nothing to the server.", 6, {Faded = true, Height = 56})

    -- ===== Threats / entities =====
    -- There are ~12 threats; the physical ones (the goop, the smoke one, the thingamasilly, ...) are
    -- spawned into the workspace by the SERVER, so their model names aren't all in the client code.
    -- Instead of a name list that would miss most of them, we detect threats generically and (option)
    -- highlight them through walls, and show the nearest one's name + distance. Read-only: just reads
    -- the workspace, sends nothing.
    local threats = ui.Section(list, "Threats / entities", 2, "Obby.Threats", true)

    ui.Defaults(settings, {EntityESP = false})

    -- Direct workspace children whose name matches one of these are treated as a threat even without a
    -- Humanoid (the thingamasilly is a plain union; goop/smoke may be too). Add more as we learn names.
    local NAME_KEYS = {"thingamasilly", "goop", "smoke", "pursuit", "avarice", "entity", "monster", "threat"}

    local function MatchesName(inst)
        local n = inst.Name:lower()
        for _, k in ipairs(NAME_KEYS) do
            if n:find(k, 1, true) and n ~= "thingamaboard" then return true end
        end
        return false
    end

    local function EntityPart(inst)
        if inst:IsA("BasePart") then return inst end
        return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
    end

    -- Collect current threat instances: non-player Humanoid models, plus name-matched children of
    -- the workspace and of the Discard folder (where transient stuff spawns).
    local function Collect()
        local found = {}
        local roots = {Workspace}
        local discard = Workspace:FindFirstChild("Discard")
        if discard then roots[#roots + 1] = discard end
        for _, parent in ipairs(roots) do
            for _, inst in ipairs(parent:GetChildren()) do
                local isEnt = false
                if inst:IsA("Model") and inst:FindFirstChildWhichIsA("Humanoid") then
                    if not Players:GetPlayerFromCharacter(inst) and inst ~= LocalPlayer.Character then isEnt = true end
                end
                if not isEnt and (inst:IsA("Model") or inst:IsA("BasePart")) and MatchesName(inst) then
                    isEnt = true
                end
                if isEnt and EntityPart(inst) then found[#found + 1] = inst end
            end
        end
        return found
    end

    -- Highlights we've added, so we can clear them when a threat despawns or the toggle goes off.
    local marks = {} -- [instance] = Highlight
    local function ClearMarks()
        for inst, hl in pairs(marks) do
            pcall(function() hl:Destroy() end)
            marks[inst] = nil
        end
    end
    tab:Add(ClearMarks)

    local distLabel = ui.Label(threats, "Nearest: (none active)", 1, {Height = 28})

    task.spawn(function()
        while alive do
            local hrp = select(1, root())
            local ents = Collect()

            -- nearest readout
            local nearest, nearestName, nearestDist
            for _, inst in ipairs(ents) do
                local p = EntityPart(inst)
                if hrp and p then
                    local d = (p.Position - hrp.Position).Magnitude
                    if not nearestDist or d < nearestDist then
                        nearestDist, nearest, nearestName = d, inst, inst.Name
                    end
                end
            end
            if distLabel then
                if nearest then
                    distLabel.Text = string.format("Nearest: %s (%d studs)", nearestName, math.floor(nearestDist))
                else
                    distLabel.Text = "Nearest: (none active)"
                end
            end

            -- ESP highlights
            if settings.EntityESP then
                local live = {}
                for _, inst in ipairs(ents) do
                    live[inst] = true
                    if not marks[inst] then
                        local hl = Instance.new("Highlight")
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.FillColor = Color3.fromRGB(255, 40, 40)
                        hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                        hl.FillTransparency = 0.5
                        hl.Adornee = inst
                        pcall(function() hl.Parent = inst end)
                        marks[inst] = hl
                    end
                end
                for inst, hl in pairs(marks) do
                    if not live[inst] or not inst.Parent then
                        pcall(function() hl:Destroy() end)
                        marks[inst] = nil
                    end
                end
            elseif next(marks) then
                ClearMarks()
            end

            task.wait(0.25)
        end
    end)

    ui.Toggle(threats, "Entity ESP (highlight threats through walls)", settings, "EntityESP", 2, function()
        if not settings.EntityESP then ClearMarks() end
    end)

    ui.Label(threats, "Finds threats by their Humanoid or name and marks them red through walls -- catches the goop, the smoke one, the thingamasilly and friends even though the server names them. Read-only. If one slips through unmarked, tell me its model name and I'll add it.", 3, {Faded = true, Height = 56})
end
