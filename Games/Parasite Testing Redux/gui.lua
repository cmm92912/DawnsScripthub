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
        InfAmmo = false, FireRateBoost = 1, FullAuto = false, NoRecoil = false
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

    -- Silent aim -------------------------------------------------------------------------
    -- Guns fire real projectiles: the gun asks the camera for a ray through your cursor
    -- (Camera:ScreenPointToRay, plus random spread) and the bullet flies that way. The
    -- server rejects hits/damage it didn't expect, so instead of rewriting hits, this bends
    -- that ray toward the target: the bullet itself flies at them (no spread either).
    if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local old
        local function handler(self, ...)
            if alive and settings.SilentAim and getnamecallmethod() == "ScreenPointToRay"
                and not (type(checkcaller) == "function" and checkcaller())
                and typeof(self) == "Instance" and self == Workspace.CurrentCamera then
                local ok, target = pcall(PickTarget)
                if ok and target then
                    local from = self.CFrame.Position
                    return Ray.new(from, (target.Part.Position - from).Unit)
                end
            end
            return old(self, ...)
        end
        old = hookmetamethod(game, "__namecall", type(newcclosure) == "function" and newcclosure(handler) or handler)
    end

    -- Guns: infinite ammo, fire rate, full auto ------------------------------------------
    -- Ammo: each gun's local mag/reserve only change through its own ChangeMagAndAmmo
    -- OnClientEvent handler, so that handler is called directly with 100k/100k: instant,
    -- no reload needed. Fire rate / auto edit the gun's settings table (found in memory).
    local AMMO = 100000
    local savedGuns = {}

    local function GunTools()
        local out = {}
        for _, holder in ipairs({LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack")}) do
            for _, t in ipairs(holder and holder:GetChildren() or {}) do
                if t:IsA("Tool") and t:FindFirstChild("GunScript_Server") then table.insert(out, t) end
            end
        end
        return out
    end

    task.spawn(function()
        while alive do
            task.wait(0.5)
            if settings.InfAmmo and type(getconnections) == "function" then
                for _, tool in ipairs(GunTools()) do
                    local remote = tool.GunScript_Server:FindFirstChild("ChangeMagAndAmmo")
                    if remote then
                        for _, c in ipairs(getconnections(remote.OnClientEvent)) do
                            if c.Function then pcall(c.Function, AMMO, AMMO) end
                        end
                    end
                end
            end
            if type(getgc) == "function" then
                local want = settings.InfAmmo or settings.FireRateBoost > 1 or settings.FullAuto or settings.NoRecoil
                for _, v in ipairs(want and getgc(true) or {}) do
                    if type(v) == "table" and rawget(v, "AmmoPerMag") and rawget(v, "BaseDamage") and rawget(v, "FireRate") then
                        if not savedGuns[v] then
                            savedGuns[v] = {v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled, v.FireRate, v.Auto,
                                v.CameraRecoilingEnabled, v.Recoil, v.SpreadX, v.SpreadY}
                        end
                        local orig = savedGuns[v]
                        if settings.InfAmmo then
                            v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled = AMMO, 0, false
                        else
                            v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled = orig[1], orig[2], orig[3]
                        end
                        v.FireRate = orig[4] / math.max(1, settings.FireRateBoost)
                        v.Auto = settings.FullAuto or orig[5]
                        -- No recoil: no camera kick, and no spread (the random offset added to each shot).
                        if settings.NoRecoil then
                            v.CameraRecoilingEnabled, v.Recoil, v.SpreadX, v.SpreadY = false, 0, 0, 0
                        else
                            v.CameraRecoilingEnabled, v.Recoil, v.SpreadX, v.SpreadY = orig[6], orig[7], orig[8], orig[9]
                        end
                    end
                end
                if not want then
                    for v, o in pairs(savedGuns) do
                        v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled, v.FireRate, v.Auto = o[1], o[2], o[3], o[4], o[5]
                        v.CameraRecoilingEnabled, v.Recoil, v.SpreadX, v.SpreadY = o[6], o[7], o[8], o[9]
                        savedGuns[v] = nil
                    end
                end
            end
        end
    end)
    tab:Add(function()
        for v, o in pairs(savedGuns) do
            v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled, v.FireRate, v.Auto = o[1], o[2], o[3], o[4], o[5]
            v.CameraRecoilingEnabled, v.Recoil, v.SpreadX, v.SpreadY = o[6], o[7], o[8], o[9]
        end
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

    -- Colour rows: a "Use custom color" switch; the picker only works while it's on.
    -- Each category ends with a "Reset all to default" button that turns every switch off.
    local function ColorRow(parent, title, store, key, default, order, rows)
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

        local switch = GUI.CreateWidget("Switch", holder, {
            Name = "UseCustom", Text = title .. ": use custom color", LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 32), Value = entry.Custom == true
        })
        local picker = GUI.CreateWidget("ColorPicker", holder, {
            Name = "Color", Text = title .. " color", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 34),
            Value = Hex(entry.Color, default)
        })

        local function Refresh()
            -- Off: the picker shows the default colour and can't be changed.
            if not entry.Custom then
                pcall(picker.Close, picker, true)
                pcall(picker.SetValue, picker, default, true)
            end
            pcall(picker.SetEnabled, picker, entry.Custom == true)
        end

        switch.OnChanged:Connect(function(on)
            entry.Custom = on == true
            if entry.Custom then
                if picker.SetValue then pcall(picker.SetValue, picker, Hex(entry.Color, default), true) end
            end
            Refresh()
            Save()
        end)
        picker.OnChanged:Connect(function(color)
            if not entry.Custom then
                -- Locked while the switch is off: snap back to the default.
                if picker.SetValue then pcall(picker.SetValue, picker, default, true) end
                return
            end
            entry.Color = color:ToHex()
            Save()
        end)
        Refresh()

        if rows then
            table.insert(rows, function()
                entry.Custom = false
                if switch.SetValue then pcall(switch.SetValue, switch, false, true) end
                Refresh()
            end)
        end
    end

    local function ResetButton(parent, rows, order)
        local b = GUI.CreateWidget("Button", parent, {
            Name = "ResetAll", Text = "Reset all to default", LayoutOrder = order, Size = UDim2.new(1, 0, 0, 32)
        })
        b.OnClick:Connect(function()
            for _, reset in ipairs(rows) do reset() end
            Save()
        end)
        return b
    end

    local colors = ui.Section(list, "Colors", 2, "Parasite.Colors", false)
    local kindRows = {}
    for i, k in ipairs(KINDS) do
        ColorRow(colors, k.Name, settings.KindColors, k.Id, k.Color, i, kindRows)
    end
    ResetButton(colors, kindRows, 100)

    local typesSection = ui.Section(list, "Parasite type colors", 3, "Parasite.TypeColors", false)
    ui.Label(typesSection, "Each kind of parasite shows up here the first time you see one. With its switch "
        .. "off it uses the Parasites color.", 0, {Faded = true, Height = 30})
    local typeRows, typeResets, typeOrder = {}, {}, 0
    ResetButton(typesSection, typeResets, 100000)
    onParasiteType = function(name)
        if typeRows[name] then return end
        typeRows[name] = true
        typeOrder = typeOrder + 1
        ColorRow(typesSection, name, settings.TypeColors, name, DEFAULT.Parasite, typeOrder, typeResets)
    end
    for name in pairs(settings.TypeColors) do onParasiteType(name) end

    local guns = ui.Section(list, "Guns", 4, "Parasite.Guns", true)
    ui.Toggle(guns, "Silent aim", settings, "SilentAim", 1, Save)
    ui.Slider(guns, "Aim circle size (px)", settings, "AimFov", 2, {Min = 30, Max = 800}, Save)
    ui.Toggle(guns, "Aim for the head", settings, "AimHead", 3, Save)
    ui.Toggle(guns, "Also target parasites (NPCs)", settings, "AimParasites", 4, Save)
    ui.Toggle(guns, "Infinite ammo (100k, instant)", settings, "InfAmmo", 5, Save)
    ui.Slider(guns, "Fire rate boost (x faster)", settings, "FireRateBoost", 6, {Min = 1, Max = 10, Step = 0.5}, Save)
    ui.Toggle(guns, "Full auto (hold to fire)", settings, "FullAuto", 7, Save)
    ui.Toggle(guns, "Remove recoil (no camera kick, no spread)", settings, "NoRecoil", 7, Save)
    ui.Label(guns, "Silent aim bends your shot toward the target, so the bullet really flies at them. "
        .. "Damage can't be raised: the server rejects hits that don't match the gun. Fire rate may get "
        .. "capped by the server too.", 8, {Faded = true, Height = 58})
end
