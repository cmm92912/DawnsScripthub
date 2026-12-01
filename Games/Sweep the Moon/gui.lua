-- Dawn's Scriptbase
-- Games/Sweep the Moon/gui.lua
--
-- Builds the Sweep the Moon tab (lobby + moon share one GameId).
--
--   Deposit & return   teleports you into the nearest intake (depositing is done by
--                      just standing in Workspace.CentralBuilding.Intake.*.IntakeZone),
--                      waits for the canister to empty, then puts you back.
--   Dump sweep code    saves the source of the game's brush / stroke modules so the
--                      cleaning aura can be built on the game's own stroke format.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

-- Modules that decide where the brush is and what a Stroke contains.
local SWEEP_MODULES = {
    {"ReplicatedStorage", "StrokeCodec"},
    {"ReplicatedStorage", "StrokeSync"},
    {"ReplicatedStorage", "AimRules"},
    {"ReplicatedStorage", "AutoSweepRules"},
    {"ReplicatedStorage", "BrushFootprint"},
    {"ReplicatedStorage", "BrushRig"},
    {"ReplicatedStorage", "BrushPose"},
    {"ReplicatedStorage", "CellRules"},
    {"ReplicatedStorage", "DustField"},
    {"ReplicatedStorage", "SweepToggleRules"},
    {"PlayerScripts", "Aim"},
    {"PlayerScripts", "AutoSweep"},
    {"PlayerScripts", "Brushes"},
    {"PlayerScripts", "BrushVisuals"},
    {"PlayerScripts", "Dust"},
}

-- The game's Dust system (PlayerScripts.ClientSystems.Dust) takes an aim source
-- (where the brush head is) and an auto-hold check (whether to sweep). In "look" mode
-- the head can sit anywhere within ~20 studs of you (AimRules.LOOK_MAX), so the aura
-- just feeds it a point that spirals out and then circles around you.
local function DustSystems()
    local found = {}

    if type(getgc) == "function" then
        pcall(function()
            for _, value in ipairs(getgc(true)) do
                if type(value) == "table" and rawget(value, "setAimSource") and rawget(value, "setAutoHold")
                    and rawget(value, "remoteHead") then
                    table.insert(found, value)
                end
            end
        end)
    end

    if #found == 0 then
        local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
        local systems = scripts and scripts:FindFirstChild("ClientSystems")
        local module = systems and systems:FindFirstChild("Dust")
        local ok, dust = pcall(require, module)

        if ok and type(dust) == "table" and dust.setAimSource then
            table.insert(found, dust)
        end
    end

    return found
end

local function GameModule(name)
    local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
    local systems = scripts and scripts:FindFirstChild("ClientSystems")
    local module = systems and systems:FindFirstChild(name)
    local ok, value = pcall(require, module)

    return ok and type(value) == "table" and value or nil
end

local function Root()
    local character = LocalPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function NearestIntake(position)
    local intake = Workspace:FindFirstChild("CentralBuilding")
    intake = intake and intake:FindFirstChild("Intake")

    local best, bestDistance = nil, math.huge

    for _, folder in ipairs(intake and intake:GetChildren() or {}) do
        local zone = folder:FindFirstChild("IntakeZone")

        if zone and zone:IsA("BasePart") then
            local distance = (zone.Position - position).Magnitude

            if distance < bestDistance then
                best, bestDistance = zone, distance
            end
        end
    end

    return best
end

local function FindModule(where, name)
    if where == "ReplicatedStorage" then
        return ReplicatedStorage:FindFirstChild(name)
    end

    local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
    local systems = scripts and scripts:FindFirstChild("ClientSystems")

    return systems and systems:FindFirstChild(name)
end

