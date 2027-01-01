-- Dawn's Scriptbase
-- Games/Be an SCP or Guard/gui.lua
--
-- Builds the Be an SCP or Guard tab (rebuilt on every Universal update; anything
-- it starts goes to tab:Add so it's stopped first).
--
--   ESP   Pocket dimension exit: the right exit out of SCP-106's pocket dimension
--         (Workspace."Pocket Dimension".Model.Exit, an invisible part).
--
-- Players: use Universal chams with team colors (teams are SCP / Guard / MTF).
-- Still to add once recorded: SCP-106's portal, SCP-173's teleport field.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local SCAN_INTERVAL = 0.5
local INSIDE_RANGE = 250        -- studs from the pocket dimension's landing spot
local DEFAULT_EXIT_COLOR = "33FF66"

local function FromHex(hex, fallback)
    local ok, color = pcall(Color3.fromHex, hex)

    return ok and color or Color3.fromHex(fallback)
end

return function(tab)
    local GUI = tab.GUI
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("SCPG")

    if type(settings.ExitColor) ~= "string" then settings.ExitColor = DEFAULT_EXIT_COLOR end
    if settings.OnlyInside == nil then settings.OnlyInside = true end

    local function Save()
        Dawn.GameConfig.Save()
    end

    -- Pocket dimension exit ------------------------------------------------------

    local on = false
    local screen = nil
    local marks = {}

    local function PocketModel()
        local folder = Workspace:FindFirstChild("Pocket Dimension")

        return folder and (folder:FindFirstChild("Model") or folder) or nil
    end

    local function IsInside(pocket)
        if not settings.OnlyInside then
            return true
        end

        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local landing = pocket:FindFirstChild("PocketDimensionTeleport", true)
            or pocket:FindFirstChild("Baseplate", true)

        if not root or not landing then
            return false
        end

        return (root.Position - landing.Position).Magnitude <= INSIDE_RANGE
    end

    local function Clear()
        for part, mark in pairs(marks) do
            marks[part] = nil
            pcall(function() mark.Box:Destroy() end)
            pcall(function() mark.Label:Destroy() end)
        end
    end

    local function Mark(part)
        local mark = marks[part]

        if not mark then
            if not screen or not screen.Parent then
                screen = Instance.new("ScreenGui")
                screen.Name = "DawnsSCPG"
                screen.ResetOnSpawn = false
                screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
            end

            local box = Instance.new("BoxHandleAdornment")
            box.Name = "PocketExit"
            box.Adornee = part
            box.AlwaysOnTop = true
            box.ZIndex = 5
            box.Transparency = 0.4
            box.Size = part.Size
            box.Parent = screen

            local label = Instance.new("BillboardGui")
            label.Name = "PocketExitLabel"
            label.Adornee = part
            label.AlwaysOnTop = true
            label.Size = UDim2.fromOffset(120, 30)
            label.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 1.5, 0)
            label.Parent = screen

            local text = Instance.new("TextLabel")
            text.BackgroundTransparency = 1
            text.Size = UDim2.fromScale(1, 1)
            text.Text = "EXIT"
            text.TextSize = 18
            text.Font = Enum.Font.GothamBold
            text.TextStrokeTransparency = 0.3
            text.Parent = label

            mark = {Box = box, Label = label, Text = text}
            marks[part] = mark
        end

        local color = FromHex(settings.ExitColor, DEFAULT_EXIT_COLOR)

        mark.Box.Color3 = color
        mark.Text.TextColor3 = color
    end

    local function Update()
        local pocket = PocketModel()

        if not pocket or not IsInside(pocket) then
            Clear()
            return
        end

        local seen = {}

        for _, part in ipairs(pocket:GetDescendants()) do
            if part.Name == "Exit" and part:IsA("BasePart") then
                Mark(part)
                seen[part] = true
            end
        end

        for part in pairs(marks) do
            if not seen[part] or not part.Parent then
                local mark = marks[part]

                marks[part] = nil
                pcall(function() mark.Box:Destroy() end)
                pcall(function() mark.Label:Destroy() end)
            end
        end
    end

    local function Stop()
        on = false
        Clear()

        if screen then
            screen:Destroy()
            screen = nil
        end
    end

    tab:AddModule({
        Id = "ESP.PocketExit",
        Name = "ESP: Pocket dimension exit",

        OnEnable = function()
            on = true

            task.spawn(function()
                while on do
                    local ok, err = pcall(Update)

                    if not ok then
                        Dawn.Log("Warning", "Pocket exit ESP: " .. tostring(err))
                    end

                    task.wait(SCAN_INTERVAL)
                end
            end)
        end,

        OnDisable = Stop
    })

    tab:Add(Stop)

    -- Page -----------------------------------------------------------------------

    local page = tab:AddTop("ESP", "ESP")
    local list = ui.ScrollPage(page, "SCPGESPList")
    local section = ui.Section(list, "ESP", 1, "SCPG.ESP", true)

    tab:CreateModuleRow("ESP.PocketExit", section, {Text = "Pocket dimension exit", LayoutOrder = 1})

    ui.Toggle(section, "Only show while I'm in the pocket dimension", settings, "OnlyInside", 2, Save)

    local picker = GUI.CreateWidget("ColorPicker", section, {
        Name = "ExitColor",
        Text = "Exit color",
        Value = FromHex(settings.ExitColor, DEFAULT_EXIT_COLOR),
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 3
    })

    picker.OnChanged:Connect(function(color)
        settings.ExitColor = color:ToHex()
        Save()
    end)

    ui.Label(section, "For players, use Universal > ESP chams: this game's teams (SCP / Guard / MTF) "
        .. "give each side its own color. Silent aim and SCP tricks are on the Combat page.",
        4, {Faded = true, Height = 48})

    local holderAlive = true

    -- Combat / SCP tricks ------------------------------------------------------------
    -- From the client code (PlayerScripts.SCP_Detection / GunClient):
    --   173Detect:FireServer(scp173) is sent every 0.1s by anyone who has 173's head on screen
    --     within 80 studs with nothing in the way. The server freezes 173 on that word alone.
    --   096Trigger:FireServer(scp096) + 096LoSReport:FireServer(false, scp096) are sent when you
    --     look at 096's face within 60 studs: that's what enrages it.
    --   GunShot:FireServer("shoot", buf, hitPlayers, hitParts): buf = u8 count, f32 origin xyz,
    --     then f32 xyz per pellet. The client decides what each pellet hit.

    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local Events = ReplicatedStorage:WaitForChild("Events", 10)

    if settings.Freeze173 == nil then settings.Freeze173 = false end
    if type(settings.FreezeRange) ~= "number" then settings.FreezeRange = 80 end
    if settings.Safe096 == nil then settings.Safe096 = false end
    if settings.SilentAim == nil then settings.SilentAim = false end
    if settings.AimDebug == nil then settings.AimDebug = false end
    if type(settings.AimFov) ~= "number" then settings.AimFov = 200 end
    if settings.AimHead == nil then settings.AimHead = true end
    if settings.AimVisible == nil then settings.AimVisible = true end

    local ENEMIES = {Guard = {SCP = true}, MTF = {SCP = true}, SCP = {Guard = true, MTF = true}}

    local function TeamName(p) return p.Team and p.Team.Name or "" end

    -- Keep SCP-173 frozen: report it as seen while it's in range, whether or not you're looking.
    task.spawn(function()
        while holderAlive ~= false do
            task.wait(0.1)
            if settings.Freeze173 and Events and TeamName(LocalPlayer) ~= "SCP" then
                local char = LocalPlayer.Character
                local cam = Workspace.CurrentCamera
                local detect = Events:FindFirstChild("173Detect")
                if char and detect then
                    for _, m in ipairs(Workspace:GetChildren()) do
                        if m.Name == "SCP-173" and m ~= char then
                            local head = m:FindFirstChild("Head")
                            if head and (cam.CFrame.Position - head.Position).Magnitude <= settings.FreezeRange then
                                detect:FireServer(m)
                            end
                        end
                    end
                end
            end
        end
    end)
    tab:Add(function() holderAlive = false end)

    -- Silent aim target: enemy closest to the cursor inside the circle.
    local aimParams = RaycastParams.new()
    aimParams.FilterType = Enum.RaycastFilterType.Exclude

    local function PickTarget()
        local cam = Workspace.CurrentCamera
        local mouse = UserInputService:GetMouseLocation()
        local mine = TeamName(LocalPlayer)
        local best, bestD
        for _, p in ipairs(Players:GetPlayers()) do
            local c = p.Character
            local hum = c and c:FindFirstChildOfClass("Humanoid")
            if p ~= LocalPlayer and hum and hum.Health > 0 and ENEMIES[mine] and ENEMIES[mine][TeamName(p)] then
                local part = (settings.AimHead and c:FindFirstChild("Head")) or c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Torso")
                if part then
                    local sp, on = cam:WorldToViewportPoint(part.Position)
                    local d = (Vector2.new(sp.X, sp.Y) - mouse).Magnitude
                    if on and d <= settings.AimFov and (not bestD or d < bestD) then
                        local ok = true
                        if settings.AimVisible then
                            aimParams.FilterDescendantsInstances = {LocalPlayer.Character, c}
                            ok = Workspace:Raycast(cam.CFrame.Position, part.Position - cam.CFrame.Position, aimParams) == nil
                        end
                        if ok then best, bestD = {Player = p, Part = part}, d end
                    end
                end
            end
        end
        return best
    end

    -- The target is picked on OUR thread (the loop below), not inside the hook. Potassium blocks
    -- heavy Instance work (raycasts, camera, mouse) on the game's fire thread with a "lacking
    -- capability" error, which broke firing. The hook only reads this snapshot and writes data.
    local silentTarget = nil -- {Player = Player, Part = Instance, Pos = Vector3}
    local targetLoop = RunService.Heartbeat:Connect(function()
        if not settings.SilentAim then silentTarget = nil return end
        local ok, t = pcall(PickTarget)
        if ok and t and t.Part and t.Part.Parent then
            silentTarget = {Player = t.Player, Part = t.Part, Pos = t.Part.Position}
        else
            silentTarget = nil
        end
    end)
    tab:Add(function() targetLoop:Disconnect() end)

    -- One __namecall hook: drops 096's trigger reports, and points shots at the target.
    local hookAlive = true
    tab:Add(function() hookAlive = false end)
    if Events and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local trigger, los, gun = Events:FindFirstChild("096Trigger"), Events:FindFirstChild("096LoSReport"), Events:FindFirstChild("GunShot")
        local old
        local function handler(self, ...)
            if not hookAlive or (self ~= trigger and self ~= los and self ~= gun) then
                return old(self, ...)
            end
            if getnamecallmethod() ~= "FireServer" or (type(checkcaller) == "function" and checkcaller()) then return old(self, ...) end
            if (self == trigger or self == los) and settings.Safe096 then
                return nil
            end
            if self == gun and settings.SilentAim then
                -- Shoot format (2026-12-31 update): no more buffer. Two shapes:
                --   normal gun:   ("shoot", originPos, {hitPositions}, {hitPlayers}, {hitParts})
                --   flamethrower: ("shoot", hitPosition)
                -- We point every hit entry at the target. The tables are mutated in place (pure
                -- assignment, no Instance methods, safe on the game's thread); the single-position
                -- flame shot is re-sent with the target position.
                local kind, a2, a3, a4, a5 = ...
                local target = silentTarget
                if kind == "shoot" and target then
                    if type(a3) == "table" then
                        local ok = pcall(function()
                            for i = 1, #a3 do
                                a3[i] = target.Pos
                                if type(a4) == "table" then a4[i] = target.Player end
                                if type(a5) == "table" then a5[i] = target.Part end
                            end
                        end)
                        if settings.AimDebug then
                            Dawn.Log("Event", ("[SCPG aim] shoot(multi): pellets=%s ok=%s target=yes"):format(tostring(#a3), tostring(ok)))
                        end
                        return old(self, ...)
                    elseif typeof(a2) == "Vector3" then
                        if settings.AimDebug then Dawn.Log("Event", "[SCPG aim] shoot(single): target=yes") end
                        return old(self, "shoot", target.Pos)
                    end
                elseif kind == "shoot" and settings.AimDebug then
                    Dawn.Log("Event", ("[SCPG aim] shoot: target=none (a3=%s a2=%s)"):format(type(a3), typeof(a2)))
                end
            end
            return old(self, ...)
        end
        old = hookmetamethod(game, "__namecall", type(newcclosure) == "function" and newcclosure(handler) or handler)
    end

    -- Aim circle
    local fov
    local fovConn = RunService.RenderStepped:Connect(function()
        if not settings.SilentAim then
            if fov then fov.Visible = false end
            return
        end
        if not fov or not fov.Parent then
            local sg = Instance.new("ScreenGui")
            sg.Name = "DawnsSCPGFov"
            sg.IgnoreGuiInset = true
            sg.ResetOnSpawn = false
            sg.Parent = Dawn.GuiData.Screen:GetInstance().Parent
            fov = Instance.new("Frame")
            fov.BackgroundTransparency = 1
            fov.AnchorPoint = Vector2.new(0.5, 0.5)
            fov.Parent = sg
            Instance.new("UICorner", fov).CornerRadius = UDim.new(1, 0)
            local st = Instance.new("UIStroke", fov)
            st.Color = Color3.new(1, 1, 1)
            st.Transparency = 0.5
            tab:Add(function() sg:Destroy() end)
        end
        local m = UserInputService:GetMouseLocation()
        fov.Visible = true
        fov.Size = UDim2.fromOffset(settings.AimFov * 2, settings.AimFov * 2)
        fov.Position = UDim2.fromOffset(m.X, m.Y)
    end)
    tab:Add(function() fovConn:Disconnect() end)

    -- SCP-173 teleport range + SCP-106 portal/trap ESP ------------------------------------
    -- From SCP173Controls: 173 can teleport to any Floor-tagged spot, or onto a player (a kill),
    -- within 40 studs measured in 3D (so floors above/below count), only while it's being
    -- watched, with a 3s cooldown. Onto a player needs that player standing on a Floor part.

    local CollectionService = game:GetService("CollectionService")
    local TELEPORT_RANGE = 40
    -- Leniency: 173 teleports to within TELEPORT_RANGE, then its body + yours can still touch, so
    -- you're in danger a bit past the exact radius (edge teleport + reach).
    local KILL_LENIENCY = 6

    if settings.Range173 == nil then settings.Range173 = true end
    if settings.Esp106 == nil then settings.Esp106 = true end

    local espGui = Instance.new("Folder")
    espGui.Name = "DawnsSCPGEsp"
    espGui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() espGui:Destroy() end)

    local rayDown = RaycastParams.new()
    rayDown.FilterType = Enum.RaycastFilterType.Exclude

    local function OnFloor(char)
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not root then return false end
        rayDown.FilterDescendantsInstances = {char}
        local hit = Workspace:Raycast(root.Position, Vector3.new(0, -5, 0), rayDown)
        return hit ~= nil and CollectionService:HasTag(hit.Instance, "Floor")
    end

    local rings = {} -- [scp173 model] = {Disc, Label, Text}

    -- Where 173's floor is, so the circle sits on the ground it's standing on.
    local function FloorUnder(root)
        rayDown.FilterDescendantsInstances = {root.Parent}
        local hit = Workspace:Raycast(root.Position, Vector3.new(0, -60, 0), rayDown)
        return hit and hit.Position.Y or (root.Position.Y - 3)
    end

    local function Ring(model, root)
        local r = rings[model]
        if r then return r end
        -- A flat translucent disc on the ground (filled cylinder, thin), radius = teleport range.
        local disc = Instance.new("CylinderHandleAdornment")
        disc.Adornee = root
        disc.Radius = TELEPORT_RANGE
        disc.Height = 0.2
        disc.Angle = 360
        disc.AlwaysOnTop = false
        disc.ZIndex = 1
        disc.Transparency = 0.6
        disc.Parent = espGui
        local b = Instance.new("BillboardGui")
        b.Adornee = root
        b.AlwaysOnTop = true
        b.Size = UDim2.fromOffset(200, 30)
        b.StudsOffset = Vector3.new(0, 5, 0)
        b.Parent = espGui
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = UDim2.fromScale(1, 1)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 14
        t.TextStrokeTransparency = 0.3
        t.Parent = b
        r = {Disc = disc, Label = b, Text = t}
        rings[model] = r
        return r
    end

    local function DropRing(model)
        local r = rings[model]
        if r then r.Disc:Destroy() r.Label:Destroy() rings[model] = nil end
    end

    local trapTags = {} -- [instance] = billboard
    local function IsPortalOrTrap(inst)
        if not (inst:IsA("BasePart") or inst:IsA("Model")) then return nil end
        local n = inst.Name:lower()
        if n:find("pocket") or n:find("teleportbutton") then return nil end
        if n:find("trap") then return "106 TRAP", Color3.fromRGB(255, 140, 40) end
        if n:find("portal") or n:find("sludge") then return "106 PORTAL", Color3.fromRGB(170, 80, 255) end
        return nil
    end

    local candidates = {}
    local function Consider(inst)
        if IsPortalOrTrap(inst) then candidates[inst] = true end
    end
    task.spawn(function()
        for i, d in ipairs(Workspace:GetDescendants()) do
            Consider(d)
            if i % 4000 == 0 then task.wait() end
        end
    end)
    local addConn = Workspace.DescendantAdded:Connect(Consider)
    local remConn = Workspace.DescendantRemoving:Connect(function(d)
        candidates[d] = nil
        if trapTags[d] then trapTags[d]:Destroy() trapTags[d] = nil end
    end)
    tab:Add(function() addConn:Disconnect() remConn:Disconnect() end)

    local espAcc = 0
    local espConn = RunService.Heartbeat:Connect(function(dt)
        espAcc = espAcc + dt
        if espAcc < 0.1 then return end
        espAcc = 0

        -- 173 rings
        local keep = {}
        local me = LocalPlayer.Character
        local myRoot = me and me:FindFirstChild("HumanoidRootPart")
        if settings.Range173 then
            local meOnFloor = OnFloor(me)
            for _, m in ipairs(Workspace:GetChildren()) do
                if m.Name == "SCP-173" and m ~= me then
                    local hum = m:FindFirstChildOfClass("Humanoid")
                    local root = m:FindFirstChild("HumanoidRootPart") or (hum and hum.RootPart) or m.PrimaryPart
                    if root then
                        keep[m] = true
                        local r = Ring(m, root)
                        -- drop the disc onto the floor 173 is standing on
                        local floorY = FloorUnder(root)
                        r.Disc.CFrame = CFrame.new(0, (floorY + 0.1) - root.Position.Y, 0) * CFrame.Angles(math.rad(90), 0, 0)

                        local d = myRoot and (myRoot.Position - root.Position).Magnitude or math.huge
                        -- danger = it can teleport within reach of you (3D range + leniency) and you're
                        -- on a floor it can appear on. Leniency catches edge-of-range kills.
                        local danger = d <= (TELEPORT_RANGE + KILL_LENIENCY) and meOnFloor
                        local color = danger and Color3.fromRGB(255, 45, 45) or Color3.fromRGB(70, 230, 90)
                        r.Disc.Color3 = color
                        r.Disc.Transparency = danger and 0.45 or 0.6
                        r.Text.TextColor3 = color
                        r.Text.Text = string.format("173 · %dm%s", math.floor(d),
                            danger and "  CAN KILL YOU" or "")
                    end
                end
            end
        end
        for m in pairs(rings) do
            if not keep[m] or not m.Parent then DropRing(m) end
        end

        -- 106 portals/traps
        for inst in pairs(candidates) do
            local want = settings.Esp106 and inst.Parent
            if want and not trapTags[inst] then
                local label, color = IsPortalOrTrap(inst)
                local b = Instance.new("BillboardGui")
                b.Adornee = inst
                b.AlwaysOnTop = true
                b.Size = UDim2.fromOffset(140, 26)
                b.StudsOffset = Vector3.new(0, 3, 0)
                b.Parent = espGui
                local t = Instance.new("TextLabel")
                t.BackgroundTransparency = 1
                t.Size = UDim2.fromScale(1, 1)
                t.Font = Enum.Font.GothamBold
                t.TextSize = 14
                t.TextColor3 = color
                t.TextStrokeTransparency = 0.3
                t.Text = label
                t.Parent = b
                local h = Instance.new("Highlight")
                h.Adornee = inst
                h.FillColor, h.OutlineColor = color, color
                h.FillTransparency = 0.6
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.Parent = b
                trapTags[inst] = b
            elseif not want and trapTags[inst] then
                trapTags[inst]:Destroy()
                trapTags[inst] = nil
            end
        end
    end)
    tab:Add(function() espConn:Disconnect() end)

    -- Strip the game's own SCP outline (the "HighlightEnemy" it sticks on enemy SCPs), so only
    -- Dawn's chams show. Disabled (not destroyed) and re-applied, restored when turned off.
    if settings.StripGameEsp == nil then settings.StripGameEsp = false end
    local strippedHighlights = {}
    local function StripPass()
        for _, inst in ipairs(Workspace:GetDescendants()) do
            if inst:IsA("Highlight") and inst.Name == "HighlightEnemy" and inst.Enabled then
                strippedHighlights[inst] = true
                inst.Enabled = false
            end
        end
    end
    local stripAdded = Workspace.DescendantAdded:Connect(function(inst)
        if settings.StripGameEsp and inst:IsA("Highlight") and inst.Name == "HighlightEnemy" then
            strippedHighlights[inst] = true
            inst.Enabled = false
        end
    end)
    tab:Add(function()
        stripAdded:Disconnect()
        for h in pairs(strippedHighlights) do if h.Parent then pcall(function() h.Enabled = true end) end end
    end)
    task.spawn(function()
        while holderAlive ~= false do
            if settings.StripGameEsp then pcall(StripPass) end
            task.wait(0.5)
        end
    end)

    ui.Toggle(section, "SCP-173 teleport range (red = it can teleport onto you)", settings, "Range173", 5, Save)
    ui.Toggle(section, "SCP-106 portals and traps", settings, "Esp106", 6, Save)
    ui.Toggle(section, "Strip the game's SCP outline (show only Dawn chams)", settings, "StripGameEsp", 7, function()
        Save()
        if settings.StripGameEsp then
            pcall(StripPass)
        else
            for h in pairs(strippedHighlights) do if h.Parent then pcall(function() h.Enabled = true end) end end
            table.clear(strippedHighlights)
        end
    end)
    ui.Label(section, "173's range is a flat circle on its floor: green normally, red when it can teleport to you (with a little edge leniency).",
        8, {Faded = true, Height = 44})


    local combatPage = tab:AddTop("Combat", "Combat")
    local combatList = ui.ScrollPage(combatPage, "SCPGCombatList")

    local guns = ui.Section(combatList, "Guns", 1, "SCPG.Guns", true)
    ui.Toggle(guns, "Silent aim (shots hit the enemy nearest your cursor)", settings, "SilentAim", 1, Save)
    ui.Slider(guns, "Aim circle size (px)", settings, "AimFov", 2, {Min = 30, Max = 800}, Save)
    ui.Toggle(guns, "Aim for the head", settings, "AimHead", 3, Save)
    ui.Toggle(guns, "Only targets with nothing in the way", settings, "AimVisible", 4, Save)
    ui.Toggle(guns, "Debug: log each shot (Settings > Console)", settings, "AimDebug", 5, Save)
    ui.Label(guns, "Your gun tells the server what each pellet hit, so this rewrites that to the target. "
        .. "Enemies follow the game's own rule: Guard/MTF vs SCP.", 6, {Faded = true, Height = 44})

    local scps = ui.Section(combatList, "SCPs (as Guard / MTF)", 2, "SCPG.SCPs", true)
    ui.Toggle(scps, "Keep SCP-173 frozen while it's in range (even behind you)", settings, "Freeze173", 1, Save)
    ui.Slider(scps, "173 freeze range (studs)", settings, "FreezeRange", 2, {Min = 20, Max = 300, TypeMax = 2000}, Save)
    ui.Toggle(scps, "Look at SCP-096 safely (never sends the trigger)", settings, "Safe096", 3, Save)
    ui.Label(scps, "The game normally only counts 173 as watched within 80 studs; past that, the server may "
        .. "ignore it. 096 enrages from your client's report, so blocking it means looking can't trigger it.",
        4, {Faded = true, Height = 58})


    -- Extras for Other > Tools (dumps + recordings)

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "SCPG",
            Keywords = {"Portal", "Pocket", "Dimension", "Field", "Teleport", "106", "173", "Sludge", "SCPName", "Cloak"},
            NeverCollapse = {"Exit", "KillBrick", "PocketDimensionTeleport"}
        }))
    end
end
