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
    local aura = {Angle = 0, Radius = 1, Hooked = {}, StillSince = os.clock(), LastPos = nil}

    -- The game calls this with your HumanoidRootPart, the frame time and whether
    -- you're sweeping.
    local function AuraAim(root, dt)
        if typeof(root) == "Instance" and root:IsA("Model") then
            root = root:FindFirstChild("HumanoidRootPart")
        end

        if not root then
            return {mode = "fixed", ok = true}
        end

        dt = math.clamp(tonumber(dt) or 1 / 60, 0, 0.1)

        local maxRadius = math.clamp(settings.AuraRadius, 2, 18)
        local position = root.Position

        -- Standing still for a second: spiral back in and sweep outward again, so the
        -- ground right around you gets cleaned too. Walking: stay on the outer ring.
        if aura.LastPos and (position - aura.LastPos).Magnitude > 0.05 then
            aura.StillSince = os.clock()
        end
        aura.LastPos = position

        if os.clock() - aura.StillSince > 1 and aura.Radius >= maxRadius then
            aura.Radius = 1
            aura.StillSince = os.clock()
        end

        -- Grow about one brush width per turn until the ring is at max reach.
        local spin = math.max(0.2, settings.AuraSpin) * math.pi * 2
        aura.Angle = (aura.Angle + spin * dt) % (math.pi * 2)
        aura.Radius = math.min(maxRadius, aura.Radius + dt * spin / (math.pi * 2) * 1.2)

        local dirX, dirZ = math.sin(aura.Angle), math.cos(aura.Angle)
        local x = position.X + dirX * aura.Radius
        local z = position.Z + dirZ * aura.Radius

        return {
            mode = "look",
            ok = true,
            x = x,
            y = position.Y - 3,
            z = z,
            -- Brush faces outward, so its width lies along the circle's path.
            yaw = math.atan2(-dirX, -dirZ)
        }
    end

    local function AuraHolding()
        return true
    end

    local function SetAura(on)
        if on then
            aura.Hooked = DustSystems()
            aura.Radius = 1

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
        end
    end

    ui.Toggle(auraSection, "Cleaning aura (sweeps a circle around you)", settings, "Aura", 1, function()
        Save()
        SetAura(settings.Aura)
    end)
    ui.Slider(auraSection, "Ring radius (studs, max 18)", settings, "AuraRadius", 2, {Min = 2, Max = 18}, Save)
    ui.Slider(auraSection, "Spins per second", settings, "AuraSpin", 3, {Min = 0.2, Max = 5, Step = 0.1}, Save)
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

    ui.Label(auraSection, "Uses the game's own brush, so it fills your canister normally and stops when full. "
        .. "Stand still to spiral in and clean around your feet.", 4, {Faded = true, Height = 48})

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
