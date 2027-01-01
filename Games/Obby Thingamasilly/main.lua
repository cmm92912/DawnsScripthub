-- Dawn's Scriptbase
-- Games/Obby Thingamasilly/main.lua

local UNIVERSAL = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/Universal/main.lua"

local Dawn = ...

if type(Dawn) ~= "table" or type(Dawn.AddGame) ~= "function" then
    Dawn = loadstring(game:HttpGet(UNIVERSAL, true))()
end

local BuildTab = Dawn.Fetch("Games/Obby Thingamasilly/gui.lua")

Dawn.AddGame({
    Id = "ObbyThingamasilly", -- must match the Id in Universal/gamelist.lua
    Name = "obby with a thingamasilly at the end!!",
    Build = BuildTab
})

return Dawn
