-- Dawn's Scriptbase
-- Games/Job Site/gui.lua   (Job Site)
--
-- Anti-cheat: none found (only Roblox's own TouchJump). This tab only touches LOCAL visuals
-- (Lighting, Atmosphere, local particle emitters), sends nothing to the server.
--
-- Fog comes from three places, so the toggle fights all of them and re-applies on a loop,
-- because the game keeps setting them back (on death/spectate and some challenges):
--   1. Atmosphere (in Lighting, or parked in ReplicatedStorage): Haze/Density cranked up.
--      The thick grey screen fog is Atmosphere Haze=10 Density=1.
--   2. Lighting.FogStart / FogEnd pulled in close (Blindness/Found Footage challenges, death).
--   3. "Phase1Fog"/"Phase2Fog" ParticleEmitters on "Mist" parts (the ghost's rising mist).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("JobSite")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {RemoveFog = false})

    local alive = true
    tab:Add(function() alive = false end)

    -- Particle fog we've switched off, so we can put it back.
    local disabled = {}
    local function IsFog(inst)
        return inst:IsA("ParticleEmitter") and inst.Name:lower():find("fog", 1, true) ~= nil
    end
    local function HideParticle(emitter)
        if disabled[emitter] then return end
        disabled[emitter] = true
        pcall(function() emitter.Enabled = false end)
    end

    local addConn = Workspace.DescendantAdded:Connect(function(inst)
        if settings.RemoveFog and IsFog(inst) then HideParticle(inst) end
    end)
    tab:Add(function() addConn:Disconnect() end)

    local function Atmosphere()
        return Lighting:FindFirstChildOfClass("Atmosphere") or ReplicatedStorage:FindFirstChildOfClass("Atmosphere")
    end

    local function Clear()
        -- Atmosphere: flatten haze/density and park it out of Lighting (what the game does alive).
        local atmos = Atmosphere()
        if atmos then
            pcall(function() atmos.Haze = 0 end)
            pcall(function() atmos.Density = 0 end)
            pcall(function() if atmos.Parent == Lighting then atmos.Parent = ReplicatedStorage end end)
        end
        -- Lighting distance fog: push it far away.
        pcall(function() Lighting.FogEnd = 1e6 end)
        pcall(function() Lighting.FogStart = 0 end)
        -- Particle mist.
        for _, inst in ipairs(Workspace:GetDescendants()) do
            if IsFog(inst) and inst.Enabled then HideParticle(inst) end
        end
    end

    task.spawn(function()
        while alive do
            if settings.RemoveFog then pcall(Clear) end
            task.wait(0.3)
        end
    end)

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "JobSiteMain")
    local visuals = ui.Section(list, "Visuals", 1, "JobSite.Visuals", true)
    ui.Toggle(visuals, "Remove fog (screen haze, distance fog, and ghost mist)", settings, "RemoveFog", 1, function()
        Save()
        if settings.RemoveFog then
            pcall(Clear)
        else
            -- Let the game take fog back; restore the particles we disabled.
            for emitter in pairs(disabled) do
                if emitter.Parent then pcall(function() emitter.Enabled = true end) end
            end
            table.clear(disabled)
        end
    end)
    ui.Label(visuals, "Clears the grey screen haze, distance fog and ghost mist. Local only; keeps re-applying since the game resets it. Turn off to hand fog back to the game.", 2, {Faded = true, Height = 44})
end
