-- Dawn's Scriptbase
-- Games/Guts and Blackpowder/gui.lua
--
-- ESP built for this game:
--   Players  = Players:GetPlayers() -> player.Character (lives in Workspace.Players.<name>).
--              Never taken from workspace scans, so zombies can't be mistaken for players.
--   Zombies  = children of Workspace.Zombies (server "Agent" models: invisible hitboxes,
--              Humanoid named "Zombie", attribute Type, Grabbing, State value). The model
--              you actually see is Agent.ClientRef.Value (Workspace.Camera.m_Zombie), so
--              the outline goes on that; position/health come from the Agent.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

-- Roblox only draws 31 Highlights at once; leave room for players.
local MAX_ZOMBIE_CHAMS = 20

local PLAYER_COLOR = Color3.fromRGB(80, 170, 255)
local ZOMBIE_COLOR = Color3.fromRGB(255, 70, 60)
local SPECIAL_COLOR = Color3.fromRGB(255, 160, 40)
local GRAB_COLOR = Color3.fromRGB(255, 230, 50)

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("GutsAndBlackpowder")
    local function Save() Dawn.GameConfig.Save() end

    local defaults = {
        EspPlayers = true, EspZombies = true, Chams = true, Names = true,
        Distance = true, Health = true, MaxDistance = 1500
    }

    for key, value in pairs(defaults) do
        if settings[key] == nil then
            settings[key] = value
        end
    end

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "GutsAndBlackpowderMain")

    -- Drawing --------------------------------------------------------------------------

    local screen = nil
    local marks = {} -- [model] = mark

    local function Holder()
        if not screen or not screen.Parent then
            screen = Instance.new("ScreenGui")
            screen.Name = "DawnsGutsEsp"
            screen.ResetOnSpawn = false
            screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end

        return screen
    end

    local function NewMark(adornee)
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "GB_Label"
        billboard.AlwaysOnTop = true
        billboard.Size = UDim2.fromOffset(200, 34)
        billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
        billboard.LightInfluence = 0
        billboard.Adornee = adornee
        billboard.Parent = Holder()

        local text = Instance.new("TextLabel")
        text.BackgroundTransparency = 1
        text.Size = UDim2.fromScale(1, 1)
        text.Font = Enum.Font.GothamBold
        text.TextSize = 13
        text.TextStrokeTransparency = 0.35
        text.TextYAlignment = Enum.TextYAlignment.Bottom
        text.Parent = billboard

        return {Billboard = billboard, Text = text}
    end

    local function RemoveMark(model)
        local mark = marks[model]

        if mark then
            marks[model] = nil
            pcall(function() mark.Billboard:Destroy() end)
            pcall(function() if mark.Cham then mark.Cham:Destroy() end end)
        end
    end

    local function SetCham(mark, model, color, want)
        if want and model and (not mark.Cham or mark.Cham.Adornee ~= model) then
            if mark.Cham then
                mark.Cham:Destroy()
            end

            local cham = Instance.new("Highlight")
            cham.Name = "GB_Cham"
            cham.Adornee = model
            cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            cham.FillTransparency = 0.6
            cham.OutlineTransparency = 0
            cham.Parent = Holder()
            mark.Cham = cham
        elseif not want and mark.Cham then
            mark.Cham:Destroy()
            mark.Cham = nil
        end

        if mark.Cham then
            mark.Cham.FillColor = color
            mark.Cham.OutlineColor = color
        end
    end

    -- Collecting -----------------------------------------------------------------------

    local function MyRoot()
        local character = LocalPlayer.Character
        return character and character:FindFirstChild("HumanoidRootPart")
    end

    -- Every target this frame: {Key, Root, Visual, Color, Label, Dist}.
    local function Collect()
        local found = {}
        local myRoot = MyRoot()
        local origin = myRoot and myRoot.Position or Workspace.CurrentCamera.CFrame.Position

        if settings.EspPlayers then
            for _, player in ipairs(Players:GetPlayers()) do
                local character = player.Character

                if player ~= LocalPlayer and character then
                    local root = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
                    local humanoid = character:FindFirstChildOfClass("Humanoid")

                    if root and humanoid and humanoid.Health > 0 then
                        local distance = (root.Position - origin).Magnitude
                        local class = character:GetAttribute("CurrentClass") or player:GetAttribute("CurrentClass")
                        local label = player.DisplayName

                        if class and class ~= "" then
                            label = label .. " [" .. tostring(class) .. "]"
                        end

                        table.insert(found, {
                            Key = character, Root = root, Visual = character, Color = PLAYER_COLOR,
                            Label = label, Humanoid = humanoid, Dist = distance, Player = true
                        })
                    end
                end
            end
        end

        local folder = Workspace:FindFirstChild("Zombies")

        if settings.EspZombies and folder then
            for _, agent in ipairs(folder:GetChildren()) do
                if agent:IsA("Model") then
                    local root = agent:FindFirstChild("HumanoidRootPart") or agent:FindFirstChild("Head")
                    local humanoid = agent:FindFirstChild("Zombie") or agent:FindFirstChildOfClass("Humanoid")

                    if root and (not humanoid or humanoid.Health > 0) then
                        local ref = agent:FindFirstChild("ClientRef")
                        local visual = ref and ref.Value and ref.Value.Parent and ref.Value or agent
                        local kind = agent:GetAttribute("Type") or "Zombie"
                        local grabbing = agent:GetAttribute("Grabbing") == true
                        local color = grabbing and GRAB_COLOR or (kind ~= "Normal" and SPECIAL_COLOR or ZOMBIE_COLOR)
                        local label = kind == "Normal" and "Zombie" or tostring(kind)

                        if grabbing then
                            label = label .. " - GRABBING"
                        end

                        table.insert(found, {
                            Key = agent, Root = root, Visual = visual, Color = color, Label = label,
                            Humanoid = humanoid, Dist = (root.Position - origin).Magnitude, Zombie = true,
                            Priority = grabbing
                        })
                    end
                end
            end
        end

        return found
    end

    local function Step()
        local found = Collect()
        local current = {}

        -- Zombie chams go to the grabbing ones first, then the closest.
        table.sort(found, function(a, b)
            if (a.Priority or false) ~= (b.Priority or false) then
                return a.Priority == true
            end
            return a.Dist < b.Dist
        end)

        local zombieChams = 0

        for _, target in ipairs(found) do
            if target.Dist <= settings.MaxDistance then
                current[target.Key] = true

                local mark = marks[target.Key]

                if not mark then
                    mark = NewMark(target.Root)
                    marks[target.Key] = mark
                end

                if mark.Billboard.Adornee ~= target.Root then
                    mark.Billboard.Adornee = target.Root
                end

                local parts = {}

                if settings.Names then
                    table.insert(parts, target.Label)
                end

                local line2 = {}

                if settings.Health and target.Humanoid and target.Humanoid.MaxHealth > 0 then
                    table.insert(line2, ("%d HP"):format(math.ceil(target.Humanoid.Health)))
                end

                if settings.Distance then
                    table.insert(line2, ("%dm"):format(math.floor(target.Dist + 0.5)))
                end

                if #line2 > 0 then
                    table.insert(parts, table.concat(line2, " | "))
                end

                mark.Text.Text = table.concat(parts, "\n")
                mark.Text.TextColor3 = target.Color
                mark.Billboard.Enabled = #parts > 0

                local wantCham = settings.Chams

                if target.Zombie then
                    wantCham = wantCham and zombieChams < MAX_ZOMBIE_CHAMS
                    if wantCham then
                        zombieChams = zombieChams + 1
                    end
                end

                SetCham(mark, target.Visual, target.Color, wantCham)
            end
        end

        for model in pairs(marks) do
            if not current[model] or not model.Parent then
                RemoveMark(model)
            end
        end
    end

    local running = true
    local last = 0
    local connection = RunService.Heartbeat:Connect(function()
        if os.clock() - last < 0.1 then
            return
        end
        last = os.clock()

        local ok, err = pcall(Step)

        if not ok then
            Dawn.Log("Error", "Guts ESP: " .. tostring(err))
            task.wait(1)
        end
    end)

    tab:Add(function()
        running = false
        connection:Disconnect()
        for model in pairs(marks) do
            RemoveMark(model)
        end
        if screen then
            screen:Destroy()
        end
    end)

    -- Menu -----------------------------------------------------------------------------

    local section = ui.Section(list, "ESP", 1, "Guts.Esp", true)

    ui.Toggle(section, "Players (blue)", settings, "EspPlayers", 1, Save)
    ui.Toggle(section, "Zombies (red, orange = special, yellow = grabbing)", settings, "EspZombies", 2, Save)
    ui.Toggle(section, "Chams (outline through walls)", settings, "Chams", 3, Save)
    ui.Toggle(section, "Names / zombie type", settings, "Names", 4, Save)
    ui.Toggle(section, "Health", settings, "Health", 5, Save)
    ui.Toggle(section, "Distance", settings, "Distance", 6, Save)
    ui.Slider(section, "Max distance", settings, "MaxDistance", 7, {Min = 50, Max = 3000, TypeMax = 100000}, Save)
    ui.Label(section, "Players come from the player list only, zombies from Workspace.Zombies only, so they "
        .. "never mix. Roblox caps outlines at 31, so only the 20 closest zombies get one (grabbing ones first).",
        8, {Faded = true, Height = 48})

    -- Melee kill aura -----------------------------------------------------------------
    -- The sabre tells the server what it hit:
    --   RemoteEvent:FireServer("PrepareSwing")
    --   RemoteEvent:FireServer("Swing", "Down", "Down")
    --   RemoteEvent:FireServer("HitZombieZM", agent, hitX, hitY, hitZ, false,
    --       swingX, swingY, swingZ, limb, dirX, dirY, dirZ, "Down")
    -- The aura does the same swing on its own and reports the zombies in reach.

    if settings.Aura == nil then settings.Aura = false end
    if settings.AuraRange == nil then settings.AuraRange = 8 end
    if settings.AuraTargets == nil then settings.AuraTargets = 3 end
    if settings.AuraInterval == nil then settings.AuraInterval = 0.9 end
    if settings.AuraLimb == nil then settings.AuraLimb = "Torso" end

    local auraSection = ui.Section(list, "Melee kill aura", 2, "Guts.Aura", true)

    local function MeleeTool()
        local character = LocalPlayer.Character
        if not character then
            return nil
        end
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") and tool:FindFirstChild("RemoteEvent") and not tool:FindFirstChild("ShotsLoaded") then
                return tool
            end
        end
        return nil
    end

    local function AuraTargets(root)
        local list = {}
        local folder = Workspace:FindFirstChild("Zombies")

        for _, agent in ipairs(folder and folder:GetChildren() or {}) do
            local part = agent:FindFirstChild("HumanoidRootPart")
            local humanoid = agent:FindFirstChild("Zombie") or agent:FindFirstChildOfClass("Humanoid")

            if part and (not humanoid or humanoid.Health > 0) then
                local distance = (part.Position - root.Position).Magnitude

                if distance <= settings.AuraRange then
                    table.insert(list, {
                        Agent = agent, Part = part, Dist = distance,
                        Grab = agent:GetAttribute("Grabbing") == true
                    })
                end
            end
        end

        table.sort(list, function(a, b)
            if a.Grab ~= b.Grab then
                return a.Grab
            end
            return a.Dist < b.Dist
        end)

        return list
    end

    local auraRunning = true
    local auraHits = 0
    local auraNote = nil

    tab:Add(function()
        auraRunning = false
    end)

    task.spawn(function()
        while auraRunning do
            local waitFor = 0.15

            if settings.Aura then
                local ok, err = pcall(function()
                    local tool = MeleeTool()
                    local root = MyRoot()

                    if not (tool and root) then
                        if os.clock() - (auraNote or 0) > 5 then
                            auraNote = os.clock()
                            Dawn.Log("Warning", "Melee aura: no melee weapon in hand (looking for a held Tool with a "
                                .. "RemoteEvent and no ShotsLoaded)")
                        end
                        return
                    end

                    local targets = AuraTargets(root)

                    if #targets == 0 then
                        return
                    end

                    local remote = tool.RemoteEvent

                    remote:FireServer("PrepareSwing")
                    task.wait(0.3)
                    remote:FireServer("Swing", "Down", "Down")
                    task.wait(0.03)

                    root = MyRoot()
                    if not root then
                        return
                    end

                    -- Re-check after the wind-up: zombies move.
                    targets = AuraTargets(root)

                    for index = 1, math.min(#targets, settings.AuraTargets) do
                        local target = targets[index]
                        local hit = target.Part.Position
                        local direction = hit - root.Position
                        direction = direction.Magnitude > 0.01 and direction.Unit or root.CFrame.LookVector
                        local swing = direction * 20 + Vector3.new(0, -2.5, 0)

                        remote:FireServer("HitZombieZM", target.Agent, hit.X, hit.Y, hit.Z, false,
                            swing.X, swing.Y, swing.Z, settings.AuraLimb,
                            direction.X, direction.Y, direction.Z, "Down")

                        auraHits = auraHits + 1
                    end

                    if os.clock() - (auraNote or 0) > 5 then
                        auraNote = os.clock()
                        Dawn.Log("Event", ("Melee aura: swung %s, %d zombie(s) in reach, %d hits sent so far"):format(
                            tool.Name, #targets, auraHits))
                    end

                    waitFor = math.max(0.35, settings.AuraInterval) - 0.33
                end)

                if not ok then
                    Dawn.Log("Error", "Melee aura: " .. tostring(err))
                    waitFor = 1
                end
            end

            task.wait(waitFor)
        end
    end)

    ui.Toggle(auraSection, "Melee kill aura (hold your sabre / melee weapon)", settings, "Aura", 1, Save)
    ui.Slider(auraSection, "Reach (studs)", settings, "AuraRange", 2, {Min = 3, Max = 20, Step = 0.5}, Save)
    ui.Slider(auraSection, "Zombies hit per swing", settings, "AuraTargets", 3, {Min = 1, Max = 6}, Save)
    ui.Slider(auraSection, "Seconds per swing", settings, "AuraInterval", 4, {Min = 0.35, Max = 2, Step = 0.05}, Save)
    ui.Label(auraSection, "Swings by itself when a zombie is in reach and reports hits on the closest ones "
        .. "(grabbing zombies first). Your swing was ~0.9s and hit up to 3 limbs, so those are the defaults; "
        .. "push reach/speed up slowly.", 5, {Faded = true, Height = 62})

    -- Reload tests ---------------------------------------------------------------------
    -- Logging only. Each test logs every ShotsLoaded change (with the time since the
    -- test began) and every kill/gib credited to you, so we can see what the server
    -- actually allows.

    local testSection = ui.Section(list, "Reload tests", 3, "Guts.ReloadTests", true)
    local testStart = 0
    local testConns = {}
    local testing = false

    local function Gun()
        local character = LocalPlayer.Character
        if not character then
            return nil
        end
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") and tool:FindFirstChild("ShotsLoaded") and tool:FindFirstChild("RemoteEvent") then
                return tool
            end
        end
        return nil
    end

    local function T()
        return ("%.2fs"):format(os.clock() - testStart)
    end

    local function AimPoint()
        local best, bestDistance = nil, math.huge
        local root = MyRoot()
        local folder = Workspace:FindFirstChild("Zombies")

        for _, agent in ipairs(folder and folder:GetChildren() or {}) do
            local head = agent:FindFirstChild("Head")
            local humanoid = agent:FindFirstChild("Zombie")
            if head and root and (not humanoid or humanoid.Health > 0) then
                local distance = (head.Position - root.Position).Magnitude
                if distance < bestDistance then
                    best, bestDistance = head.Position, distance
                end
            end
        end

        if best then
            return best, "zombie head"
        end

        local camera = Workspace.CurrentCamera
        return camera.CFrame.Position + camera.CFrame.LookVector * 100, "where you look"
    end

    local function Fire(gun)
        local point, what = AimPoint()
        local character = LocalPlayer.Character
        local model = character and character:FindFirstChild("Model")

        gun.RemoteEvent:FireServer("Fire", model, point.X, point.Y, point.Z, Workspace:GetServerTimeNow())
        Dawn.Log("Event", ("[%s] Fire sent at %s (ShotsLoaded was %s)"):format(T(), what,
            tostring(gun.ShotsLoaded.Value)))
    end

    local function Reload(gun)
        gun.RemoteEvent:FireServer("Reload")
        Dawn.Log("Event", ("[%s] Reload sent (ShotsLoaded %s)"):format(T(), tostring(gun.ShotsLoaded.Value)))
    end

    local function EndTest()
        for _, connection in ipairs(testConns) do
            connection:Disconnect()
        end
        testConns = {}
        testing = false
    end

    -- Starts watching; runs body(gun); stops logging after `seconds`.
    local function RunTest(name, seconds, body)
        if testing then
            Dawn.Log("Error", "A reload test is already running")
            return
        end

        local gun = Gun()

        if not gun then
            Dawn.Log("Error", "Reload test: equip your musket first")
            return
        end

        testing = true
        testStart = os.clock()
        Dawn.Log("Event", ("=== %s (ShotsLoaded %s) ==="):format(name, tostring(gun.ShotsLoaded.Value)))

        table.insert(testConns, gun.ShotsLoaded.Changed:Connect(function(value)
            Dawn.Log("Event", ("[%s] ShotsLoaded -> %s"):format(T(), tostring(value)))
        end))

        local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
        local gib = remotes and remotes:FindFirstChild("Gib")

        if gib then
            table.insert(testConns, gib.OnClientEvent:Connect(function(player, _, limb)
                if player == LocalPlayer then
                    Dawn.Log("Event", ("[%s] HIT - you gibbed a zombie (%s)"):format(T(), tostring(limb)))
                end
            end))
        end

        task.spawn(function()
            local ok, err = pcall(body, gun)
            if not ok then
                Dawn.Log("Error", "Reload test error: " .. tostring(err))
            end
            task.wait(math.max(0, seconds - (os.clock() - testStart)))
            Dawn.Log("Event", ("=== %s done (ShotsLoaded %s) ==="):format(name, tostring(gun.ShotsLoaded.Value)))
            EndTest()
        end)
    end

    ui.Button(testSection, "1. Fire with 0 ammo (fire twice in a row)", 1, function()
        RunTest("Fire with 0 ammo", 3, function(gun)
            Fire(gun)
            task.wait(0.4)
            Fire(gun)
        end)
    end)

    ui.Button(testSection, "2. Reload, then fire at stage 2 (3.1s)", 2, function()
        RunTest("Fire at stage 2", 9, function(gun)
            Reload(gun)
            task.wait(3.15)
            Fire(gun)
            task.wait(0.6)
            Fire(gun) -- does a second one go through too?
        end)
    end)

    ui.Button(testSection, "3. Spam reload (5x), then fire 3x", 3, function()
        RunTest("Spam reload", 10, function(gun)
            for _ = 1, 5 do
                Reload(gun)
                task.wait(0.1)
            end
            task.wait(7)
            for _ = 1, 3 do
                Fire(gun)
                task.wait(0.3)
            end
        end)
    end)

    ui.Button(testSection, "4. Fire, reload instantly, fire again ASAP", 4, function()
        RunTest("Fire then instant reload", 10, function(gun)
            Fire(gun)
            task.wait(0.05)
            Reload(gun)

            -- Fire the moment the server says we're loaded (or every second to probe).
            local fired = false
            local connection = gun.ShotsLoaded.Changed:Connect(function(value)
                if not fired and value > 0 then
                    fired = true
                    task.defer(Fire, gun)
                end
            end)

            for _ = 1, 8 do
                task.wait(1)
                if fired then
                    break
                end
                Fire(gun)
            end

            connection:Disconnect()
        end)
    end)

    ui.Label(testSection, "Equip the musket near zombies, press one test, wait for '=== done ===' and send "
        .. "the log. Shots aim at the nearest zombie's head.", 5, {Faded = true, Height = 34})

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "GutsAndBlackpowder",
            Keywords = {"Zombie", "Agent", "Round", "Objective", "Musket", "Reload", "Grab", "Gib"}
        }))
    end
end
