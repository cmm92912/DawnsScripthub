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

    ui.Button(depositSection, "Deposit & come back", 1, function()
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
    end)

    ui.Label(depositSection, "Teleports into the nearest intake, waits for your canister to empty, "
        .. "and puts you back where you were.", 2, {Faded = true, Height = 34})

    -- Sweep research ------------------------------------------------------------------

    local dataSection = ui.Section(list, "Data", 2, "SweepTheMoon.Data", false)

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
