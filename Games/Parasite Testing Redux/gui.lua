-- Dawn's Scriptbase
-- Games/Parasite Testing Redux/gui.lua
--
-- From the client code (each gun's GunScript_Local + the bullet module):
--   A hit sends ReplicatedStorage.InflictTarget:InvokeServer(tool, attacker, targetHumanoid,
--     targetRoot, damage, misc, critical, hitPart, gore). The damage number comes from the client.
--   Each shot sends VisualizeBullet:FireServer(tool, handle, direction, firePoint).
--   Ammo: the gun keeps Value (mag) / Value2 (reserve) locally and reports them with
--     GunScript_Server.ChangeMagAndAmmo:FireServer(mag, reserve). Reload refills from the gun's
--     Setting module (AmmoPerMag, ReloadTime, LimitedAmmoEnabled).
--   Players: team Researchers / Infected; character has Infected and Puppet BoolValues.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local KINDS = {
    {Id = "Human", Name = "Humans", Color = Color3.fromRGB(80, 170, 255)},
    {Id = "Infected", Name = "Infected", Color = Color3.fromRGB(120, 255, 90)},
    {Id = "Puppeteer", Name = "Puppeteers", Color = Color3.fromRGB(255, 60, 200)},
    {Id = "Parasite", Name = "Parasites", Color = Color3.fromRGB(255, 70, 50)},
}

return function(tab)
    local Dawn = tab.Dawn
    local GUI = tab.GUI
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("ParasiteTesting")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {
        EspHuman = false, EspInfected = true, EspPuppeteer = true, EspParasite = true,
        EspNames = true, SilentAim = false, AimFov = 200, AimHead = true, AimParasites = true,
        DamageMult = 1, InfAmmo = false
    })
    if type(settings.KindColors) ~= "table" then settings.KindColors = {} end
    if type(settings.TypeColors) ~= "table" then settings.TypeColors = {} end

    -- Colours: each kind has a default; any kind, and any parasite type (by name), can be
    -- switched to "Use custom" with its own colour.
    local DEFAULT = {}
    for _, k in ipairs(KINDS) do DEFAULT[k.Id] = k.Color end

    local function Hex(hex, fallback)
        local ok, c = pcall(Color3.fromHex, tostring(hex or ""))
        return ok and c or fallback
    end

    local function ColorFor(kind, model)
        if kind == "Parasite" and model then
            local t = settings.TypeColors[model.Name]
            if t and t.Custom then return Hex(t.Color, DEFAULT.Parasite) end
        end
        local k = settings.KindColors[kind]
        if k and k.Custom then return Hex(k.Color, DEFAULT[kind]) end
        return DEFAULT[kind]
    end

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "ParasiteMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Parasite] " .. msg) end
    local alive = true
    tab:Add(function() alive = false end)

    -- Who is what -------------------------------------------------------------------------
    local function KindOf(model)
        local player = Players:GetPlayerFromCharacter(model)
        if player then
            local puppet = model:FindFirstChild("Puppet")
            if puppet and puppet.Value then return "Puppeteer", player end
            local infected = model:FindFirstChild("Infected")
            if (infected and infected.Value) or (player.Team and player.Team.Name == "Infected") then
                return "Infected", player
            end
            return "Human", player
        end
        if model:FindFirstChildOfClass("Humanoid") then return "Parasite", nil end
        return nil
    end

    local function Candidates()
        local out = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character then table.insert(out, p.Character) end
        end
        -- NPCs: any humanoid model in the workspace that isn't a player (parasites).
        for _, m in ipairs(Workspace:GetChildren()) do
            if m:IsA("Model") and not Players:GetPlayerFromCharacter(m) and m:FindFirstChildOfClass("Humanoid") then
                table.insert(out, m)
            end
        end
        local folder = Workspace:FindFirstChild("Parasites")
        for _, m in ipairs(folder and folder:GetChildren() or {}) do
            if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(out, m) end
        end
        return out
    end

    -- ESP (Dawn chams: no Highlight limit) ------------------------------------------------
    local espGui = Instance.new("ScreenGui")
    espGui.Name = "DawnsParasiteEsp"
    espGui.ResetOnSpawn = false
    espGui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() espGui:Destroy() end)

    local tags = {} -- [model] = {Chams, Label, Text, Kind}
    local onParasiteType -- set by the colours UI: adds a row the first time a parasite type is seen
    local function Drop(model)
        local t = tags[model]
        if t then
            pcall(function() t.Chams:Destroy() end)
            t.Label:Destroy()
            tags[model] = nil
        end
    end
    tab:Add(function() for m in pairs(tags) do Drop(m) end end)

    local function NewChams(model)
        if Dawn.Chams then return Dawn.Chams.new(model) end
        local h = Instance.new("Highlight")
        h.Adornee = model
        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        h.Parent = espGui
        return h
    end

    local acc = 0
    local espLoop = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.2 then return end
        acc = 0
        local keep = {}
        local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        for _, model in ipairs(Candidates()) do
            local kind = KindOf(model)
            local hum = model:FindFirstChildOfClass("Humanoid")
            if kind and settings["Esp" .. kind] and hum and hum.Health > 0 then
                keep[model] = true
                local color = ColorFor(kind, model)
                if kind == "Parasite" and onParasiteType then onParasiteType(model.Name) end
                local t = tags[model]
                if t and t.Kind ~= kind then Drop(model) t = nil end
                if not t then
                    local chams = NewChams(model)
                    chams.FillColor, chams.OutlineColor = color, color
                    chams.FillTransparency, chams.OutlineTransparency = 0.55, 0
                    chams.Enabled = true
                    local b = Instance.new("BillboardGui")
                    b.AlwaysOnTop = true
                    b.Size = UDim2.fromOffset(200, 22)
                    b.StudsOffset = Vector3.new(0, 3.5, 0)
                    b.Adornee = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
                    b.Parent = espGui
                    local l = Instance.new("TextLabel")
                    l.BackgroundTransparency = 1
                    l.Size = UDim2.fromScale(1, 1)
                    l.Font = Enum.Font.GothamBold
                    l.TextSize = 13
                    l.TextColor3 = color
                    l.TextStrokeTransparency = 0.3
                    l.Parent = b
                    t = {Chams = chams, Label = b, Text = l, Kind = kind}
                    tags[model] = t
                end
                t.Label.Enabled = settings.EspNames
                t.Chams.FillColor, t.Chams.OutlineColor = color, color
                t.Text.TextColor3 = color
                local root = model:FindFirstChild("HumanoidRootPart")
                local d = (root and myRoot) and math.floor((root.Position - myRoot.Position).Magnitude) or 0
                t.Text.Text = string.format("%s · %s · %dhp · %dm", model.Name, kind, math.floor(hum.Health), d)
            end
        end
        for m in pairs(tags) do
            if not keep[m] or not m.Parent then Drop(m) end
        end
    end)
    tab:Add(function() espLoop:Disconnect() end)

    -- Silent aim target ---------------------------------------------------------------------
    local function IsEnemy(kind)
        local mineInfected = LocalPlayer.Team and LocalPlayer.Team.Name == "Infected"
        if mineInfected then return kind == "Human" end
        if kind == "Parasite" then return settings.AimParasites end
        return kind == "Infected" or kind == "Puppeteer"
    end

    local aimParams = RaycastParams.new()
    aimParams.FilterType = Enum.RaycastFilterType.Exclude

    local function PickTarget()
        local cam = Workspace.CurrentCamera
        local mouse = UserInputService:GetMouseLocation()
        local best, bestD
        for _, model in ipairs(Candidates()) do
            local kind, player = KindOf(model)
            local hum = model:FindFirstChildOfClass("Humanoid")
            if kind and IsEnemy(kind) and hum and hum.Health > 0 then
                local part = (settings.AimHead and model:FindFirstChild("Head")) or model:FindFirstChild("HumanoidRootPart")
                if part then
                    local sp, on = cam:WorldToViewportPoint(part.Position)
                    local d = (Vector2.new(sp.X, sp.Y) - mouse).Magnitude
                    if on and d <= settings.AimFov and (not bestD or d < bestD) then
                        best, bestD = {Model = model, Humanoid = hum, Part = part,
                            Root = model:FindFirstChild("HumanoidRootPart") or part}, d
                    end
                end
            end
        end
        return best
    end

    -- Hooks: damage multiplier + silent aim -------------------------------------------------
    -- Real hits: the target fields get swapped to the silent-aim target, damage multiplied.
    -- Misses: each shot (VisualizeBullet) waits briefly; if no real hit was sent, one is sent
    -- for the target, reusing the last real hit's extra fields (misc/critical/gore).
    local inflict = ReplicatedStorage:FindFirstChild("InflictTarget")
    local bullet = ReplicatedStorage:FindFirstChild("VisualizeBullet")
    local template -- {misc, critical, gore}
    local lastRealHit = 0

    local function GunDamage(tool, headshot)
        local setting = tool and tool:FindFirstChild("Setting")
        local ok, data = pcall(require, setting)
        local base = (ok and type(data) == "table" and data.BaseDamage) or 10
        local mult = (ok and type(data) == "table" and data.HeadshotDamageMultiplier) or 1
        return headshot and base * mult or base
    end

    if inflict and bullet and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local old
        local function handler(self, ...)
            if not alive or (self ~= inflict and self ~= bullet) or (type(checkcaller) == "function" and checkcaller()) then
                return old(self, ...)
            end
            local method = getnamecallmethod()
            if self == inflict and method == "InvokeServer" then
                local args = table.pack(...)
                lastRealHit = os.clock()
                template = {args[6], args[7], args[9]}
                if settings.SilentAim then
                    local ok, target = pcall(PickTarget)
                    if ok and target then
                        args[3], args[4], args[8] = target.Humanoid, target.Root, target.Part
                    end
                end
                if type(args[5]) == "number" then args[5] = args[5] * settings.DamageMult end
                return old(self, table.unpack(args, 1, args.n))
            elseif self == bullet and method == "FireServer" and settings.SilentAim then
                local tool = ...
                local shotAt = os.clock()
                task.delay(0.15, function()
                    if lastRealHit >= shotAt or not template then return end
                    local ok, target = pcall(PickTarget)
                    if not (ok and target) then return end
                    local dmg = GunDamage(tool, target.Part.Name == "Head") * settings.DamageMult
                    pcall(inflict.InvokeServer, inflict, tool, LocalPlayer, target.Humanoid, target.Root, dmg,
                        template[1], template[2], target.Part, template[3])
                end)
            end
            return old(self, ...)
        end
        old = hookmetamethod(game, "__namecall", type(newcclosure) == "function" and newcclosure(handler) or handler)
    end

    -- Infinite ammo: edit every gun's settings table (found in memory): no limit, huge mag,
    -- instant reload. Takes effect from your next reload.
    local savedGuns = {}
    task.spawn(function()
        while alive do
            task.wait(1)
            if type(getgc) == "function" then
                if settings.InfAmmo then
                    for _, v in ipairs(getgc(true)) do
                        if type(v) == "table" and rawget(v, "AmmoPerMag") and rawget(v, "BaseDamage") and rawget(v, "FireRate") then
                            if not savedGuns[v] then
                                savedGuns[v] = {v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled}
                            end
                            v.AmmoPerMag = 9999
                            v.ReloadTime = 0
                            v.LimitedAmmoEnabled = false
                        end
                    end
                else
                    for v, s in pairs(savedGuns) do
                        v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled = s[1], s[2], s[3]
                        savedGuns[v] = nil
                    end
                end
            end
        end
    end)
    tab:Add(function()
        for v, s in pairs(savedGuns) do v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled = s[1], s[2], s[3] end
    end)

    -- FOV circle
    local fov = Instance.new("Frame")
    fov.BackgroundTransparency = 1
    fov.AnchorPoint = Vector2.new(0.5, 0.5)
    fov.Visible = false
    local fovGui = Instance.new("ScreenGui")
    fovGui.IgnoreGuiInset = true
    fovGui.ResetOnSpawn = false
    fovGui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    fov.Parent = fovGui
    Instance.new("UICorner", fov).CornerRadius = UDim.new(1, 0)
    local st = Instance.new("UIStroke", fov)
    st.Color = Color3.new(1, 1, 1)
    st.Transparency = 0.5
    local fovConn = RunService.RenderStepped:Connect(function()
        fov.Visible = settings.SilentAim
        if settings.SilentAim then
            local m = UserInputService:GetMouseLocation()
            fov.Size = UDim2.fromOffset(settings.AimFov * 2, settings.AimFov * 2)
            fov.Position = UDim2.fromOffset(m.X, m.Y)
        end
    end)
    tab:Add(function() fovConn:Disconnect() fovGui:Destroy() end)

    -- UI ---------------------------------------------------------------------------------------
    local esp = ui.Section(list, "ESP", 1, "Parasite.Esp", true)
    for i, k in ipairs(KINDS) do
        ui.Toggle(esp, k.Name, settings, "Esp" .. k.Id, i, Save)
    end
    ui.Toggle(esp, "Name, health and distance labels", settings, "EspNames", 5, Save)
    ui.Label(esp, "Blue humans · green infected · pink puppeteers · red parasites. Uses Dawn chams, so "
        .. "there's no limit on how many show.", 6, {Faded = true, Height = 30})

    -- Colour rows: "Use default / Use custom" dropdown + colour picker (+ reset button).
    local function ColorRow(parent, title, store, key, default, order)
        local entry = store[key]
        if type(entry) ~= "table" then entry = {Custom = false} store[key] = entry end

        local holder = Instance.new("Frame")
        holder.BackgroundTransparency = 1
        holder.Size = UDim2.new(1, 0, 0, 0)
        holder.AutomaticSize = Enum.AutomaticSize.Y
        holder.LayoutOrder = order
        holder.Parent = parent
        local layout = Instance.new("UIListLayout", holder)
        layout.Padding = UDim.new(0, 4)
        layout.SortOrder = Enum.SortOrder.LayoutOrder

        local mode = GUI.CreateWidget("Dropdown", holder, {
            Name = "Mode", LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 34),
            Options = {
                {Text = title .. ": use default color", Value = "Default"},
                {Text = title .. ": use custom color", Value = "Custom"}
            },
            Value = entry.Custom and "Custom" or "Default"
        })
        local picker = GUI.CreateWidget("ColorPicker", holder, {
            Name = "Color", Text = title .. " color", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 34),
            Value = Hex(entry.Color, default)
        })
        local reset = GUI.CreateWidget("Button", holder, {
            Name = "UseDefault", Text = "Use Default Color", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 30)
        })

        local function Refresh()
            picker:GetInstance().Visible = entry.Custom == true
            reset:GetInstance().Visible = entry.Custom == true
        end

        mode.OnChanged:Connect(function(value)
            entry.Custom = value == "Custom"
            if entry.Custom and not entry.Color then entry.Color = default:ToHex() end
            Refresh()
            Save()
        end)
        picker.OnChanged:Connect(function(color)
            entry.Color = color:ToHex()
            Save()
        end)
        reset.OnClick:Connect(function()
            entry.Custom = false
            entry.Color = nil
            mode:SetValue("Default")
            Refresh()
            Save()
        end)
        Refresh()
    end

    local colors = ui.Section(list, "Colors", 2, "Parasite.Colors", false)
    for i, k in ipairs(KINDS) do
        ColorRow(colors, k.Name, settings.KindColors, k.Id, k.Color, i)
    end

    local typesSection = ui.Section(list, "Parasite type colors", 3, "Parasite.TypeColors", false)
    ui.Label(typesSection, "Each kind of parasite shows up here the first time you see one. 'Use default' "
        .. "follows the Parasites color above.", 0, {Faded = true, Height = 30})
    local typeRows, typeOrder = {}, 0
    onParasiteType = function(name)
        if typeRows[name] then return end
        typeRows[name] = true
        typeOrder = typeOrder + 1
        ColorRow(typesSection, name, settings.TypeColors, name, DEFAULT.Parasite, typeOrder)
    end
    for name in pairs(settings.TypeColors) do onParasiteType(name) end

    local guns = ui.Section(list, "Guns", 4, "Parasite.Guns", true)
    ui.Toggle(guns, "Silent aim", settings, "SilentAim", 1, Save)
    ui.Slider(guns, "Aim circle size (px)", settings, "AimFov", 2, {Min = 30, Max = 800}, Save)
    ui.Toggle(guns, "Aim for the head", settings, "AimHead", 3, Save)
    ui.Toggle(guns, "Also target parasites (NPCs)", settings, "AimParasites", 4, Save)
    ui.Slider(guns, "Damage multiplier", settings, "DamageMult", 5, {Min = 1, Max = 20, Step = 0.5, TypeMax = 1000}, Save)
    ui.Toggle(guns, "Infinite ammo (reload once to apply)", settings, "InfAmmo", 6, Save)
    ui.Label(guns, "Your gun tells the server who it hit and for how much, so silent aim and the "
        .. "multiplier rewrite that. Missed shots get a hit sent for the target once you've landed one real hit.",
        7, {Faded = true, Height = 44})
end
