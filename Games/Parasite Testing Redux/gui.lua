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
        EspNames = true, AimFov = 200, AimHead = true, AimParasites = true,
        FireRateBoost = 3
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
    -- Which gun modules are on (driven by their module switches/keybinds).
    local on = {SilentAim = false, InfAmmo = false, FireRate = false, FullAuto = false, NoRecoil = false}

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
            if alive and on.SilentAim and getnamecallmethod() == "ScreenPointToRay"
                and not (type(checkcaller) == "function" and checkcaller())
                and typeof(self) == "Instance" and self == Workspace.CurrentCamera then
                local held = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
                local ok, target = pcall(PickTarget)
                if held and settings.GunOn and settings.GunOn[held.Name] == false then ok = false end
                if ok and target then
                    local from = self.CFrame.Position
                    return Ray.new(from, (target.Part.Position - from).Unit)
                end
            end
            return old(self, ...)
        end
        old = hookmetamethod(game, "__namecall", type(newcclosure) == "function" and newcclosure(handler) or handler)
    end

    -- Guns: infinite ammo, fire rate, full auto, no recoil --------------------------------
    -- Each is a module (switch + keybind + Toggle/Hold in the row), and each gun can be left out.
    -- Ammo: each gun's mag/reserve only change through its own ChangeMagAndAmmo OnClientEvent
    -- handler, so that handler is called directly with 100k/100k (instant, no reload).
    -- Fire rate / auto / recoil: the gun's own Setting table, found through its GunScript_Local
    -- (getsenv -> a function's upvalues), so it's per gun.
    local INF = math.huge
    if type(settings.GunOn) ~= "table" then settings.GunOn = {} end
    if type(settings.GunRate) ~= "table" then settings.GunRate = {} end -- [gun] = {Custom, Mult}

    local function BoostFor(toolName)
        local g = toolName and settings.GunRate[toolName]
        if g and g.Custom and tonumber(g.Mult) then return math.max(0.1, tonumber(g.Mult)) end
        return math.max(1, settings.FireRateBoost)
    end
    local saved = {} -- [settingTable] = original values

    local function GunTools()
        local out = {}
        for _, holder in ipairs({LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack")}) do
            for _, t in ipairs(holder and holder:GetChildren() or {}) do
                if t:IsA("Tool") and t:FindFirstChild("GunScript_Server") then table.insert(out, t) end
            end
        end
        return out
    end

    local function GunAllowed(tool) return settings.GunOn[tool.Name] ~= false end

    local settingCache = setmetatable({}, {__mode = "k"})
    local function SettingOf(tool)
        if settingCache[tool] then return settingCache[tool] end
        local ls = tool:FindFirstChild("GunScript_Local")
        if not ls or type(getsenv) ~= "function" or not (debug and debug.getupvalues) then return nil end
        local ok, env = pcall(getsenv, ls)
        if not ok or type(env) ~= "table" then return nil end
        for _, fn in pairs(env) do
            if type(fn) == "function" then
                local okUp, ups = pcall(debug.getupvalues, fn)
                for _, v in pairs(okUp and ups or {}) do
                    if type(v) == "table" and rawget(v, "AmmoPerMag") and rawget(v, "FireRate") then
                        settingCache[tool] = v
                        return v
                    end
                end
            end
        end
    end

    local KEYS = {"AmmoPerMag", "ReloadTime", "LimitedAmmoEnabled", "FireRate", "Auto", "CameraRecoilingEnabled", "Recoil", "SpreadX", "SpreadY"}

    local function Apply(v, allowed, toolName)
        if not saved[v] then
            local o = {}
            for _, k in ipairs(KEYS) do o[k] = v[k] end
            saved[v] = o
        end
        local o = saved[v]
        local use = function(flag) return allowed and on[flag] end
        -- Truly infinite, like the MeatGlock: an infinite mag means the gun never reloads
        -- (inf < inf is false) and firing takes inf - 1 = inf.
        if use("InfAmmo") then
            -- Mag size stays normal (an infinite mag size makes shell-by-shell reloads loop forever);
            -- the current ammo is what's infinite, and inf is never below the mag size, so no reload.
            v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled = o.AmmoPerMag, o.ReloadTime, false
        else
            v.AmmoPerMag, v.ReloadTime, v.LimitedAmmoEnabled = o.AmmoPerMag, o.ReloadTime, o.LimitedAmmoEnabled
        end
        local custom = toolName and settings.GunRate[toolName] and settings.GunRate[toolName].Custom
        v.FireRate = (use("FireRate") or (allowed and custom)) and o.FireRate / BoostFor(toolName) or o.FireRate
        v.Auto = use("FullAuto") or o.Auto
        if use("NoRecoil") then
            v.CameraRecoilingEnabled, v.Recoil, v.SpreadX, v.SpreadY = false, 0, 0, 0
        else
            v.CameraRecoilingEnabled, v.Recoil, v.SpreadX, v.SpreadY = o.CameraRecoilingEnabled, o.Recoil, o.SpreadX, o.SpreadY
        end
    end

    local function RestoreAll()
        for v, o in pairs(saved) do
            for _, k in ipairs(KEYS) do v[k] = o[k] end
        end
        table.clear(saved)
    end
    tab:Add(RestoreAll)

    local infListener, infConns = {}, {} -- [tool] = our OnClientEvent listener / its connection
    tab:Add(function() for _, c in pairs(infConns) do pcall(function() c:Disconnect() end) end end)
    local onGunSeen -- set by the UI: adds a per-gun switch the first time a gun shows up

    task.spawn(function()
        while alive do
            task.wait(0.4)
            local tools = GunTools()
            local mapped = 0
            for _, tool in ipairs(tools) do
                if onGunSeen then onGunSeen(tool.Name) end
                local allowed = GunAllowed(tool)
                local v = SettingOf(tool)
                if v then
                    mapped = mapped + 1
                    Apply(v, allowed, tool.Name)
                end
                -- The server sends its own ammo count back (ChangeMagAndAmmo OnClientEvent),
                -- which would undo infinite ammo; listen for that and put inf straight back.
                local wantInf = on.InfAmmo and allowed
                local remote = tool.GunScript_Server:FindFirstChild("ChangeMagAndAmmo")
                if remote and type(getconnections) == "function" then
                    local function SetAmmo(mag, reserve)
                        for _, c in ipairs(getconnections(remote.OnClientEvent)) do
                            if c.Function and c.Function ~= infListener[tool] then pcall(c.Function, mag, reserve) end
                        end
                    end
                    if wantInf and not infListener[tool] then
                        local fn = function(mag)
                            if on.InfAmmo and GunAllowed(tool) and mag ~= INF then
                                task.defer(SetAmmo, INF, INF)
                            end
                        end
                        infListener[tool] = fn
                        infConns[tool] = remote.OnClientEvent:Connect(fn)
                        SetAmmo(INF, INF)
                    elseif not wantInf and infListener[tool] then
                        infConns[tool]:Disconnect()
                        infListener[tool], infConns[tool] = nil, nil
                        local full = (v and saved[v] and saved[v].AmmoPerMag) or 30
                        SetAmmo(full, full)
                    end
                end
            end
            -- No per-gun access (executor without getsenv): fall back to every gun's table.
            if mapped == 0 and #tools > 0 and type(getgc) == "function"
                and (on.InfAmmo or on.FireRate or on.FullAuto or on.NoRecoil or next(saved)) then
                for _, v in ipairs(getgc(true)) do
                    if type(v) == "table" and rawget(v, "AmmoPerMag") and rawget(v, "BaseDamage") and rawget(v, "FireRate") then
                        Apply(v, true)
                    end
                end
            end
        end
    end)

    local MODULES = {
        {Id = "SilentAim", Name = "Silent aim"},
        {Id = "InfAmmo", Name = "Infinite ammo (inf / inf)"},
        {Id = "FireRate", Name = "Fire rate boost"},
        {Id = "FullAuto", Name = "Full auto (hold to fire)"},
        {Id = "NoRecoil", Name = "Remove recoil (no kick, no spread)"},
    }
    for _, m in ipairs(MODULES) do
        tab:AddModule({
            Id = "Guns." .. m.Id,
            Name = m.Name,
            OnEnable = function() on[m.Id] = true end,
            OnDisable = function() on[m.Id] = false end
        })
    end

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
        fov.Visible = on.SilentAim
        if on.SilentAim then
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
    for i, m in ipairs(MODULES) do
        tab:CreateModuleRow("Guns." .. m.Id, guns, {Text = m.Name, LayoutOrder = i})
    end
    ui.Slider(guns, "Aim circle size (px)", settings, "AimFov", 10, {Min = 30, Max = 800}, Save)
    ui.Toggle(guns, "Aim for the head", settings, "AimHead", 11, Save)
    ui.Toggle(guns, "Also target parasites (NPCs)", settings, "AimParasites", 12, Save)
    ui.Slider(guns, "Fire rate boost (x faster)", settings, "FireRateBoost", 13, {Min = 1, Max = 30, Step = 0.5, TypeMax = 200}, Save)
    ui.Label(guns, "Each one has a keybind and Toggle/Hold in its row. Silent aim bends your shot toward the "
        .. "target, so the bullet really flies at them.", 14, {Faded = true, Height = 44})

    local perGun = ui.Section(list, "Per gun", 5, "Parasite.PerGun", false)
    ui.Label(perGun, "Every gun you carry shows up here. 'Custom fire rate' gives that gun its own "
        .. "multiplier (typed below it) instead of the slider above, even with the boost module off. "
        .. "'Mods on' off leaves the gun completely normal.", 0, {Faded = true, Height = 44})
    local gunRows, gunOrder = {}, 0
    onGunSeen = function(name)
        if gunRows[name] then return end
        gunRows[name] = true
        if settings.GunOn[name] == nil then settings.GunOn[name] = true end
        local rate = settings.GunRate[name]
        if type(rate) ~= "table" then rate = {Custom = false, Mult = 3} settings.GunRate[name] = rate end

        gunOrder = gunOrder + 1
        ui.Label(perGun, name, gunOrder * 10, {Bold = true, Height = 20})
        ui.Toggle(perGun, name .. ": mods on", settings.GunOn, name, gunOrder * 10 + 1, Save)
        ui.Toggle(perGun, name .. ": custom fire rate", rate, "Custom", gunOrder * 10 + 2, Save)
        local box = GUI.CreateWidget("TextField", perGun, {
            Name = "Rate_" .. name, Text = tostring(rate.Mult), Placeholder = "Multiplier, e.g. 5",
            MaxLength = 6, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = gunOrder * 10 + 3
        })
        box.OnChanged:Connect(function(text)
            local n = tonumber(text)
            if n and n > 0 then rate.Mult = n Save() end
        end)
    end
    for name in pairs(settings.GunOn) do onGunSeen(name) end
end
