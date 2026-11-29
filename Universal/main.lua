-- Dawn's Scriptbase
-- Universal/main.lua

local BASE = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/"

-- Appends ?cb=<time> to every download so GitHub's raw cache can't serve stale files.
-- Turn this off once the script is stable.
local CACHE_BUST = true

-- Must not be a modifier key (Shift/Ctrl/Alt): the keybind widget rejects those.
local DEFAULT_TOGGLE_KEY = Enum.KeyCode.Insert

-- Run the game detector as soon as the GUI loads (it also runs from its button).
local AUTO_DETECT = true

-- Games that have a script. Keys are a PlaceId or a GameId (universe id).
-- Script is the repo path that gets loaded when "Run script" is pressed.
-- Example: [1234567890] = {Script = "Games/BlackHoleCore/main.lua"},
local SupportedGames = {}

-- Loading

local function Fetch(path)
    local url = BASE .. path

    if CACHE_BUST then
        url = url .. "?cb=" .. os.time()
    end

    local ok, source = pcall(function()
        return game:HttpGet(url, true)
    end)

    assert(ok, "Failed to download " .. path .. ": " .. tostring(source))

    local chunk, compileError = loadstring(source)

    assert(chunk, "Failed to compile " .. path .. ": " .. tostring(compileError))

    local ran, result = pcall(chunk)

    assert(ran, "Failed to run " .. path .. ": " .. tostring(result))

    -- An empty or missing file compiles fine and returns nothing; catch it here.
    assert(result ~= nil, path .. " returned nothing (missing file, empty file, or no return)")

    return result
end

-- Tries each path in order (handles "window stuff.lua" vs "windowstuff.lua").
local function FetchFirst(paths)
    local lastError

    for _, path in ipairs(paths) do
        local ok, result = pcall(Fetch, path)

        if ok then
            return result
        end

        lastError = result
    end

    error(lastError, 0)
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

-- Theme
-- Base colors come from guidraw.lua; the rest are derived from them.
-- Change these and everything follows.

local PanelColor = Color3.fromHex("1E1E4E")
local AccentColor = Color3.fromHex("1971C2")
local TextColor = Color3.fromHex("DEDAF5")

-- Outline color of the selected tab / list item. Guessed from your sketch.
local SelectedColor = Color3.fromHex("6741D9")

local White = Color3.new(1, 1, 1)

local themeColors = GUI.GetTheme("Dark").Colors

themeColors.Background = PanelColor
themeColors.Surface = PanelColor:Lerp(White, 0.08)
themeColors.SurfaceHover = PanelColor:Lerp(White, 0.14)
themeColors.SurfacePressed = PanelColor:Lerp(White, 0.20)

themeColors.Accent = AccentColor
themeColors.AccentHover = AccentColor:Lerp(White, 0.20)

themeColors.Text = TextColor
themeColors.TextSecondary = TextColor:Lerp(PanelColor, 0.35)
themeColors.TextDisabled = TextColor:Lerp(PanelColor, 0.65)

themeColors.Border = AccentColor

GUI.RegisterTheme("Dawns", {Colors = themeColors}, "Dark")
GUI.SetTheme("Dawns")

local Style = {
    Fill = PanelColor,
    Outline = AccentColor,
    Selected = SelectedColor,
    Text = TextColor,
    StrokeTransparency = 0.35
}

-- Universal GUI

local DrawGUI = Fetch("Universal/guidraw.lua")
local CreateCloseButton = Fetch("Universal/closefunction.lua")
local ApplyWindowBehavior = FetchFirst({
    "Universal/windowstuff.lua",
    "Universal/window%20stuff.lua"
})
local CreateRestoreFunction = Fetch("Universal/restorefunction.lua")
local CreateRestore = Fetch("Universal/restore.lua")
local CreateLayout = Fetch("Universal/layout.lua")
local BuildOtherTab = Fetch("Universal/othertab.lua")
local KeybindManager = Fetch("Libraries/Input/keybindmanager.lua")

local GuiData = DrawGUI(GUI)

GuiData.CloseButton = CreateCloseButton(GUI, GuiData)
GuiData.Window = ApplyWindowBehavior(GUI, GuiData)

local RestoreFunction = CreateRestoreFunction(GUI, GuiData)

