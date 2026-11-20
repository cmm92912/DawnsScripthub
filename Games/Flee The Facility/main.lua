
local BASE_URL = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/main/"

local function loadModule(path)
    local source = game:HttpGet(BASE_URL .. path)
    local chunk, err = loadstring(source)

    if not chunk then
        error("Dawn FTF: Failed to compile " .. path .. ": " .. tostring(err))
    end

    return chunk()
end

-- Shared libraries
local GUI = loadModule("Libraries/GUI/init.lua")

-- Game components
local createGUI = loadModule("Games/Flee%20The%20Facility/gui.lua")

-- Assemble and initialize
local screen = createGUI(GUI)

print("Dawn Flee The Facility loaded!")

return {
    GUI = screen,
}
