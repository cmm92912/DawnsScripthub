-- Dawn's Scriptbase
-- Games/Rusty Plane/main.lua

local UNIVERSAL = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/Universal/main.lua"

local Dawn = ...

if type(Dawn) ~= "table" or type(Dawn.AddGame) ~= "function" then
    Dawn = loadstring(game:HttpGet(UNIVERSAL, true))()
end

local BuildTab = Dawn.Fetch("Games/Rusty Plane/gui.lua")

Dawn.AddGame({
    Id = "RustyPlane", -- must match the Id in Universal/gamelist.lua
    Name = "Rusty Plane GAEM",
    Build = BuildTab
})

return Dawn
