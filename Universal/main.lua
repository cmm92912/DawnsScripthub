-- Dawn's Scriptbase
-- Universal/main.lua

local BASE = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/"

-- Downloads a file from the repo, compiles it, runs it, and returns what it returns.
-- Any failure tells you exactly which file broke.
local function Fetch(path)
    local ok, source = pcall(function()
        return game:HttpGet(BASE .. path, true)
    end)

    assert(ok, "Failed to download " .. path .. ": " .. tostring(source))

    local chunk, compileError = loadstring(source)

    assert(chunk, "Failed to compile " .. path .. ": " .. tostring(compileError))

    local ran, result = pcall(chunk)

    assert(ran, "Failed to run " .. path .. ": " .. tostring(result))

    return result
end

-- GUI framework

local SystemFiles = {
    "Component", "Event", "Cleanup", "Theme", "Animation", "Bounds",
    "Scale", "Layout", "Container", "Input", "Clipping", "State",
    "Focus", "Screen", "Manager", "Renderer"
}

local WidgetFiles = {
    "Button", "Checkbox", "Switch", "Label", "TextField", "Slider",
    "Dropdown", "ColorPicker", "ScrollPanel", "TabPanel", "ProgressBar",
    "Tooltip", "NumberField", "KeybindSelector", "Window", "Collapsible",
    "Notification", "Dialog", "ContextMenu"
}

-- Dependency name -> file name, only where they differ
local FileNameOverrides = {
    KeybindSelector = "keybind"
}

local Dependencies = {}

for _, name in ipairs(SystemFiles) do
    Dependencies[name] = Fetch("Libraries/GUI/" .. name:lower() .. ".lua")
end

for _, name in ipairs(WidgetFiles) do
    local fileName = FileNameOverrides[name] or name:lower()

    Dependencies[name] = Fetch("Libraries/GUI/widgets/" .. fileName .. ".lua")
end

local Initialize = Fetch("Libraries/GUI/init.lua")

assert(type(Initialize) == "function", "init.lua did not return Initialize")

local GUI = Initialize(Dependencies)

-- Universal GUI

local DrawGUI = Fetch("Universal/guidraw.lua")
local CreateCloseButton = Fetch("Universal/closefunction.lua")

local GuiData = DrawGUI(GUI)

GuiData.CloseButton = CreateCloseButton(GUI, GuiData)

local label = Instance.new("TextLabel")

label.Name = "TestLabel"
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.5)
label.Size = UDim2.fromScale(0.8, 0.2)

label.BackgroundTransparency = 1
label.BorderSizePixel = 0

label.Text = "It worked :D"
label.TextSize = 24
label.Font = Enum.Font.GothamMedium
label.TextColor3 = Color3.fromHex("DEDAF5")
label.TextTransparency = 0.35

label.Parent = GuiData.Panel

GuiData.TestLabel = label

return GuiData
