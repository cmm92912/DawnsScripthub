-- Dawn's Scriptbase
-- Universal/main.lua

local BASE = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/"

-- Appends ?cb=<time> to every download so GitHub's raw cache can't serve stale files.
-- Turn this off once the script is stable.
local CACHE_BUST = true

-- Must not be a modifier key (Shift/Ctrl/Alt): the keybind widget rejects those.
local DEFAULT_TOGGLE_KEY = Enum.KeyCode.Insert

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
-- Change these three and everything follows.

local PanelColor = Color3.fromHex("1E1E4E")
local AccentColor = Color3.fromHex("1971C2")
local TextColor = Color3.fromHex("DEDAF5")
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

-- Universal GUI

local DrawGUI = Fetch("Universal/guidraw.lua")
local CreateCloseButton = Fetch("Universal/closefunction.lua")
local ApplyWindowBehavior = FetchFirst({
    "Universal/windowstuff.lua",
    "Universal/window%20stuff.lua"
})
local CreateRestoreFunction = Fetch("Universal/restorefunction.lua")
local CreateRestore = Fetch("Universal/restore.lua")
local KeybindManager = Fetch("Libraries/Input/keybindmanager.lua")

local GuiData = DrawGUI(GUI)

GuiData.CloseButton = CreateCloseButton(GUI, GuiData)
GuiData.Window = ApplyWindowBehavior(GUI, GuiData)

local RestoreFunction = CreateRestoreFunction(GUI, GuiData)

GuiData.Restore = CreateRestore(GUI, GuiData, RestoreFunction)

-- Toggle menu keybind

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

local toggleSelector = GUI.CreateWidget("KeybindSelector", GuiData.Panel, {
    Name = "ToggleKeybind",
    Text = "Toggle menu keybind",

    Position = UDim2.fromOffset(20, 16),
    Size = UDim2.new(1, -80, 0, 36),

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

-- Cleanup

GuiData.Screen:GetInstance().Destroying:Connect(function()
    keybinds:Destroy()
end)

return GuiData
