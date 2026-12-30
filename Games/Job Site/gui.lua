-- Dawn's Scriptbase
-- Games/Job Site/gui.lua   (Job Site)
--
-- Anti-cheat: none found (only Roblox's own TouchJump). Still, this tab only touches LOCAL
-- visuals (particle emitters on your client), sends nothing to the server.
--
-- Ghost fog: the mist/fog the ghost raises is ParticleEmitters named "Phase1Fog" (and, during
-- stronger activity, "Phase2Fog" etc.) sitting on "Mist" parts around the map. The game keeps
-- tweaking their Rate between BaseRate and OriginalRate, so just disabling them once isn't
-- enough; this keeps them off while the toggle is on, and restores them when it's off.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("JobSite")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {RemoveFog = false})

    local alive = true
    tab:Add(function() alive = false end)

    -- Everything we've switched off, so we can put it back exactly as it was.
    local disabled = {} -- [emitter] = true

    local function IsFog(inst)
        return inst:IsA("ParticleEmitter") and inst.Name:lower():find("fog", 1, true) ~= nil
    end

    local function Hide(emitter)
        if disabled[emitter] then return end
        disabled[emitter] = true
        pcall(function() emitter.Enabled = false end)
    end

    local function Restore()
        for emitter in pairs(disabled) do
            if emitter.Parent then pcall(function() emitter.Enabled = true end) end
        end
        table.clear(disabled)
    end

    -- Catch fog that streams in (new rooms, the ghost spawning more) right away.
    local addConn = Workspace.DescendantAdded:Connect(function(inst)
        if settings.RemoveFog and IsFog(inst) then Hide(inst) end
    end)
    tab:Add(function() addConn:Disconnect() end)

    task.spawn(function()
        while alive do
            if settings.RemoveFog then
                for _, inst in ipairs(Workspace:GetDescendants()) do
                    if IsFog(inst) and inst.Enabled then Hide(inst) end
                end
            end
            task.wait(0.5)
        end
    end)

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "JobSiteMain")
    local visuals = ui.Section(list, "Visuals", 1, "JobSite.Visuals", true)
    ui.Toggle(visuals, "Remove ghost fog (the mist the ghost raises)", settings, "RemoveFog", 1, function()
        Save()
        if not settings.RemoveFog then Restore() end
    end)
    ui.Label(visuals, "Clears the Phase fog particles around the map. Local only, nothing sent to the server.", 2, {Faded = true, Height = 30})
end