-- What a module returns, shallowly: keys and value types.
local function Describe(module)
    local ok, result = pcall(function()
        local value

        local thread = task.spawn(function()
            value = require(module)
        end)

        local waited = 0

        while value == nil and waited < 1.5 do
            waited = waited + task.wait()
        end

        if value == nil then
            pcall(task.cancel, thread)
        end

        return value
    end)

    if not ok then
        return "require failed: " .. tostring(result)
    end

    if type(result) ~= "table" then
        return "returns " .. typeof(result)
    end

    local keys = {}

    for key, value in pairs(result) do
        table.insert(keys, ("  %s: %s"):format(tostring(key), typeof(value)))
    end

    table.sort(keys)

    return "returns table:\n" .. table.concat(keys, "\n")
end

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "SweepTheMoonMain")

    -- Deposit -------------------------------------------------------------------------

    local depositSection = ui.Section(list, "Deposit", 1, "SweepTheMoon.Deposit", true)
    local depositing = false

    local function DepositAndReturn()
        if depositing then
            return
        end

        local root = Root()

        if not root then
            return
        end

        local zone = NearestIntake(root.Position)

        if not zone then
            Dawn.Log("Error", "Sweep the Moon: no intake found (are you on a moon?)")
            return
        end

        depositing = true

        task.spawn(function()
            local back = root.CFrame
            local before = LocalPlayer:GetAttribute("CanisterKg") or 0

            root.AssemblyLinearVelocity = Vector3.zero
            root.CFrame = CFrame.new(zone.Position + Vector3.new(0, 3, 0))

            -- Wait for the canister to empty (or give up after 3 s).
            local started = os.clock()

            while os.clock() - started < 3 do
                if (LocalPlayer:GetAttribute("CanisterKg") or 0) <= 0 then
                    break
                end

                -- Keep standing in the zone.
                if root.Parent then
                    root.CFrame = CFrame.new(zone.Position + Vector3.new(0, 3, 0))
                end

                task.wait(0.1)
            end

            task.wait(0.15)

            if root.Parent then
                root.AssemblyLinearVelocity = Vector3.zero
                root.CFrame = back
            end

            local after = LocalPlayer:GetAttribute("CanisterKg") or 0

            Dawn.Log("Event", ("Deposit: %.1f kg -> %.1f kg in %.1fs"):format(before, after, os.clock() - started))
            depositing = false
        end)
    end

    ui.Button(depositSection, "Deposit & come back", 1, DepositAndReturn)

    ui.Label(depositSection, "Teleports into the nearest intake, waits for your canister to empty, "
        .. "and puts you back where you were.", 2, {Faded = true, Height = 34})

    -- Cleaning aura -------------------------------------------------------------------

    local settings = Dawn.GameConfig.Section("SweepTheMoon")
    local function Save() Dawn.GameConfig.Save() end

    if settings.Aura == nil then settings.Aura = false end
    if settings.AuraRadius == nil then settings.AuraRadius = 15 end
    if settings.AuraSpin == nil then settings.AuraSpin = 1.5 end

    local auraSection = ui.Section(list, "Cleaning aura", 2, "SweepTheMoon.Aura", true)

    -- How it works:
    --  * Reads the game's own dust grid (the Dust predictor's field, 0.5-stud cells,
    --    127 = untouched, <= 0 = clean) to find dirty spots within reach.
    --  * Moves the brush head to the nearest dirty spot and pushes it through the
    --    dust, facing the way it moves (the broom's width is across its facing).
    --  * Far jumps are free: returning ok=false for one frame ends the stroke, so the
    --    head reappears at the new spot without a long (budgeted) segment.
    --  * Head speed tunes itself: if the server rejects strokes ("budget"), it slows
    --    down; otherwise it creeps back up.
    local aura = {
        Hooked = {}, Head = nil, Target = nil, JumpFrame = false,
        Speed = 40, Field = nil, Config = nil, LastScan = 0, Candidates = {},
        Angle = 0, Rejects = {}, LastReport = os.clock(), StrokeConn = nil
    }

    local function FindField()
        if type(getgc) ~= "function" then
            return nil
        end

        local best

        pcall(function()
            for _, value in ipairs(getgc(true)) do
                if type(value) == "table" and rawget(value, "outbox") and rawget(value, "unacked")
                    and type(rawget(value, "field")) == "table" then
                    local field = rawget(value, "field")

                    if rawget(field, "nx") and rawget(field, "states") and (not best or field.total > best.total) then
                        best = field
                    end
                end
            end
        end)

        return best
    end

    local function MoonConfig()
        if not aura.Config then
            local ok, config = pcall(require, ReplicatedStorage:FindFirstChild("MoonConfig"))
            aura.Config = ok and type(config) == "table" and config or {}
        end

        return aura.Config
    end

    -- Dust level at a world position (nil = unknown). > 0 means there is dust.
    local function DustAt(x, z)
        local field = aura.Field
        local origin = MoonConfig().PLOT_ORIGIN

        if not field or typeof(origin) ~= "Vector3" then
            return nil
        end

        local i = math.floor((x - origin.X) / field.spacing)
        local k = math.floor((z - origin.Z) / field.spacing)

        if field.wrap then
            i, k = i % field.nx, k % field.nz
        elseif i < 0 or k < 0 or i >= field.nx or k >= field.nz then
            return nil
        end

        local ok, value = pcall(field.at, field, i, k)

        return ok and value or nil
    end

    -- Dirty points around you, nearest to the brush head first.
    local function Scan(center, radius)
        local found = {}

        for dx = -radius, radius, 1 do
            for dz = -radius, radius, 1 do
                if dx * dx + dz * dz <= radius * radius then
                    local x, z = center.X + dx, center.Z + dz
                    local value = DustAt(x, z)

                    if value and value > 0 then
                        table.insert(found, Vector3.new(x, center.Y, z))
                    end
                end
            end
        end

        return found
    end

    local function Pose(position, dirX, dirZ, rootY)
        return {
            mode = "look", ok = true,
            x = position.X, y = rootY - 3, z = position.Z,
            -- The broom faces where it's going, so its width sweeps a lane.
            yaw = math.atan2(-dirX, -dirZ)
        }
    end

    -- The game calls this every frame with your HumanoidRootPart, the frame time and
    -- whether you're sweeping.
    local function AuraAim(root, dt)
        if typeof(root) == "Instance" and root:IsA("Model") then
            root = root:FindFirstChild("HumanoidRootPart")
        end

        if not root then
            return {mode = "fixed", ok = true}
        end

        dt = math.clamp(tonumber(dt) or 1 / 60, 0, 0.1)

        local radius = math.clamp(settings.AuraRadius, 2, 18)
        local center = root.Position
        local flat = Vector3.new(center.X, 0, center.Z)

        -- Rescan the dust grid a few times a second.
        if aura.Field and os.clock() - aura.LastScan > 0.2 then
            aura.LastScan = os.clock()
            aura.Candidates = Scan(center, radius)
        end

        local head = aura.Head

        if head and (Vector3.new(head.X, 0, head.Z) - flat).Magnitude > radius + 1 then
            head = nil -- walked away from it
        end

        -- No dust grid: fall back to a ring, broom facing along the ring.
        if not aura.Field then
            local spin = aura.Speed / math.max(radius, 1)
            aura.Angle = (aura.Angle + spin * dt) % (math.pi * 2)

            local x, z = math.sin(aura.Angle), math.cos(aura.Angle)
            local point = Vector3.new(center.X + x * radius, center.Y, center.Z + z * radius)
            aura.Head = point

            return Pose(point, z, -x, center.Y)
        end

        -- Pick the dirty point nearest the head (or nearest you).
        local from = head or center
        local target, bestDistance = nil, math.huge

        for _, point in ipairs(aura.Candidates) do
            local distance = (Vector3.new(point.X - from.X, 0, point.Z - from.Z)).Magnitude

            if distance < bestDistance then
                target, bestDistance = point, distance
            end
        end

        if not target then
            aura.Head = nil
            return {mode = "look", ok = false, yaw = 0} -- nothing to clean nearby
        end

        -- Far away: end the stroke for a frame and reappear there.
        if not head or bestDistance > 4 then
            if not aura.JumpFrame then
                aura.JumpFrame = true
                aura.Head = nil
                return {mode = "look", ok = false, yaw = 0}
            end

            aura.JumpFrame = false
            aura.Head = target

            local away = Vector3.new(target.X - center.X, 0, target.Z - center.Z)
            away = away.Magnitude > 0.01 and away.Unit or Vector3.new(0, 0, -1)

            return Pose(target, away.X, away.Z, center.Y)
        end

        aura.JumpFrame = false

        -- Push through the dust toward the target, a bit past it.
        local delta = Vector3.new(target.X - head.X, 0, target.Z - head.Z)
        local direction = delta.Magnitude > 0.01 and delta.Unit or Vector3.new(0, 0, -1)
        local step = math.min(aura.Speed * dt, math.max(delta.Magnitude, 0.25) + 0.5)
        local nextHead = head + direction * step

        -- Keep it inside the reach circle.
        local offset = Vector3.new(nextHead.X - center.X, 0, nextHead.Z - center.Z)

        if offset.Magnitude > radius then
            offset = offset.Unit * radius
            nextHead = Vector3.new(center.X + offset.X, center.Y, center.Z + offset.Z)
        end

        aura.Head = nextHead

        return Pose(nextHead, direction.X, direction.Z, center.Y)
    end

    -- Watch the server's answers: rejected strokes come back as repair boxes with a
    -- reason. Slow down on "budget", speed back up when everything is accepted.
    local function WatchStrokes()
        local remotes = ReplicatedStorage:FindFirstChild("DustRemotes")
        local strokes = remotes and remotes:FindFirstChild("Strokes")

        if not strokes or aura.StrokeConn then
            return
        end

        aura.StrokeConn = strokes.OnClientEvent:Connect(function(kind, _, _, _, repairs)
            if kind ~= "ack" then
                return
            end

            local budget = false

            for _, box in ipairs(type(repairs) == "table" and repairs or {}) do
                local reason = type(box) == "table" and box.reason or "?"
                aura.Rejects[reason] = (aura.Rejects[reason] or 0) + 1
                budget = budget or reason == "budget"
            end

            if budget then
                aura.Speed = math.max(6, aura.Speed * 0.8)
            else
                aura.Speed = math.min(settings.AuraMaxSpeed or 80, aura.Speed + 0.5)
            end

            if os.clock() - aura.LastReport > 10 and next(aura.Rejects) then
                local parts = {}
                for reason, count in pairs(aura.Rejects) do
                    table.insert(parts, reason .. " x" .. count)
                end
                Dawn.Log("Warning", ("Aura: server rejected strokes (%s), head speed now %.0f"):format(
                    table.concat(parts, ", "), aura.Speed))
                aura.Rejects = {}
                aura.LastReport = os.clock()
            end
        end)
    end

    local function AuraHolding()
        return true
    end

    local function SetAura(on)
        if on then
            aura.Hooked = DustSystems()
            aura.Field = FindField()
            aura.Head = nil
            WatchStrokes()

            if not aura.Field then
                Dawn.Log("Warning", "Cleaning aura: couldn't read the dust grid, using a plain ring instead")
            end

            for _, dust in ipairs(aura.Hooked) do
                pcall(dust.setAimSource, AuraAim)
                pcall(dust.setAutoHold, AuraHolding)
            end

            Dawn.Log("Event", ("Cleaning aura on (%d dust system%s hooked)"):format(#aura.Hooked,
                #aura.Hooked == 1 and "" or "s"))

            if #aura.Hooked == 0 then
                Dawn.Log("Error", "Cleaning aura: couldn't find the game's Dust system (are you on a moon?)")
            end
        else
            local aim = GameModule("Aim")
            local auto = GameModule("AutoSweep")

            for _, dust in ipairs(aura.Hooked) do
                pcall(dust.setAimSource, aim and aim.source or nil)
                pcall(dust.setAutoHold, auto and auto.holding or nil)
            end

            aura.Hooked = {}

            if aura.StrokeConn then
                aura.StrokeConn:Disconnect()
                aura.StrokeConn = nil
            end
        end
    end

    ui.Toggle(auraSection, "Cleaning aura (sweeps a circle around you)", settings, "Aura", 1, function()
        Save()
        SetAura(settings.Aura)
    end)
    ui.Slider(auraSection, "Ring radius (studs, max 18)", settings, "AuraRadius", 2, {Min = 2, Max = 18}, Save)
    if settings.AuraMaxSpeed == nil then settings.AuraMaxSpeed = 80 end
    ui.Slider(auraSection, "Max brush speed (studs/s, tunes itself below this)", settings, "AuraMaxSpeed", 3,
        {Min = 5, Max = 200}, Save)
    if settings.AutoDeposit == nil then settings.AutoDeposit = false end

    ui.Toggle(auraSection, "Auto deposit when full (then come back)", settings, "AutoDeposit", 5, Save)

    local auraRunning = true

    tab:Add(function()
        auraRunning = false
    end)

    task.spawn(function()
        local lastTry = 0

        while auraRunning do
            if settings.AutoDeposit and not depositing and os.clock() - lastTry > 2 then
                local kg = LocalPlayer:GetAttribute("CanisterKg") or 0
                local maxKg = LocalPlayer:GetAttribute("CanisterMaxKg") or math.huge
                local full = LocalPlayer:GetAttribute("TankFull") == true or (maxKg > 0 and kg >= maxKg - 0.05)

                if full and LocalPlayer:GetAttribute("CanisterInfinite") ~= true then
                    lastTry = os.clock()
                    DepositAndReturn()
                end
            end

            task.wait(0.25)
        end
    end)

    ui.Label(auraSection, "Finds dirty ground within the radius and brushes it with the game's own broom. Slows "
        .. "itself down if the server rejects strokes (shown in the log).", 4, {Faded = true, Height = 48})

    if settings.Aura then
        task.defer(SetAura, true)
    end

    tab:Add(function()
        if #aura.Hooked > 0 then
            SetAura(false)
        end
    end)

    -- Sweep research ------------------------------------------------------------------

    local dataSection = ui.Section(list, "Data", 3, "SweepTheMoon.Data", false)

    ui.Button(dataSection, "Dump sweep code (for the cleaning aura)", 1, function()
        task.spawn(function()
            local lines = {"Sweep the Moon sweep modules - " .. os.date("%Y-%m-%d %H:%M:%S"), ""}
            local canDecompile = type(decompile) == "function"

            table.insert(lines, "decompile available: " .. tostring(canDecompile))
            table.insert(lines, "")

            for _, entry in ipairs(SWEEP_MODULES) do
                local module = FindModule(entry[1], entry[2])

                table.insert(lines, ("=================== %s.%s"):format(entry[1], entry[2]))

                if not module then
                    table.insert(lines, "(not found)")
                else
                    table.insert(lines, Describe(module))

                    if canDecompile then
                        local ok, source = pcall(decompile, module)
                        table.insert(lines, "")
                        table.insert(lines, ok and tostring(source) or ("decompile failed: " .. tostring(source)))
                    end
                end

                table.insert(lines, "")
            end

            local path = Dawn.Storage.WriteText("Dumps/SweepTheMoon Sweep Code " .. os.date("%Y-%m-%d %H-%M-%S")
                .. ".txt", table.concat(lines, "\n"))

            Dawn.Log("Event", "Sweep code saved to " .. tostring(path))
        end)
    end)

    ui.Label(dataSection, "Saves the game's brush/stroke code to Dawn's Scripthub/Dumps. Send it over so the "
        .. "cleaning aura speaks the game's own stroke format.", 2, {Faded = true, Height = 48})

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "SweepTheMoon",
            Keywords = {"Dust", "Stroke", "Canister", "Intake", "Tank", "Brush", "Shard", "Deposit"}
        }))
    end
end
