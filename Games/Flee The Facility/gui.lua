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
--   (dumps + recordings are in Other > Tools; FTF adds its keywords and map there)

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

    -- Tools: FTF's extras for Other > Tools (dumps + recordings). Its keywords and
    -- map objects are included, and the round's map is watched while recording.

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "FTF",
            Keywords = KEYWORDS,
            NeverCollapse = NEVER_COLLAPSE,

            ValueRoots = function()
                local mapValue = game:GetService("ReplicatedStorage"):FindFirstChild("CurrentMap")

                return {mapValue and mapValue.Value or nil}
            end
        }))
    end
end
