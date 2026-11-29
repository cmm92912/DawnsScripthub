local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Root = ReplicatedStorage.Libraries.GUI
local Initialize = require(Root)
local Showcase = require(ReplicatedStorage.GUIShowcase)

local Dependencies = {}

for _, module in ipairs(Root:GetChildren()) do
    if module:IsA("ModuleScript") then
        local name = module.Name
        Dependencies[name:sub(1, 1):upper() .. name:sub(2)] =
            require(module)
    end
end

local WidgetNames = {
    button = "Button",
    checkbox = "Checkbox",
    switch = "Switch",
    label = "Label",
    textfield = "TextField",
    slider = "Slider",
    dropdown = "Dropdown",
    colorpicker = "ColorPicker",
    scrollpanel = "ScrollPanel",
    tabpanel = "TabPanel",
    progressbar = "ProgressBar",
    tooltip = "Tooltip",
    numberfield = "NumberField",
    keybind = "KeybindSelector",
    window = "Window",
    collapsible = "Collapsible",
    notification = "Notification",
    dialog = "Dialog",
    contextmenu = "ContextMenu"
}

for filename, name in pairs(WidgetNames) do
    Dependencies[name] = require(Root.widgets[filename])
end

local GUI = Initialize(Dependencies)

Showcase(GUI)
