-- Dawn's Scriptbase
-- Games/Rusty Plane/gui.lua   (Rusty Plane GAEM)
--
-- PlaceId 107641262558740 / GameId 7514151817.
--
-- Co-op "keep the rusty plane flying": the server throws problems (fires, hull holes, broken windows,
-- broken nav, dead lights, low O2, bad temperature, low fuel, missiles, birds) and players fix them via
-- client-side minigames.
--
-- HOW FIXING WORKS (learned from live dumps): each fix minigame is client-trusted. You trigger a problem's
-- ProximityPrompt -> the server sends a "<thing>UI" client event carrying that problem's id -> the minigame
-- runs locally -> it fires a "fix" remote with the id. The UI event is the key: it only arrives when the
-- prompt is TRIGGERED (that's why the old "listen for the event" autos only worked when you walked up and
-- interacted). So hands-free auto = fire the active prompt ourselves, then our handler finishes it:
--    FixFire prompt  -> FireUI(id)       -> FireFix(id,true); FireFix(id,false); FixFire(id)
--    PatchNew prompt -> HoleUI(name,id)  -> HoleFix(id)            (name == you)
--    FixWindowPrompt -> WindowMinigame(id) -> WindowMinigame:FireServer(id,false)
--    FixNav prompt   -> NavUIEvents       -> FixNav()
--    FixLights prompt-> LightUIEvent(name)-> FixLight(LightBeingFixed.Value)
-- We gate prompt-firing on prompt.Enabled, which the game sets true only when the problem is active and
-- you're eligible (right tool in hand, etc.) -- so this automates the task without bypassing the tool.
--
-- O2, temperature and fuel are world values we can drive directly/by prompt on a loop.
-- Bird/weather warnings are broadcast to everyone but only shown to certain classes -- we just listen.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("RustyPlane")
    ui.Defaults(settings, {
        KillSpeedAC = false,
        AutoFire = false, AutoHole = false, AutoWindow = false, AutoNav = false, AutoLight = false,
        InstantFix = false,
        AutoO2 = false, AutoTemp = false, TempTarget = 22, AutoFuel = false,
        AutoDoorstop = false,
        BirdWarn = false, WeatherWarn = false,
        NoBlackout = false,
    })

    local alive = true
    tab:Add(function() alive = false end)

    local function R(name) return ReplicatedStorage:FindFirstChild(name) end
    local function onClient(remote, fn)
        if remote then
            local conn = remote.OnClientEvent:Connect(fn)
            tab:Add(function() conn:Disconnect() end)
        end
    end
    local function notify(title, text, dur)
        pcall(function() StarterGui:SetCore("SendNotification", {Title = title, Text = text, Duration = dur or 5}) end)
        Dawn.Log("Event", title .. ": " .. text)
    end
    -- Fire a prompt from anywhere: drop its distance/line-of-sight/hold gates for the instant we fire it
    -- (then restore, so we don't clutter the screen with always-on prompts), and trigger it directly.
    -- fireproximityprompt already ignores client distance; this also clears the client-side gating. If the
    -- game's SERVER re-checks how close you are, that part can't be bypassed from here.
    local function firePrompt(p)
        pcall(function()
            local oDist, oLOS, oHold = p.MaxActivationDistance, p.RequiresLineOfSight, p.HoldDuration
            p.MaxActivationDistance = 1e9
            p.RequiresLineOfSight = false
            p.HoldDuration = 0
            if typeof(fireproximityprompt) == "function" then
                fireproximityprompt(p)
            end
            p.MaxActivationDistance = oDist
            p.RequiresLineOfSight = oLOS
            p.HoldDuration = oHold
        end)
    end
    local function want(key) return settings[key] or settings.InstantFix end

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "RustyPlaneMain")

    -- ================= Anti-cheat =================
    local ac = ui.Section(list, "Anti-cheat", 1, "RustyPlane.AC", true)
    local function KillAC()
        local char = Workspace:FindFirstChild(LocalPlayer.Name)
        local s = char and char:FindFirstChild("NotSpeedAntiCheat")
        if s then pcall(function() s:Destroy() end) end
    end
    task.spawn(function()
        while alive do
            if settings.KillSpeedAC then pcall(KillAC) end
            task.wait(1)
        end
    end)
    ui.Toggle(ac, "Kill speed anti-cheat", settings, "KillSpeedAC", 1, function()
        if settings.KillSpeedAC then pcall(KillAC) end
    end)
    ui.Label(ac, "Deletes the client-side speed check (kicks over WalkSpeed 17) and keeps deleting it each respawn. Set speed in the Universal tab. Local only.", 2, {Faded = true, Height = 44})

    -- ================= Completion handlers (fire the fix the moment a task's UI event arrives) =======
    onClient(R("FireUI"), function(id)
        if not want("AutoFire") then return end
        if id == nil then return end
        local fireFix, fixFire = R("FireFix"), R("FixFire")
        pcall(function()
            if fireFix then fireFix:FireServer(id, true) end
            task.wait(0.05)
            if fireFix then fireFix:FireServer(id, false) end
            if fixFire then fixFire:FireServer(id) end
        end)
    end)
    onClient(R("HoleUI"), function(who, id)
        if not want("AutoHole") then return end
        if who ~= LocalPlayer.Name or id == nil then return end
        local fix = R("HoleFix")
        if fix then pcall(function() fix:FireServer(id) end) end
    end)
    onClient(R("WindowMinigame"), function(id)
        if not want("AutoWindow") then return end
        if id == nil then return end
        local w = R("WindowMinigame")
        if w then pcall(function() w:FireServer(id, false) end) end
    end)
    onClient(R("NavUIEvents"), function()
        if not want("AutoNav") then return end
        local fix = R("FixNav")
        if fix then pcall(function() fix:FireServer() end) end
    end)
    onClient(R("LightUIEvent"), function(who)
        if not want("AutoLight") then return end
        if who ~= LocalPlayer.Name then return end
        task.wait(0.2)
        pcall(function()
            local gui = LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("FixLightMinigame")
            if not gui then return end
            local beingFixed = gui:FindFirstChild("LightBeingFixed")
            local fixLight = gui:FindFirstChild("FixLight", true)
            if beingFixed and fixLight then fixLight:FireServer(beingFixed.Value) end
        end)
    end)
    onClient(R("PumpUIEvent"), function(who)
        if not want("AutoO2") then return end
        if who ~= nil and who ~= LocalPlayer.Name then return end
        local values = Workspace:FindFirstChild("Values")
        local pump = values and values:FindFirstChild("RepumpAirEvent")
        if pump then for _ = 1, 12 do pcall(function() pump:FireServer() end) task.wait(0.07) end end
    end)

    -- ================= Hands-free prompt driver =================
    -- Each loop: for every active (Enabled) problem prompt whose auto is on, fire it. That sends the UI
    -- event, which the handlers above finish. prompt.Enabled is the game's own "this is fixable now" flag.
    local PROMPT_MAP = {
        FixFire = "AutoFire",
        PatchNew = "AutoHole",
        FixWindowPrompt = "AutoWindow",
        FixNav = "AutoNav",
        FixLights = "AutoLight",
        FixPrompt = "AutoLight",       -- emergency-lights panel
        PlaceDoorStopper = "AutoDoorstop",
    }
    task.spawn(function()
        while alive do
            local anyOn = false
            for _, key in pairs(PROMPT_MAP) do if settings[key] then anyOn = true break end end
            if anyOn then
                local plane = Workspace:FindFirstChild("Plane")
                local scope = plane or Workspace
                local ok, descs = pcall(function() return scope:GetDescendants() end)
                if ok then
                    for _, inst in ipairs(descs) do
                        if inst:IsA("ProximityPrompt") then
                            local key = PROMPT_MAP[inst.Name]
                            if key and settings[key] and inst.Enabled then
                                firePrompt(inst)
                            end
                        end
                    end
                end
            end
            task.wait(0.8)
        end
    end)

    -- ================= Hide the repair screen while auto handles it =================
    -- When an auto (or instant) is doing a task, the game still pops the minigame ScreenGui. Our handler
    -- finishes the fix off the UI event regardless of the screen, so we just keep that screen's ScreenGui
    -- disabled while its toggle is on, and re-enable it (once) when the toggle goes off so manual still works.
    local GUI_MAP = {
        FixFireUI = "AutoFire", FixFireMinigameNew = "AutoFire",
        FixHoleUI = "AutoHole",
        FixWindowMinigame = "AutoWindow",
        OLDFixNavigationUI = "AutoNav", NewNavigationUI = "AutoNav",
        FixLightMinigame = "AutoLight",
        BikePumpUI = "AutoO2",
        FuelUpMinigame = "AutoFuel",
    }
    local reenabled = {} -- guis we've forced back on, so we only do it once per off-switch
    task.spawn(function()
        while alive do
            local pg = LocalPlayer:FindFirstChild("PlayerGui")
            if pg then
                for guiName, key in pairs(GUI_MAP) do
                    local g = pg:FindFirstChild(guiName)
                    if g then
                        local hideIt = settings[key] or (settings.InstantFix and key ~= "AutoFuel")
                        if hideIt then
                            if g.Enabled then pcall(function() g.Enabled = false end) end
                            reenabled[guiName] = nil
                        elseif not reenabled[guiName] then
                            pcall(function() g.Enabled = true end)
                            reenabled[guiName] = true
                        end
                    end
                end
            end
            task.wait(0.15)
        end
    end)

    local rep = ui.Section(list, "Auto-repair (hands-free)", 2, "RustyPlane.Repair", true)
    ui.Toggle(rep, "Auto-fix fires", settings, "AutoFire", 1)
    ui.Toggle(rep, "Auto-patch holes", settings, "AutoHole", 2)
    ui.Toggle(rep, "Auto-fix windows", settings, "AutoWindow", 3)
    ui.Toggle(rep, "Auto-fix navigation", settings, "AutoNav", 4)
    ui.Toggle(rep, "Auto-fix lights", settings, "AutoLight", 5)
    ui.Toggle(rep, "Auto-place doorstop", settings, "AutoDoorstop", 6)
    ui.Label(rep, "Completes each task by itself whenever it's active -- no minigame. It uses the game's own prompt+fix, so you still need the right tool in hand for tool tasks (tape for holes, propane for fire), same as playing; it just skips the minigame. Obvious on busy servers -> votekick risk.", 7, {Faded = true, Height = 56})

    -- ================= Instant fix =================
    local inst = ui.Section(list, "Instant fix", 3, "RustyPlane.Instant", true)
    ui.Toggle(inst, "Instant fix on interact (everything)", settings, "InstantFix", 1)
    ui.Label(inst, "When on, the moment you open ANY repair (walk up + prompt) it finishes instantly, even with its Auto toggle off. The hands-free Auto toggles above do it without you walking over.", 2, {Faded = true, Height = 44})

    -- ================= Life support: O2 / Temp / Fuel =================
    local sys = ui.Section(list, "Life support", 4, "RustyPlane.Sys", true)

    task.spawn(function()
        while alive do
            if settings.AutoO2 then
                pcall(function()
                    local v = Workspace:FindFirstChild("Values")
                    local air, maxAir, pump = v and v:FindFirstChild("Air"), v and v:FindFirstChild("MaxAir"), v and v:FindFirstChild("RepumpAirEvent")
                    if air and pump and air.Value < ((maxAir and maxAir.Value) or 50) - 1 then pump:FireServer() end
                end)
            end
            task.wait(0.4)
        end
    end)
    task.spawn(function()
        while alive do
            if settings.AutoTemp then
                pcall(function()
                    local v = Workspace:FindFirstChild("Values")
                    local temp, ac2 = v and v:FindFirstChild("Temperature"), R("ACTempChange")
                    if temp and ac2 then
                        local target = tonumber(settings.TempTarget) or 22
                        if temp.Value < target - 1 then ac2:FireServer(true)
                        elseif temp.Value > target + 1 then ac2:FireServer(false) end
                    end
                end)
            end
            task.wait(0.5)
        end
    end)
    task.spawn(function()
        while alive do
            if settings.AutoFuel then
                pcall(function()
                    local v = Workspace:FindFirstChild("Values")
                    local fuel = v and v:FindFirstChild("Fuel")
                    local plane = Workspace:FindFirstChild("Plane")
                    if fuel and plane and fuel.Value < 90 then
                        for _, inst in ipairs(plane:GetDescendants()) do
                            if inst:IsA("ProximityPrompt") and inst.Name == "FuelUp" and inst.Enabled then
                                firePrompt(inst)
                            end
                        end
                    end
                end)
            end
            task.wait(0.6)
        end
    end)

    ui.Toggle(sys, "Auto pump O2 (keep air full)", settings, "AutoO2", 1)
    ui.Toggle(sys, "Auto correct temperature", settings, "AutoTemp", 2)
    ui.Slider(sys, "Target temperature", settings, "TempTarget", 3, {Min = 10, Max = 30, Step = 1, Suffix = "C"})
    ui.Toggle(sys, "Auto refuel (hold a jerry can)", settings, "AutoFuel", 4)
    ui.Label(sys, "Auto O2 tops cabin air up as it dips. Auto temp holds your target via the AC. Auto refuel triggers the generator's fuel-up while fuel is low (needs a jerry can in hand, like normal).", 4, {Faded = true, Height = 44})

    -- ================= Perks =================
    local perks = ui.Section(list, "Perks (early warnings)", 5, "RustyPlane.Perks", true)
    onClient(R("OrnithologistBirdEvent"), function()
        if settings.BirdWarn then notify("Bird strike!", "Incoming bird strike -- brace.", 5) end
    end)
    onClient(R("MeteorologistEvent"), function(kind)
        if settings.WeatherWarn then notify("Weather warning", tostring(kind) .. " incoming!", 5) end
    end)
    ui.Toggle(perks, "Early bird-strike warning", settings, "BirdWarn", 1)
    ui.Toggle(perks, "Early weather warning", settings, "WeatherWarn", 2)
    ui.Label(perks, "The server sends these to everyone but only shows them to the Ornithologist / Meteorologist / ExperiencedPilot. You get the heads-up on any class.", 3, {Faded = true, Height = 40})

    -- ================= Comfort (remove class downsides) =================
    local comfort = ui.Section(list, "Comfort", 6, "RustyPlane.Comfort", true)
    -- Tired Pilot "closes eyes" blackout is a full-screen BLACK frame in PlayerGui.Vignette faded in every
    -- 10-30s. Keep that frame invisible so the blackout never shows (leaves the low-air vignette intact).
    task.spawn(function()
        while alive do
            if settings.NoBlackout then
                pcall(function()
                    local vig = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("Vignette")
                    local black = vig and vig:FindFirstChild("BLACK")
                    if black then
                        black.Visible = false
                        if black:IsA("Frame") then black.BackgroundTransparency = 1 end
                    end
                end)
            end
            task.wait(0.2)
        end
    end)
    ui.Toggle(comfort, "Remove Tired Pilot blackout", settings, "NoBlackout", 1)
    ui.Label(comfort, "Stops the Tired Pilot 'closes eyes' full-screen blackout. Doesn't touch the low-oxygen vignette.", 2, {Faded = true, Height = 36})
end
