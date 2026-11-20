
local GUI = {}

local BASE_URL =
    "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/main/Libraries/GUI/"

local function loadModule(path)
    local source = game:HttpGet(BASE_URL .. path)
    local chunk, err = loadstring(source)

    if not chunk then
        error("Dawn GUI: Failed to compile " .. path .. ": " .. tostring(err))
    end

    return chunk()
end

local Renderer = loadModule("renderer.lua")
local Button = loadModule("widgets/button.lua")

GUI.Renderer = Renderer

function GUI.CreateScreen(properties, parent)
    local screen = Renderer.Screen(properties)

    screen.Parent = parent or game:GetService("Players").LocalPlayer
        :WaitForChild("PlayerGui")

    return screen
end

function GUI.CreateButton(parent, options)
    return Button.Create(Renderer, parent, options)
end

function GUI.CreateBox(parent, properties)
    return Renderer.Box(parent, properties)
end

function GUI.CreateRoundedBox(parent, properties, radius)
    return Renderer.RoundedBox(parent, properties, radius)
end

function GUI.CreateText(parent, properties)
    return Renderer.Text(parent, properties)
end

function GUI.CreateScroll(parent, properties)
    return Renderer.Scroll(parent, properties)
end

function GUI.CreateStroke(parent, properties)
    return Renderer.Stroke(parent, properties)
end

function GUI.CreatePadding(parent, properties)
    return Renderer.Padding(parent, properties)
end

function GUI.CreateListLayout(parent, properties)
    return Renderer.ListLayout(parent, properties)
end

return GUI
