-- Dawn's Scriptbase
-- Games/Crawlers/gui.lua
--
-- From the dump (PlaceId 95651261712519):
--   Networking is Blink: everything goes through ReplicatedStorage.BLINK_RELIABLE_REMOTE /
--     BLINK_UNRELIABLE_REMOTE as (buffer, {instances}). The generated client is
--     ReplicatedStorage.Game.Net.Client.
--   Live crawlers are client-rendered models in Workspace.CrawlerViews (Template /
--     LeaperTemplate / SpinnerTemplate / ArmoredTemplate ..., attribute Skin).
--   Grabs: your character gets CrawlerHeld / CrawlerVictim / CrawlerHeldSpan attributes.
--     Breaking free is a key (player attribute KeyBreakFree, default Space).
--   Other: Doppelgangers folder, RoundMap.Mimics, CrawlerBodies (dead players),
--     RoundMap attributes (DisplayName, CrawlerMultiplier, ...), character ReloadAt.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer

local COLORS = {
    Crawler = Color3.fromRGB(255, 70, 70),
    Leaper = Color3.fromRGB(255, 160, 40),
    Spinner = Color3.fromRGB(200, 90, 255),
    Stinger = Color3.fromRGB(255, 230, 60),
    Armored = Color3.fromRGB(150, 170, 190),
    Other = Color3.fromRGB(255, 110, 150),
    Mimic = Color3.fromRGB(80, 255, 200),
    Player = Color3.fromRGB(90, 170, 255),
    Grabbed = Color3.fromRGB(255, 255, 255),
}

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI
    local Style = Dawn.Style or {}
    local FILL = Style.Fill or Color3.fromRGB(22, 22, 28)
    local ACCENT = Style.Outline or Color3.fromRGB(140, 110, 255)
    local TEXT = Style.Text or Color3.new(1, 1, 1)

    local settings = Dawn.GameConfig.Section("Crawlers")
    local function Save() Dawn.GameConfig.Save() end

    ui.Defaults(settings, {
        CrawlerEsp = true, CrawlerChams = true, ShowDistance = true,
        PlayerEsp = false, MimicEsp = true,
        AutoEscape = true, EscapeRate = 15,
        SilentAim = false, AimFov = 200, ShowFov = true, AimVisible = false,
        Info = true, InfoPos = {},
        LogNet = false
    })

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "CrawlersMain")

    local function log(kind, msg) pcall(Dawn.Log, kind, "[Crawlers] " .. msg) end

    local screen
    local function Holder()
        if not screen or not screen.Parent then
            screen = Instance.new("ScreenGui")
            screen.Name = "DawnsCrawlersEsp"
            screen.ResetOnSpawn = false
            screen.IgnoreGuiInset = true
            screen.DisplayOrder = 50
            screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end
        return screen
    end
    tab:Add(function() if screen then screen:Destroy() end end)

    -- The game's own tables, found in memory (require() from here would give a separate copy).
    local function FindTable(keys)
        if type(getgc) ~= "function" then return nil end
        for _, v in ipairs(getgc(true)) do
            if type(v) == "table" then
                local ok = true
                for _, k in ipairs(keys) do
                    if rawget(v, k) == nil then ok = false break end
                end
                if ok then return v end
            end
        end
    end

    local NetClient, Views
    local lastNet, lastViews = -10, -10
    local function Net()
        if not NetClient and os.clock() - lastNet > 3 then
            lastNet = os.clock()
            NetClient = FindTable({"Struggle", "Items", "Movement", "Round", "Crawler"})
        end
        return NetClient
    end
    local function ViewsTable()
        if not Views and os.clock() - lastViews > 3 then
            lastViews = os.clock()
            Views = FindTable({"crawlers", "drawn", "holding"})
        end
        return Views
    end

    local function MyChar() return LocalPlayer.Character end
    local function MyPos()
        local c = MyChar()
        local r = c and c:FindFirstChild("HumanoidRootPart")
        return r and r.Position or Workspace.CurrentCamera.CFrame.Position
    end

    local function Label(parent, size, font, textSize, color)
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = size
        t.Font = font or Enum.Font.Gotham
        t.TextSize = textSize or 13
        t.TextColor3 = color or TEXT
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.TextWrapped = true
        t.Parent = parent
        return t
    end

    -- ESP -----------------------------------------------------------------------------------

    local tags = {} -- [model] = {B, T, H}

    local function Drop(model)
        local t = tags[model]
        if t then
            t.B:Destroy()
            if t.H then t.H:Destroy() end
            tags[model] = nil
        end
    end

    local function Tag(model, color, chams)
        local t = tags[model]
        if t and t.Color ~= color then Drop(model) t = nil end
        if not t then
            local b = Instance.new("BillboardGui")
            b.AlwaysOnTop = true
            b.LightInfluence = 0
            b.Size = UDim2.fromOffset(180, 30)
            b.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
            b.Adornee = model
            b.Parent = Holder()
            local l = Label(b, UDim2.fromScale(1, 1), Enum.Font.GothamBold, 12, color)
            l.TextXAlignment = Enum.TextXAlignment.Center
            l.TextStrokeTransparency = 0.3
            t = {B = b, T = l, Color = color}
            if chams then
                local h = Instance.new("Highlight")
                h.Adornee = model
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.FillColor, h.OutlineColor = color, color
                h.FillTransparency = 0.6
                h.Parent = Holder()
                t.H = h
            end
            tags[model] = t
        end
        return t
    end

    local function CrawlerKind(model)
        local skin = model:GetAttribute("Skin")
        if skin and skin ~= "" then return tostring(skin) end
        local n = model.Name:gsub("Template$", "")
        return n ~= "" and n or "Crawler"
    end

    local function IsLive(model)
        local ok, pivot = pcall(model.GetPivot, model)
        if not ok then return false end
        -- Pooled/unused views tend to sit far away or at the origin.
        return pivot.Position.Magnitude > 1 and pivot.Position.Y > -500
    end

    local function UpdateEsp()
        local keep, chams = {}, 0
        local origin = MyPos()

        local function dist(model)
            local ok, p = pcall(model.GetPivot, model)
            return ok and (p.Position - origin).Magnitude or 0
        end

        local views = Workspace:FindFirstChild("CrawlerViews")
        if settings.CrawlerEsp and views then
            for _, m in ipairs(views:GetChildren()) do
                if m:IsA("Model") and IsLive(m) then
                    keep[m] = true
                    local kind = CrawlerKind(m)
                    local color = COLORS[kind] or COLORS.Other
                    local t = Tag(m, color, settings.CrawlerChams and chams < 28)
                    if t.H then chams = chams + 1 end
                    local d = settings.ShowDistance and ("  " .. math.floor(dist(m)) .. "m") or ""
                    t.T.Text = kind .. d
                end
            end
        end

        if settings.MimicEsp then
            local groups = {Workspace:FindFirstChild("Doppelgangers")}
            local map = Workspace:FindFirstChild("RoundMap")
            if map and map:FindFirstChild("Mimics") then table.insert(groups, map.Mimics) end
            for _, g in ipairs(groups) do
                for _, m in ipairs(g:GetChildren()) do
                    if m:IsA("Model") then
                        keep[m] = true
                        local t = Tag(m, COLORS.Mimic, chams < 28)
                        if t.H then chams = chams + 1 end
                        t.T.Text = (g.Name == "Doppelgangers" and "Doppelganger" or "Mimic") .. "  " .. math.floor(dist(m)) .. "m"
                    end
                end
            end
        end

        if settings.PlayerEsp then
            for _, p in ipairs(Players:GetPlayers()) do
                local c = p.Character
                if p ~= LocalPlayer and c then
                    keep[c] = true
                    local held = c:GetAttribute("CrawlerHeld")
                    local color = held and COLORS.Grabbed or COLORS.Player
                    local t = Tag(c, color, chams < 28)
                    if t.H then chams = chams + 1 end
                    t.T.Text = p.DisplayName .. (held and "  GRABBED" or "") .. "  " .. math.floor(dist(c)) .. "m"
                end
            end
        end

        for m in pairs(tags) do
            if not keep[m] or not m.Parent then Drop(m) end
        end
    end

    -- Auto escape ---------------------------------------------------------------------------
    -- While a crawler holds you (CrawlerHeld on your character), mash the break-free key.

    local vim
    pcall(function() vim = game:GetService("VirtualInputManager") end)

    local function BreakKey()
        local name = LocalPlayer:GetAttribute("KeyBreakFree") or "Space"
        local ok, key = pcall(function() return Enum.KeyCode[name] end)
        return ok and key or Enum.KeyCode.Space
    end

    local escaping = false
    local escapeCount = 0
    local function EscapeLoop()
        if escaping then return end
        escaping = true
        task.spawn(function()
            local key = BreakKey()
            local presses, t0 = 0, os.clock()
            log("Event", "Grabbed: mashing " .. key.Name)
            while settings.AutoEscape do
                local c = MyChar()
                if not (c and c:GetAttribute("CrawlerHeld")) then break end
                local net = Net()
                if net and net.Struggle and net.Struggle.Mash then
                    -- Same message the game sends per key press (false = keyboard player).
                    pcall(net.Struggle.Mash.Fire, false)
                elseif vim then
                    vim:SendKeyEvent(true, key, false, game)
                    task.wait()
                    vim:SendKeyEvent(false, key, false, game)
                end
                presses = presses + 1
                task.wait(1 / math.max(1, settings.EscapeRate))
            end
            escapeCount = escapeCount + 1
            log("Event", string.format("Escape ended after %d presses, %.1fs", presses, os.clock() - t0))
            escaping = false
        end)
    end

    -- Info panel ----------------------------------------------------------------------------

    local info, infoText
    local function Window()
        local f = Instance.new("Frame")
        f.Name = "CrawlersInfo"
        f.Size = UDim2.fromOffset(220, 0)
        f.AutomaticSize = Enum.AutomaticSize.Y
        f.BackgroundColor3 = FILL
        f.BackgroundTransparency = 0.05
        f.BorderSizePixel = 0
        f.Active = true
        f.Parent = Holder()
        Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
        local s = Instance.new("UIStroke", f)
        s.Color = ACCENT
        s.Transparency = Style.StrokeTransparency or 0.35
        local pad = Instance.new("UIPadding", f)
        pad.PaddingBottom = UDim.new(0, 8)
        local title = Label(f, UDim2.new(1, -16, 0, 26), Enum.Font.GothamBold, 13, ACCENT)
        title.Position = UDim2.fromOffset(10, 0)
        title.Text = "Round info"
        local body = Label(f, UDim2.new(1, -20, 0, 0), Enum.Font.Gotham, 13)
        body.Position = UDim2.fromOffset(10, 26)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.RichText = true

        local saved = settings.InfoPos
        if saved and saved.X then
            f.Position = UDim2.fromOffset(saved.X, saved.Y)
        else
            f.AnchorPoint = Vector2.new(1, 0)
            f.Position = UDim2.new(1, -12, 0, 60)
        end

        local dragging, sm, sp
        local function begin(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging, sm, sp = true, input.Position, f.AbsolutePosition
                f.AnchorPoint = Vector2.zero
                f.Position = UDim2.fromOffset(sp.X, sp.Y)
            end
        end
        f.InputBegan:Connect(begin)
        title.InputBegan:Connect(begin)
        body.InputBegan:Connect(begin)
        local mv = UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local d = input.Position - sm
                f.Position = UDim2.fromOffset(sp.X + d.X, sp.Y + d.Y)
            end
        end)
        local up = UserInputService.InputEnded:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
                settings.InfoPos = {X = f.AbsolutePosition.X, Y = f.AbsolutePosition.Y}
                Save()
            end
        end)
        tab:Add(function() mv:Disconnect() up:Disconnect() end)
        return f, body
    end

    local function UpdateInfo()
        if not settings.Info then
            if info then info.Visible = false end
            return
        end
        if not info or not info.Parent then info, infoText = Window() end
        info.Visible = true

        local lines = {}
        local map = Workspace:FindFirstChild("RoundMap")
        if map then
            table.insert(lines, "<b>Map</b>  " .. tostring(map:GetAttribute("DisplayName") or map.Name))
            local cm, coin = map:GetAttribute("CrawlerMultiplier"), map:GetAttribute("CoinMultiplier")
            if cm or coin then
                table.insert(lines, string.format("<b>Mult</b>  crawlers x%s · coins x%s", tostring(cm or 1), tostring(coin or 1)))
            end
        end

        local counts, total = {}, 0
        local views = Workspace:FindFirstChild("CrawlerViews")
        if views then
            for _, m in ipairs(views:GetChildren()) do
                if m:IsA("Model") and IsLive(m) then
                    local k = CrawlerKind(m)
                    counts[k] = (counts[k] or 0) + 1
                    total = total + 1
                end
            end
        end
        local parts = {}
        for k, n in pairs(counts) do table.insert(parts, k .. " " .. n) end
        table.sort(parts)
        table.insert(lines, "<b>Crawlers</b>  " .. total .. (#parts > 0 and ("  (" .. table.concat(parts, ", ") .. ")") or ""))

        local c = MyChar()
        if c then
            local reloadAt = c:GetAttribute("ReloadAt")
            if type(reloadAt) == "number" then
                local left = reloadAt - Workspace:GetServerTimeNow()
                if left > 0 then table.insert(lines, string.format("<b>Reload</b>  %.1fs", left)) end
            end
            if c:GetAttribute("CrawlerHeld") then
                table.insert(lines, "<font color=\"#ff5555\"><b>GRABBED</b></font>" .. (settings.AutoEscape and "  escaping…" or ""))
            end
        end
        local stamina, maxS = LocalPlayer:GetAttribute("Stamina"), LocalPlayer:GetAttribute("StaminaMax")
        if stamina then table.insert(lines, string.format("<b>Stamina</b>  %d / %d", stamina, maxS or 100)) end
        table.insert(lines, string.format("<font color=\"#999999\">escapes this session: %d</font>", escapeCount))
        infoText.Text = table.concat(lines, "\n")
    end

    -- Blink network logger --------------------------------------------------------------------
    -- Saves the raw bytes of every Blink message so they can be matched to actions.

    local netLines = {}
    local netStart = os.clock()
    local function Hex(b)
        local okLen, n = pcall(buffer.len, b)
        if not okLen then return tostring(b) end
        local out = {}
        for i = 0, math.min(n, 256) - 1 do out[#out + 1] = string.format("%02x", buffer.readu8(b, i)) end
        return n .. "B " .. table.concat(out, " ") .. (n > 256 and " …" or "")
    end
    local function Insts(t)
        if type(t) ~= "table" then return "" end
        local out = {}
        for k, v in pairs(t) do
            out[#out + 1] = tostring(k) .. "=" .. (typeof(v) == "Instance" and v:GetFullName() or tostring(v))
        end
        return #out > 0 and ("  {" .. table.concat(out, ", ") .. "}") or ""
    end
    local function NetLog(dir, name, b, t)
        if not settings.LogNet then return end
        netLines[#netLines + 1] = string.format("%8.3f %s %s %s%s", os.clock() - netStart, dir, name, Hex(b), Insts(t))
        if #netLines > 20000 then table.remove(netLines, 1) end
    end
    local function NetMark(text)
        netLines[#netLines + 1] = string.format("%8.3f ---- %s", os.clock() - netStart, text)
    end

    local reliable = ReplicatedStorage:FindFirstChild("BLINK_RELIABLE_REMOTE")
    local unreliable = ReplicatedStorage:FindFirstChild("BLINK_UNRELIABLE_REMOTE")
    local alive = true
    tab:Add(function() alive = false end)

    for _, r in ipairs({reliable, unreliable}) do
        if r then
            local c = r.OnClientEvent:Connect(function(b, t) NetLog("IN ", r.Name:sub(7, 9), b, t) end)
            tab:Add(function() c:Disconnect() end)
        end
    end
    if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            if alive and settings.LogNet and (self == reliable or self == unreliable) and getnamecallmethod() == "FireServer" then
                local b, t = ...
                pcall(NetLog, "OUT", self.Name:sub(7, 9), b, t)
            end
            return old(self, ...)
        end)
    end

    -- Marks your inputs in the net log so packets can be lined up with what you did.
    local inputMark = UserInputService.InputBegan:Connect(function(input, gp)
        if not settings.LogNet or gp then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 then NetMark("you: click (shoot?)")
        elseif input.UserInputType == Enum.UserInputType.MouseButton2 then NetMark("you: right click")
        elseif input.UserInputType == Enum.UserInputType.Keyboard then NetMark("you: key " .. input.KeyCode.Name) end
    end)
    tab:Add(function() inputMark:Disconnect() end)
    local attrMark = {}
    local function WatchChar(c)
        for _, a in ipairs({"CrawlerHeld", "CrawlerVictim", "ReloadAt"}) do
            table.insert(attrMark, c:GetAttributeChangedSignal(a):Connect(function()
                if settings.LogNet then NetMark("attr " .. a .. " = " .. tostring(c:GetAttribute(a))) end
            end))
        end
    end
    if LocalPlayer.Character then WatchChar(LocalPlayer.Character) end
    table.insert(attrMark, LocalPlayer.CharacterAdded:Connect(WatchChar))
    tab:Add(function() for _, c in ipairs(attrMark) do c:Disconnect() end end)

    -- Silent aim -----------------------------------------------------------------------------
    -- The server works out hits itself from what the shot message says: Slot, Origin, Aim
    -- (a direction), Scoped and Seen (lag-compensation time). So swapping Aim for the direction
    -- to a crawler makes the server's own raycast land on it. Targets come from the game's
    -- crawler list (Views.crawlers), the same positions your screen draws.

    local fovCircle
    local function CrawlerTargets()
        local out = {}
        local v = ViewsTable()
        if v and v.crawlers then
            for _, c in pairs(v.crawlers) do
                if type(c) == "table" and c.cf and not c.ragdoll then
                    table.insert(out, {Pos = c.cf.Position, Model = c.model})
                end
            end
        else
            local views = Workspace:FindFirstChild("CrawlerViews")
            for _, m in ipairs(views and views:GetChildren() or {}) do
                if m:IsA("Model") and IsLive(m) then table.insert(out, {Pos = m:GetPivot().Position, Model = m}) end
            end
        end
        return out
    end

    local aimParams = RaycastParams.new()
    aimParams.FilterType = Enum.RaycastFilterType.Exclude

    local function PickTarget(origin)
        local cam = Workspace.CurrentCamera
        local mouse = UserInputService:GetMouseLocation()
        local best, bestScore
        for _, t in ipairs(CrawlerTargets()) do
            local sp, onScreen = cam:WorldToViewportPoint(t.Pos)
            if onScreen then
                local d = (Vector2.new(sp.X, sp.Y) - mouse).Magnitude
                if d <= settings.AimFov then
                    local ok = true
                    if settings.AimVisible then
                        aimParams.FilterDescendantsInstances = {MyChar(), Workspace:FindFirstChild("CrawlerViews")}
                        ok = Workspace:Raycast(origin, t.Pos - origin, aimParams) == nil
                    end
                    if ok and (not bestScore or d < bestScore) then best, bestScore = t, d end
                end
            end
        end
        return best
    end

    local patchedItems, originalFire
    local function PatchFire()
        local net = Net()
        local items = net and net.Items and net.Items.Fire
        if not items or patchedItems == items then return end
        patchedItems = items
        originalFire = items.Fire
        items.Fire = function(shot, ...)
            if settings.SilentAim and type(shot) == "table" and typeof(shot.Origin) == "Vector3" then
                local ok, target = pcall(PickTarget, shot.Origin)
                if ok and target then
                    shot.Aim = (target.Pos - shot.Origin).Unit
                end
            end
            return originalFire(shot, ...)
        end
        log("Event", "Silent aim hooked into the game's shot message")
    end
    tab:Add(function()
        if patchedItems and originalFire then patchedItems.Fire = originalFire end
        if fovCircle then fovCircle:Destroy() end
    end)

    local function UpdateFov()
        local want = settings.SilentAim and settings.ShowFov
        if not want then
            if fovCircle then fovCircle.Visible = false end
            return
        end
        if not fovCircle or not fovCircle.Parent then
            fovCircle = Instance.new("Frame")
            fovCircle.Name = "CrawlersFov"
            fovCircle.BackgroundTransparency = 1
            fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
            fovCircle.Parent = Holder()
            Instance.new("UICorner", fovCircle).CornerRadius = UDim.new(1, 0)
            local st = Instance.new("UIStroke", fovCircle)
            st.Color = ACCENT
            st.Transparency = 0.4
        end
        local m = UserInputService:GetMouseLocation()
        fovCircle.Visible = true
        fovCircle.Size = UDim2.fromOffset(settings.AimFov * 2, settings.AimFov * 2)
        fovCircle.Position = UDim2.fromOffset(m.X, m.Y)
    end

    -- Main loop -------------------------------------------------------------------------------

    local acc = 0
    local loop = RunService.Heartbeat:Connect(function(dt)
        local c = MyChar()
        if settings.AutoEscape and c and c:GetAttribute("CrawlerHeld") then EscapeLoop() end
        if settings.SilentAim then pcall(PatchFire) end
        pcall(UpdateFov)
        acc = acc + dt
        if acc < 0.15 then return end
        acc = 0
        pcall(UpdateEsp)
        pcall(UpdateInfo)
    end)
    tab:Add(function() loop:Disconnect() end)

    -- UI ----------------------------------------------------------------------------------------

    local espSection = ui.Section(list, "ESP", 1, "Crawlers.Esp", true)
    ui.Toggle(espSection, "Crawler ESP (colour by type)", settings, "CrawlerEsp", 1, Save)
    ui.Toggle(espSection, "Crawler outlines", settings, "CrawlerChams", 2, Save)
    ui.Toggle(espSection, "Show distance", settings, "ShowDistance", 3, Save)
    ui.Toggle(espSection, "Mimics & doppelgangers", settings, "MimicEsp", 4, Save)
    ui.Toggle(espSection, "Players (white when grabbed)", settings, "PlayerEsp", 5, Save)
    ui.Label(espSection, "Crawler red · Leaper orange · Spinner purple · Stinger yellow · Armored grey · "
        .. "Mimic teal", 6, {Faded = true, Height = 30})

    local aimSection = ui.Section(list, "Silent aim", 2, "Crawlers.Aim", true)
    ui.Toggle(aimSection, "Silent aim at crawlers", settings, "SilentAim", 1, Save)
    ui.Slider(aimSection, "Aim circle size (px)", settings, "AimFov", 2, {Min = 30, Max = 800}, Save)
    ui.Toggle(aimSection, "Show aim circle", settings, "ShowFov", 3, Save)
    ui.Toggle(aimSection, "Only crawlers with nothing in the way", settings, "AimVisible", 4, Save)
    ui.Label(aimSection, "Shots still come from your gun; the server's own hit check gets pointed at the "
        .. "crawler closest to your cursor inside the circle.", 5, {Faded = true, Height = 30})

    local escSection = ui.Section(list, "Grabs", 3, "Crawlers.Grabs", true)
    ui.Toggle(escSection, "Auto escape (sends the game's struggle message while grabbed)", settings, "AutoEscape", 1, Save)
    ui.Slider(escSection, "Presses per second", settings, "EscapeRate", 2, {Min = 5, Max = 60}, Save)
    ui.Label(escSection, "Sends Struggle.Mash directly (the message your break-free key sends). If the "
        .. "server ignores fast mashing, lower the rate.", 3, {Faded = true, Height = 30})

    local infoSection = ui.Section(list, "Round info", 4, "Crawlers.Info", true)
    ui.Toggle(infoSection, "Info panel (map, crawlers alive, reload, stamina)", settings, "Info", 1, Save)

    local research = ui.Section(list, "Research", 5, "Crawlers.Research", true)
    ui.Toggle(research, "Log network messages (Blink bytes)", settings, "LogNet", 1, function()
        Save()
        if settings.LogNet then netLines = {} netStart = os.clock() NetMark("log started") end
    end)
    ui.Button(research, "Save network log", 2, function()
        local path = Dawn.Storage.WriteText("Dumps/Crawlers Net " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt",
            table.concat(netLines, "\n"))
        log("Event", "Saved " .. #netLines .. " lines to " .. tostring(path))
    end)
    ui.Button(research, "Save game code (Blink client, crawlers, items, round)", 3, function()
        if type(decompile) ~= "function" then log("Error", "Executor has no decompile") return end
        task.spawn(function()
            local out, names = {}, {}
            local function add(inst)
                if not inst then return end
                local all = inst:GetDescendants()
                table.insert(all, 1, inst)
                for _, s in ipairs(all) do
                    if s:IsA("LuaSourceContainer") then
                        local ok, src = pcall(decompile, s)
                        out[#out + 1] = ("-- ==== %s ====\n%s\n"):format(s:GetFullName(), ok and src or ("-- failed: " .. tostring(src)))
                        task.wait()
                    end
                end
            end
            local game_ = ReplicatedStorage:FindFirstChild("Game")
            local shared = game_ and game_:FindFirstChild("Shared")
            add(game_ and game_:FindFirstChild("Net"))
            for _, n in ipairs({"Crawlers", "Round", "Items", "Movement", "Perks"}) do
                add(shared and shared:FindFirstChild(n))
            end
            local ps = LocalPlayer:FindFirstChild("PlayerScripts")
            if ps then
                for _, s in ipairs(ps:GetDescendants()) do
                    if s:IsA("LuaSourceContainer") then
                        names[#names + 1] = s:GetFullName()
                        local n = s:GetFullName():lower()
                        if n:find("crawler") or n:find("grab") or n:find("break") or n:find("hold")
                            or n:find("item") or n:find("gun") or n:find("movement") or n:find("stamina") or n:find("sprint") then
                            add(s)
                        end
                    end
                end
            end
            out[#out + 1] = "-- ==== PlayerScripts list ====\n-- " .. table.concat(names, "\n-- ")
            local path = Dawn.Storage.WriteText("Dumps/Crawlers Code " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt",
                table.concat(out, "\n"))
            log("Event", "Saved " .. #out .. " scripts to " .. tostring(path))
        end)
    end)
    ui.Label(research, "The network log marks your clicks, keys and grab/reload changes next to the bytes, "
        .. "so shoot, reload, sprint and get grabbed a few times, then save.", 4, {Faded = true, Height = 44})

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "Crawlers",
            Keywords = {"Crawler", "Mimic", "Doppel", "Round", "Held", "Victim", "Reload", "Stamina"}
        }))
    end
end
