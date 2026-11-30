-- Dawn's Scriptbase
-- Games/Flee The Facility/gui.lua
--
-- Builds the Flee The Facility tab. Universal calls this again every time it
-- updates, so it should only build the tab. Anything it starts (connections,
-- loops) goes to tab:Add(...) so it's stopped before the rebuild.
-- tab.Data keeps values across rebuilds.
--
--   Main   hacking: Never fail (hacking.lua)
--   ESP    beast, players, computers, freeze pods, exits, vents + notifications (esp.lua)
--   Tools  game dumps and recordings (for building FTF features)

-- Map objects that are never collapsed in dumps.
local NEVER_COLLAPSE = {"ComputerTable", "FreezePod", "ExitDoor", "Vent", "Screen", "PodTrigger"}

local KEYWORDS = {
    "Computer", "PC", "Hack", "Freeze", "Pod", "Exit", "Door", "Vent", "Crawl",
    "Beast", "Hammer", "Rope", "Skill", "Timing", "Minigame", "Action", "Captured",
    "Escaped", "Map", "Round", "Timer", "Status", "Survivor"
}

return function(tab)
    local GUI = tab.GUI
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    -- Main: hacking

    local mainPage = tab:AddTop("Main", "Main")
    local mainList = ui.ScrollPage(mainPage, "FTFMain")
    local hackSection = ui.Section(mainList, "Hacking", 1, "FTF.Hacking", true)

    Dawn.Fetch("Games/Flee The Facility/hacking.lua")(tab, hackSection, 1)

    -- ESP + notifications

    local BuildESP = Dawn.Fetch("Games/Flee The Facility/esp.lua")

    BuildESP(tab)

    -- Tools ----------------------------------------------------------------------

    local tools = tab:AddTop("Tools", "Tools")
    local list = ui.ScrollPage(tools, "FTFTools")

    local toolSettings = Dawn.GameConfig.Section("FTFTools")

    if type(toolSettings.RecordLength) ~= "number" then toolSettings.RecordLength = 3 end
    if type(toolSettings.RecordCountdown) ~= "number" then toolSettings.RecordCountdown = 1 end

    local function SaveGame()
        Dawn.GameConfig.Save()
    end

    local dumpSection = ui.Section(list, "Dump game info", 1, "FTF.Dump", true)
    local recordSection = ui.Section(list, "Record", 2, "FTF.Record", true)

    -- Dumps

    ui.Label(dumpSection, "Saves FTF's structure to Dawn's Scripthub/Dumps/. The label is just so you know "
        .. "which is which.", 1, {Faded = true, Height = 34})

    local dumpStatus = ui.Label(dumpSection, "", 10, {Faded = true, Height = 34})
    local busy = false

    local function Dump(label)
        if busy then
            return
        end

        busy = true
        dumpStatus.Text = "Dumping (" .. label .. ")... this can take a few seconds."

        local Dumper = Dawn.Fetch("Universal/dumper.lua")
        local ok, path, lineCount, text = pcall(Dumper, Dawn, {
            Label = "FTF " .. label,
            Keywords = KEYWORDS,
            NeverCollapse = NEVER_COLLAPSE
        })

        busy = false

        if not ok then
            dumpStatus.Text = "Dump failed: " .. tostring(path)
        elseif path then
            dumpStatus.Text = "Saved " .. lineCount .. " lines to " .. path
        elseif type(setclipboard) == "function" then
            setclipboard(text)
            dumpStatus.Text = "Your executor can't save files, so the dump (" .. lineCount .. " lines) was copied to your clipboard."
        else
            dumpStatus.Text = "Your executor can't save files or copy to the clipboard."
        end
    end

    for index, label in ipairs({"Survivor", "Beast", "Lobby"}) do
        local button = ui.Button(dumpSection, "Dump (" .. string.lower(label) .. ")", 1 + index, function()
            Dump(label)
        end, 180)

        button:GetInstance().Name = "Dump" .. label
    end

    -- Recording

    ui.Label(recordSection, "Records everything that happens (remotes in and out, value changes, objects "
        .. "added/removed, your character's state) and saves it to Dawn's Scripthub/Dumps/.",
        1, {Faded = true, Height = 48})

    ui.Slider(recordSection, "Length", toolSettings, "RecordLength", 2,
        {Min = 1, Max = 30, Step = 0.5, TypeMax = 120, Suffix = "s"}, SaveGame)
    ui.Slider(recordSection, "Countdown before recording", toolSettings, "RecordCountdown", 3,
        {Min = 0, Max = 10, Step = 0.5, TypeMax = 60, Suffix = "s"}, SaveGame)

    local recordStatus = ui.Label(recordSection, "", 10, {Faded = true, Height = 34})

    local function Record()
        if busy then
            return
        end

        busy = true

        local ok, err = pcall(function()
            local countdown = toolSettings.RecordCountdown

            while countdown > 0 do
                recordStatus.Text = "Starting in " .. string.format("%.1f", countdown) .. "s..."

                local step = math.min(countdown, 0.25)

                task.wait(step)
                countdown = countdown - step
            end

            local ReplicatedStorage = game:GetService("ReplicatedStorage")
            local Players = game:GetService("Players")

            local mapValue = ReplicatedStorage:FindFirstChild("CurrentMap")
            local map = mapValue and mapValue.Value or nil

            local valueRoots = {}

            for _, player in ipairs(Players:GetPlayers()) do
                table.insert(valueRoots, player:FindFirstChild("TempPlayerStatsModule"))
            end

            for _, name in ipairs({"ComputersLeft", "GameStatus", "GameTimer", "CurrentMap"}) do
                table.insert(valueRoots, ReplicatedStorage:FindFirstChild(name))
            end

            table.insert(valueRoots, map)

            local Recorder = Dawn.Fetch("Universal/recorder.lua")
            local path, count, text, hooked = Recorder(Dawn, {
                Label = "FTF",
                Duration = toolSettings.RecordLength,
                ValueRoots = valueRoots,
                AddRemoveRoots = {map},
                OnStatus = function(text)
                    recordStatus.Text = text
                end
            })

            local note = hooked and "" or " (outgoing remotes weren't recorded: your executor can't hook)"

            if path then
                recordStatus.Text = "Saved " .. count .. " events to " .. path .. note
            elseif type(setclipboard) == "function" then
                setclipboard(text)
                recordStatus.Text = "Couldn't save the file, so it was copied to your clipboard (" .. count .. " events)." .. note
            else
                recordStatus.Text = "Couldn't save the file or copy it." .. note
            end
        end)

        busy = false

        if not ok then
            recordStatus.Text = "Recording failed: " .. tostring(err)
        end
    end

    local recordButton = ui.Button(recordSection, "Record", 4, Record, 180)

    recordButton:GetInstance().Name = "Record"
end
