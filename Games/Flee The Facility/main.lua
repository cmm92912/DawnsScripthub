-- Dawn's Scriptbase
-- Games/Flee The Facility/main.lua
--
-- Works two ways:
--   From Universal (Other > Dawn native, or the game detector): Universal runs
--   this file and passes itself in as `...`.
--   On its own: this loads Universal first (or updates it if it's already
--   running), then adds the Flee The Facility tab next to any game tabs
--   that are already there.

local UNIVERSAL = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/Universal/main.lua"

local Dawn = ...

if type(Dawn) ~= "table" or type(Dawn.AddGame) ~= "function" then
    Dawn = loadstring(game:HttpGet(UNIVERSAL, true))()
end

local BuildTab = Dawn.Fetch("Games/Flee The Facility/gui.lua")

Dawn.AddGame({
    Id = "FleeTheFacility", -- must match the Id in Universal/gamelist.lua
    Name = "Flee The Facility",
    Build = BuildTab
})

return Dawn