GuiData.Restore = CreateRestore(GUI, GuiData, RestoreFunction)

-- Tabs

local layout = CreateLayout(GUI, GuiData, Style)

GuiData.Layout = layout

layout:AddSide("Universal", "Universal")
layout:AddSide("Game", "Current game")
layout:AddSide("Other", "Other")

local function Placeholder(page, text)
    local label = Instance.new("TextLabel")

    label.BackgroundTransparency = 1
    label.BorderSizePixel = 0
    label.Size = UDim2.new(1, 0, 0, 24)
    label.LayoutOrder = 2
    label.Text = text
    label.TextSize = 15
    label.Font = Enum.Font.GothamMedium
    label.TextColor3 = TextColor
    label.TextTransparency = 0.35
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = page.Frame
end

-- Universal

local universalMain = layout:AddTop("Universal", "Main", "Main")

for _, name in ipairs({"ESP", "Movement", "Misc"}) do
    Placeholder(layout:AddTop("Universal", name, name), name .. " tools will go here.")
end

-- Current game

local gameMain = layout:AddTop("Game", "Main", "Main")

Placeholder(gameMain, "Run the game detector (Other > Main) to see if this game has a script.")

-- Other

local otherMain = layout:AddTop("Other", "Main", "Main")

Placeholder(layout:AddTop("Other", "DawnNative", "Dawn native"), "Dawn's own scripts will go here.")
Placeholder(layout:AddTop("Other", "Others", "Others"), "Other scripts will go here.")

BuildOtherTab(GUI, GuiData, layout, otherMain, {
    Style = Style,
    Games = SupportedGames,
    AutoDetect = AUTO_DETECT,

    RunScript = function(entry)
        local run = Fetch(entry.Script)

        run(GUI, GuiData, layout)
    end
})

-- Toggle menu keybind (Universal > Main)

local TOGGLE_NAME = "ToggleMenu"

local keybinds = KeybindManager.new()

GuiData.Keybinds = keybinds

local function ToggleMenu()
    if GuiData.Screen:IsVisible() then
        GuiData.Screen:Hide()
    else
        GuiData.Restore.OnKeybind()
    end
end

-- The selector stores Control; the manager calls it Ctrl.
local function ToModifiers(binding)
    return {
        Ctrl = binding.Control,
        Shift = binding.Shift,
        Alt = binding.Alt
    }
end

local toggleSelector = GUI.CreateWidget("KeybindSelector", universalMain.Frame, {
    Name = "ToggleKeybind",
    Text = "Toggle menu keybind",

    -- Leaves room for the close button in the panel's top-right corner.
    Size = UDim2.new(1, -40, 0, 36),
    LayoutOrder = 1,

    Value = {Key = DEFAULT_TOGGLE_KEY},

    AllowMouse = false,
    AllowGamepad = false
})

GuiData.ToggleKeybind = toggleSelector

local initial = toggleSelector:GetBinding() or {Key = DEFAULT_TOGGLE_KEY}

keybinds:Register(TOGGLE_NAME, {
    Key = initial.Key,
    Modifiers = ToModifiers(initial),
    OnPress = ToggleMenu
})

toggleSelector.OnChanged:Connect(function(binding)
    if binding then
        keybinds:SetKey(TOGGLE_NAME, binding.Key, ToModifiers(binding))
        keybinds:SetEnabled(TOGGLE_NAME, true)
    else
        keybinds:SetEnabled(TOGGLE_NAME, false)
    end
end)

-- Don't fire the toggle while a new key is being captured. The re-enable is
-- delayed so the key that finishes the capture can't also toggle the menu.
toggleSelector.OnCaptureStarted:Connect(function()
    keybinds:SetManagerEnabled(false)
end)

local function ResumeKeybinds()
    task.delay(0.2, function()
        keybinds:SetManagerEnabled(true)
    end)
end

toggleSelector.OnCaptureEnded:Connect(ResumeKeybinds)
toggleSelector.OnCaptureCancelled:Connect(ResumeKeybinds)

-- Start on Universal

layout:SelectSide("Universal")

-- Cleanup

GuiData.Screen:GetInstance().Destroying:Connect(function()
    keybinds:Destroy()
end)

return GuiData
