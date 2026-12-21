-- Dawn's Scriptbase
-- Games/Every Jump/gui.lua
--
-- From the dump (PlaceId 73287158997743, "Every Jump..."):
--   Your run lives in Workspace.Players.<you> (JumpCount, StartTick, Hardmode, Practice, RandomNumber).
--   The path is built piece by piece in Workspace.Obby.Path<N> from segment models in
--   ReplicatedStorage.Segments (Start / End parts, SectionLengthInBeats), in the order picked by
--   ReplicatedStorage.Queue (+ FakeRandom, GetPathPosition, CustomTrack).
-- First step: save that code so the path preview and auto-jump can follow it exactly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI
    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "EveryJumpMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Every Jump] " .. msg) end

    local research = ui.Section(list, "Research", 1, "EveryJump.Research", true)
    ui.Button(research, "Save game code (path queue, segments, jump scripts)", 1, function()
        if type(decompile) ~= "function" then log("Error", "Executor has no decompile") return end
        task.spawn(function()
            local out = {}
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
            for _, n in ipairs({"Queue", "QueuePractice", "QueueHardMode", "QueuePracticeHardMode", "FakeRandom",
                "GetPathPosition", "CustomTrack"}) do
                add(ReplicatedStorage:FindFirstChild(n))
            end
            local ps = Players.LocalPlayer:FindFirstChild("PlayerScripts")
            for _, s in ipairs(ps and ps:GetChildren() or {}) do
                if s:IsA("LocalScript") and s.Name ~= "PlayerScriptsLoader" and s.Name ~= "RbxCharacterSounds" then add(s) end
            end
            local char = Players.LocalPlayer.Character
            for _, s in ipairs(char and char:GetChildren() or {}) do
                if s:IsA("LocalScript") and s.Name ~= "Animate" then add(s) end
            end
            local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
            for _, s in ipairs(pg and pg:GetDescendants() or {}) do
                if s:IsA("LocalScript") then add(s) end
            end
            local path = Dawn.Storage.WriteText("Dumps/Every Jump Code " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt",
                table.concat(out, "\n"))
            log("Event", "Saved " .. #out .. " scripts to " .. tostring(path))
        end)
    end)
    ui.Label(research, "Press once, then tell Claude. Auto-jump and the path preview get built from it.",
        2, {Faded = true, Height = 30})
end
