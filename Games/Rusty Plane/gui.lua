-- Dawn's Scriptbase
-- Games/Rusty Plane/gui.lua   (Rusty Plane GAEM)
--
-- PlaceId 107641262558740 / GameId 7514151817.
--
-- Co-op "keep the rusty plane flying": the server throws problems (engine fire, hull holes, broken nav,
-- dead lights, low cabin air/O2, bad temperature) and players fix them via client-side minigames.
--
-- ANTI-CHEAT: "NotSpeedAntiCheat" is a LocalScript in your character (workspace.<you>.NotSpeedAntiCheat).
-- Every 2s: if Humanoid.WalkSpeed > 17 then report (FilteringFunction) + LocalPlayer:Kick(). Only speed
-- check, fully client-side -> we keep deleting it so Universal speed works.
--
-- REPAIRS: every minigame is client-trusted -- it fills a bar/drag locally then fires a "fix" remote
-- with the problem's id to finish. The server announces each problem with a "<thing>UI" client event
-- carrying that id, so we listen and fire the matching fix remote. Mapping (from client code):
--    NavUIEvents        -> FixNav:FireServer()                         (no id)
--    PumpUIEvent / low Air -> workspace.Values.RepumpAirEvent:FireServer()
--    FireUI(id)         -> FixFire:FireServer(id)
--    HoleUI(name,id)    -> HoleFix:FireServer(id)        (name == you)
--    LightUIEvent(name) -> FixLight:FireServer(LightBeingFixed.Value)  (remote in the Light GUI)
--    TempUI / Temperature drift -> ACTempChange:FireServer(true=warmer / false=cooler)
--
-- PERKS: the bird-strike and weather warnings are fired to EVERYONE by the server but the game only shows
-- them if you're the Ornithologist / Meteorologist / ExperiencedPilot class. We just listen unconditionally,
-- so you get the early warning no matter your class.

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
        -- auto-repair (per task, fires when the server raises that problem)
        AutoNav = false, AutoAir = false, AutoFire = false, AutoHole = false, AutoLight = false,
        -- instant fix: one switch that resolves every task the moment it reaches you
        InstantFix = false,
        -- systems
        AutoO2 = false, AutoTemp = false, TempTarget = 22,
        -- perks / warnings
        BirdWarn = false, WeatherWarn = false,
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
        pcall(function()
            StarterGui:SetCore("SendNotification", {Title = title, Text = text, Duration = dur or 5})
        end)
        Dawn.Log("Event", title .. ": " .. text)
    end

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
    ui.Label(ac, "Deletes the game's client-side speed check (kicks you over WalkSpeed 17) and keeps deleting it each respawn. Set speed in the Universal tab. Local only. Turn off + respawn to get it back.", 2, {Faded = true, Height = 48})

    -- ================= Repairs =================
    -- Shared handlers: each fires if its own Auto toggle OR the InstantFix master is on.
    local rep = ui.Section(list, "Repairs", 2, "RustyPlane.Repair", true)

    local function want(key) return settings[key] or settings.InstantFix end

    onClient(R("NavUIEvents"), function()
        if not want("AutoNav") then return end
        local fix = R("FixNav")
        if fix then pcall(function() fix:FireServer() end) end
    end)

    onClient(R("PumpUIEvent"), function(who)
        if not want("AutoAir") then return end
        if who ~= nil and who ~= LocalPlayer.Name then return end
        local values = Workspace:FindFirstChild("Values")
        local pump = values and values:FindFirstChild("RepumpAirEvent")
        if pump then
            for _ = 1, 12 do
                if not want("AutoAir") then break end
                pcall(function() pump:FireServer() end)
                task.wait(0.08)
            end
        end
    end)

    onClient(R("FireUI"), function(fireId)
        if not want("AutoFire") then return end
        local fix = R("FixFire")
        if fix and fireId ~= nil then pcall(function() fix:FireServer(fireId) end) end
    end)

    onClient(R("HoleUI"), function(who, holeId)
        if not want("AutoHole") then return end
        if who ~= LocalPlayer.Name then return end
        local fix = R("HoleFix")
        if fix and holeId ~= nil then pcall(function() fix:FireServer(holeId) end) end
    end)

    onClient(R("LightUIEvent"), function(who)
        if not want("AutoLight") then return end
        if who ~= LocalPlayer.Name then return end
        task.wait(0.25)
        pcall(function()
            local gui = LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("FixLightMinigame")
            if not gui then return end
            local beingFixed = gui:FindFirstChild("LightBeingFixed")
            local fixLight = gui:FindFirstChild("FixLight", true)
            if beingFixed and fixLight then fixLight:FireServer(beingFixed.Value) end
        end)
    end)

    ui.Toggle(rep, "Auto-fix navigation", settings, "AutoNav", 1)
    ui.Toggle(rep, "Auto-refill air / O2 (on alarm)", settings, "AutoAir", 2)
    ui.Toggle(rep, "Auto-fix fires", settings, "AutoFire", 3)
    ui.Toggle(rep, "Auto-patch holes", settings, "AutoHole", 4)
    ui.Toggle(rep, "Auto-fix lights", settings, "AutoLight", 5)
    ui.Label(rep, "Each waits for the server to raise that problem, then fires the game's own fix remote -- no minigame. Fires/holes/lights only fix ones assigned to you. Instant fixes can look obvious and draw a votekick on busy servers.", 6, {Faded = true, Height = 48})

    -- ================= Instant fix =================
    local inst = ui.Section(list, "Instant fix", 3, "RustyPlane.Instant", true)
    ui.Toggle(inst, "Instant fix EVERYTHING", settings, "InstantFix", 1)
    ui.Label(inst, "One switch: resolves every repair above the moment its task reaches you, no matter which Auto toggles are off. The fastest, loudest option -- best for solo or private servers.", 2, {Faded = true, Height = 44})

    -- ================= Systems: O2 + Temp =================
    local sys = ui.Section(list, "Life support", 4, "RustyPlane.Sys", true)

    -- Auto pump O2: keep Air topped up whether or not the alarm fired.
    task.spawn(function()
        while alive do
            if settings.AutoO2 then
                pcall(function()
                    local values = Workspace:FindFirstChild("Values")
                    local air = values and values:FindFirstChild("Air")
                    local maxAir = values and values:FindFirstChild("MaxAir")
                    local pump = values and values:FindFirstChild("RepumpAirEvent")
                    if air and pump then
                        local cap = (maxAir and maxAir.Value) or 50
                        if air.Value < cap - 1 then
                            pump:FireServer()
                        end
                    end
                end)
            end
            task.wait(0.4)
        end
    end)

    -- Auto correct temp: nudge Temperature toward the target with a small deadband.
    task.spawn(function()
        while alive do
            if settings.AutoTemp then
                pcall(function()
                    local values = Workspace:FindFirstChild("Values")
                    local temp = values and values:FindFirstChild("Temperature")
                    local ac2 = R("ACTempChange")
                    if temp and ac2 then
                        local target = tonumber(settings.TempTarget) or 22
                        if temp.Value < target - 1 then
                            ac2:FireServer(true)   -- warmer
                        elseif temp.Value > target + 1 then
                            ac2:FireServer(false)  -- cooler
                        end
                    end
                end)
            end
            task.wait(0.5)
        end
    end)

    ui.Toggle(sys, "Auto pump O2 (keep air full)", settings, "AutoO2", 1)
    ui.Toggle(sys, "Auto correct temperature", settings, "AutoTemp", 2)
    ui.Slider(sys, "Target temperature", settings, "TempTarget", 3, {Min = 10, Max = 30, Step = 1, Suffix = "C"})
    ui.Label(sys, "Auto O2 tops the cabin air back up whenever it dips. Auto temp nudges the AC up/down to hold your target (default 22C). Both use the game's own buttons/remotes.", 4, {Faded = true, Height = 44})

    -- ================= Perks / early warnings =================
    local perks = ui.Section(list, "Perks (early warnings)", 5, "RustyPlane.Perks", true)

    onClient(R("OrnithologistBirdEvent"), function()
        if not settings.BirdWarn then return end
        notify("Bird strike!", "Incoming bird strike -- brace / fix headlights.", 5)
    end)
    onClient(R("MeteorologistEvent"), function(kind)
        if not settings.WeatherWarn then return end
        notify("Weather warning", tostring(kind) .. " incoming!", 5)
    end)

    ui.Toggle(perks, "Early bird-strike warning", settings, "BirdWarn", 1)
    ui.Toggle(perks, "Early weather warning", settings, "WeatherWarn", 2)
    ui.Label(perks, "The server sends these to everyone but the game only shows them to the Ornithologist / Meteorologist / ExperiencedPilot. These give you the same early heads-up on any class.", 3, {Faded = true, Height = 44})
end
