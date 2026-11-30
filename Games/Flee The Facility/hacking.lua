-- Dawn's Scriptbase
-- Games/Flee The Facility/hacking.lua
-- FTF > Main > Hacking: the "Never fail" module.
--
-- How FTF's skill check works (from recordings):
--   1. The server sets your TempPlayerStatsModule.TimingGoalPosition (not 0 = a check is up).
--   2. When you press, your client sends RemoteEvent:FireServer("Input", "Action", true),
--      decides hit or miss itself, and sends FireServer("SetPlayerMinigameResult", true/false).
--   3. A miss gets you kicked off the computer and shows the beast an error icon.
--
-- Modes:
--   No-miss  a miss is sent as a hit; if you don't press at all, a hit is sent just
--            before the check runs out.
--   Auto     a hit is sent for you after a short random delay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

local NO_PRESS_TIMEOUT = 2.0    -- the game's checks last about 2.5s
local AUTO_MIN_DELAY = 0.4
local AUTO_MAX_DELAY = 1.2

return function(tab, section, firstOrder)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("FTF")

    if settings.NeverFailMode ~= "Auto" then
        settings.NeverFailMode = "NoMiss"
    end

    local enabled = false
    local remote = nil
    local check = {Id = 0, Resolved = true}
    local goalConnection = nil
    local watchedGoal = nil
    local oldNamecall = nil
    local hooked = false
    local warnedNoHook = false

    local function Remote()
        if not remote or not remote.Parent then
            remote = ReplicatedStorage:FindFirstChild("RemoteEvent")
        end

        return remote
    end

    local function SendHit(reason)
        local event = Remote()

        if not event then
            return
        end

        check.Resolved = true

        event:FireServer("Input", "Action", true)
        event:FireServer("SetPlayerMinigameResult", true)

        task.delay(0.1, function()
            event:FireServer("Input", "Action", false)
        end)

        Dawn.Log("Event", "Never fail: " .. reason)
    end

    -- No-miss needs to see what the game sends; without hooking it works like Auto.
    local function EffectiveMode()
        if settings.NeverFailMode == "NoMiss" and not hooked then
            if not warnedNoHook then
                warnedNoHook = true
                Dawn.Log("Warning", "Never fail: your executor can't hook remotes, so No-miss works like Auto")
            end

            return "Auto"
        end

        return settings.NeverFailMode
    end

    local function InstallHook()
        if hooked or type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
            return
        end

        local wrap = type(newcclosure) == "function" and newcclosure or function(f) return f end

        local ok = pcall(function()
            oldNamecall = hookmetamethod(game, "__namecall", wrap(function(self, ...)
                if enabled and self == remote
                    and not (type(checkcaller) == "function" and checkcaller())
                    and getnamecallmethod() == "FireServer" then

                    local action, value = ...

                    if action == "SetPlayerMinigameResult" then
                        check.Resolved = true

                        if value == false then
                            task.spawn(Dawn.Log, "Event", "Never fail: turned a miss into a hit")

                            return oldNamecall(self, "SetPlayerMinigameResult", true)
                        end
                    end
                end

                return oldNamecall(self, ...)
            end))
        end)

        hooked = ok and oldNamecall ~= nil
    end

    local function RemoveHook()
        if hooked then
            pcall(function()
                hookmetamethod(game, "__namecall", oldNamecall)
            end)
        end

        hooked = false
        oldNamecall = nil
    end

    local function OnGoalChanged(value)
        if not enabled then
            return
        end

        if value == 0 then
            check.Resolved = true
            return
        end

        -- A new skill check.
        check = {Id = check.Id + 1, Resolved = false}

        local id = check.Id
        local mode = EffectiveMode()
        local delay = mode == "Auto"
            and (AUTO_MIN_DELAY + math.random() * (AUTO_MAX_DELAY - AUTO_MIN_DELAY))
            or NO_PRESS_TIMEOUT

        task.delay(delay, function()
            if enabled and check.Id == id and not check.Resolved
                and watchedGoal and watchedGoal.Value ~= 0 then

                SendHit(mode == "Auto" and "hit a skill check for you" or "you didn't press, so it sent a hit")
            end
        end)
    end

    -- Follows your TimingGoalPosition (it's replaced when you respawn).
    local function Watch()
        local stats = LocalPlayer:FindFirstChild("TempPlayerStatsModule")
        local goal = stats and stats:FindFirstChild("TimingGoalPosition")

        if goal == watchedGoal then
            return
        end

        if goalConnection then
            goalConnection:Disconnect()
            goalConnection = nil
        end

        watchedGoal = goal

        if goal then
            goalConnection = goal.Changed:Connect(OnGoalChanged)
        end
    end

    local function Stop()
        enabled = false
        RemoveHook()

        if goalConnection then
            goalConnection:Disconnect()
            goalConnection = nil
        end

        watchedGoal = nil
    end

    tab:AddModule({
        Id = "NeverFail",
        Name = "Never fail (hacking)",

        OnEnable = function()
            enabled = true
            Remote()
            InstallHook()
            Watch()

            task.spawn(function()
                while enabled do
                    Watch()
                    task.wait(1)
                end
            end)
        end,

        OnDisable = Stop
    })

    tab:Add(Stop)

    -- UI
    tab:CreateModuleRow("NeverFail", section, {Text = "Never fail", LayoutOrder = firstOrder})

    ui.Choice(section, "Mode", settings, "NeverFailMode", firstOrder + 1, {
        {Text = "No-miss (misses count as hits)", Value = "NoMiss"},
        {Text = "Auto (does them for you)", Value = "Auto"}
    }, function()
        Dawn.GameConfig.Save()
    end)

    ui.Label(section, "No-miss: missing or not pressing a skill check has no consequence. "
        .. "Auto: hits every skill check for you after a short random delay.",
        firstOrder + 2, {Faded = true, Height = 34})

    return {
        IsHooked = function() return hooked end
    }
end
