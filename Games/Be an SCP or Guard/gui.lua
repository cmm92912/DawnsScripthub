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
                local kind, buf, players_, parts = ...
                if kind == "shoot" and type(buffer) == "table" and typeof(buf) == "buffer" and type(players_) == "table" then
                    local okLen, len = pcall(buffer.len, buf)
                    local count = okLen and len >= 13 and buffer.readu8(buf, 0) or 0
                    if count > 0 and len == 13 + 12 * count then
                        local ok, target = pcall(PickTarget)
                        if ok and target then
                            local pos = target.Part.Position
                            for i = 0, count - 1 do
                                local at = 13 + 12 * i
                                buffer.writef32(buf, at, pos.X)
                                buffer.writef32(buf, at + 4, pos.Y)
                                buffer.writef32(buf, at + 8, pos.Z)
                                players_[i + 1] = target.Player
                                if type(parts) == "table" then parts[i + 1] = target.Part end
                            end
                        end
                    end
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

    local combatPage = tab:AddTop("Combat", "Combat")
    local combatList = ui.ScrollPage(combatPage, "SCPGCombatList")

    local guns = ui.Section(combatList, "Guns", 1, "SCPG.Guns", true)
    ui.Toggle(guns, "Silent aim (shots hit the enemy nearest your cursor)", settings, "SilentAim", 1, Save)
    ui.Slider(guns, "Aim circle size (px)", settings, "AimFov", 2, {Min = 30, Max = 800}, Save)
    ui.Toggle(guns, "Aim for the head", settings, "AimHead", 3, Save)
    ui.Toggle(guns, "Only targets with nothing in the way", settings, "AimVisible", 4, Save)
    ui.Label(guns, "Your gun tells the server what each pellet hit, so this rewrites that to the target. "
        .. "Enemies follow the game's own rule: Guard/MTF vs SCP.", 5, {Faded = true, Height = 44})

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
