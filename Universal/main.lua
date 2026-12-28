-- Dawn's Scriptbase
-- Universal/main.lua
--
-- Running this again, yourself or from a game script, updates Universal in place:
-- the running copy is removed, the newest files are downloaded, and the game
-- tabs, keybinds, open tabs, opacity and window position/size come back.
-- Opacity and keybinds are also saved to "Dawn's Scripthub/Settings.json" in the
-- executor's workspace, so they come back after rejoining too.
--
-- Game scripts add their tab with Dawn.AddGame. See Games/Flee The Facility/main.lua.

local BASE = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/"

-- Appends ?cb=<time> to every download so GitHub's raw cache can't serve stale files.
-- Turn this off once the script is stable.
local CACHE_BUST = true

-- Must not be a modifier key (Shift/Ctrl/Alt): the keybind widget rejects those.
local DEFAULT_TOGGLE_KEY = Enum.KeyCode.Insert

-- Run the game detector (Other > Main) when the GUI loads. It only fills in the
-- detector; a game's tab is added when you press "Run script".
local AUTO_DETECT = true

-- Where the running copy is kept, so the next run can find and replace it.
local GLOBAL_NAME = "DawnsUniversal"
local STATE_FORMAT = 1

local Env = (type(getgenv) == "function" and getgenv()) or shared

-- Loading

local function Download(path)
    local url = BASE .. (path:gsub(" ", "%%20"))

    if CACHE_BUST then
        url = url .. "?cb=" .. os.time()
    end

    local ok, source = pcall(function()
        return game:HttpGet(url, true)
    end)

    assert(ok, "Failed to download " .. path .. ": " .. tostring(source))

    -- Named Dawn/<path>, so errors say which Dawn file they came from (the watchdog uses this).
    local chunk, compileError = loadstring(source, "=Dawn/" .. path)

    assert(chunk, "Failed to compile " .. path .. ": " .. tostring(compileError))

    return chunk
end

-- Loads a module file and returns what it returns.
local function Fetch(path)
    local ran, result = pcall(Download(path))

    assert(ran, "Failed to run " .. path .. ": " .. tostring(result))

    -- An empty or missing file compiles fine and returns nothing; catch it here.
    assert(result ~= nil, path .. " returned nothing (missing file, empty file, or no return)")

    return result
end

-- Runs a script file with arguments (game scripts get Dawn this way).
local function RunScript(path, ...)
    local ran, result = pcall(Download(path), ...)

    assert(ran, "Failed to run " .. path .. ": " .. tostring(result))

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

-- Universal files (all downloaded before anything on screen changes, so a
-- broken file leaves the running copy alone)

local DrawGUI = Fetch("Universal/guidraw.lua")
local CreateCloseButton = Fetch("Universal/closefunction.lua")
local ApplyWindowBehavior = FetchFirst({
    "Universal/windowstuff.lua",
    "Universal/window stuff.lua"
})
local CreateRestoreFunction = Fetch("Universal/restorefunction.lua")
local CreateRestore = Fetch("Universal/restore.lua")
local CreateLayout = Fetch("Universal/layout.lua")
local BuildOtherTab = Fetch("Universal/othertab.lua")
local BuildNativeTab = Fetch("Universal/nativetab.lua")
local CreateKeybinds = Fetch("Universal/keybinds.lua")
local CreateGameTabs = Fetch("Universal/gametabs.lua")
local GameList = Fetch("Universal/gamelist.lua")
local CreateSettings = Fetch("Universal/settings.lua")
local CreateStorage = Fetch("Universal/storage.lua")
local CreateLogger = Fetch("Universal/logger.lua")
local CreateModules = Fetch("Universal/modules.lua")
local BuildActiveModules = Fetch("Universal/activemodules.lua")
local BuildDebugTab = Fetch("Universal/debugtab.lua")
local BuildESP = Fetch("Universal/esp.lua")
local CreateUI = Fetch("Universal/ui.lua")
local BuildMovement = Fetch("Universal/movement.lua")
local BuildTeleport = Fetch("Universal/teleport.lua")
local BuildTools = Fetch("Universal/tools.lua")
local BuildServers = Fetch("Universal/servers.lua")
local BuildAutoLoad = Fetch("Universal/autoload.lua")
local BuildKeyRemap = Fetch("Universal/keyremap.lua")
local BuildDebugTools = Fetch("Universal/debugtools.lua")
local KeybindManager = Fetch("Libraries/Input/keybindmanager.lua")

-- Replace the running copy

-- Copies from before this update didn't register themselves; find them by name.
local function RemoveOldScreens()
    local player = game:GetService("Players").LocalPlayer
    local containers = {player and player:FindFirstChildOfClass("PlayerGui")}

    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and hui then table.insert(containers, hui) end
    end
    pcall(function() table.insert(containers, game:GetService("CoreGui")) end)

    for _, container in ipairs(containers) do
        local ok, children = pcall(container.GetChildren, container)
        for _, child in ipairs(ok and children or {}) do
            if child:IsA("ScreenGui")
                and (child.Name == "DawnsUniversal" or child.Name == "DawnsRestore") then

                pcall(child.Destroy, child)
            end
        end
    end
end

local Saved = nil
local Dawn = nil
local previous = Env[GLOBAL_NAME]

-- Crash protection (Universal/watchdog.lua): one copy per session, on its own thread.
-- A reload is expected, so the old copy going quiet isn't treated as a crash.
local Watchdog = nil
do
    local ok, result = pcall(Fetch, "Universal/watchdog.lua")
    if ok and type(result) == "table" then
        Watchdog = result
        pcall(Watchdog.ExpectReload, 25)
    else
        warn("[Scriptbase] Crash protection didn't load: " .. tostring(result))
    end
end

if type(previous) == "table" then
    if type(previous.Export) == "function" then
        local ok, state = pcall(previous.Export)

        if ok and type(state) == "table" and state.Format == STATE_FORMAT then
            Saved = state
        elseif not ok then
            warn("[Scriptbase] Couldn't read the running copy's state: " .. tostring(state))
        end
    end

    if type(previous.Destroy) == "function" then
        local ok, err = pcall(previous.Destroy)

        if not ok then
            warn("[Scriptbase] Couldn't remove the running copy: " .. tostring(err))
        end
    end

    -- Reuse the same table, so scripts that kept a reference to Dawn keep working.
    Dawn = previous
    table.clear(Dawn)
end

RemoveOldScreens()

Dawn = Dawn or {}
Env[GLOBAL_NAME] = Dawn

-- Widget tracking
-- Every widget this copy creates is remembered, so an update can destroy them
-- all (some widgets hold input connections that outlive their frames otherwise).
-- While a game tab builds, its widgets also go to that game's cleanup.

local trackedWidgets = setmetatable({}, {__mode = "k"})
local collectors = {}

local function Track(component)
    if type(component) == "table" and type(component.Destroy) == "function" then
        trackedWidgets[component] = true

        local collector = collectors[#collectors]

        if collector then
            collector:Add(component)
        end
    end

    return component
end

local Tracker = {
    Begin = function(cleanup)
        table.insert(collectors, cleanup)
    end,

    End = function()
        table.remove(collectors)
    end,

    DestroyAll = function()
        local list = {}

        for component in pairs(trackedWidgets) do
            table.insert(list, component)
        end

        for _, component in ipairs(list) do
            pcall(function()
                component:Destroy()
            end)
        end
    end
}

do
    local constructors = {"CreateWidget", "CreateToggle", "CreateCollapsibleSection", "Notify", "Alert", "Confirm"}

    for _, name in ipairs(WidgetFiles) do
        table.insert(constructors, "Create" .. name)
    end

    for _, name in ipairs(constructors) do
        local original = GUI[name]

        if type(original) == "function" then
            GUI[name] = function(...)
                return Track(original(...))
            end
        end
    end
end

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

-- Removing this copy
-- Defined before anything is built, so even a copy that failed halfway through
-- cleans up when its screen goes away.

local GuiData, Games, Keybinds, keybindManager, Modules, Logger

-- Universal features ("modules") give their connections/loops to this, so
-- destroying the menu turns them all off.
local ModuleCleanup = GUI.CreateCleanup()

local destroyed = false

local function DestroyCopy()
    if destroyed then
        return
    end

    destroyed = true

    if Watchdog then pcall(Watchdog.Detach) end

    -- Switch every module off first, so nothing keeps running.
    if Modules then
        pcall(Modules.Destroy)
    end

    pcall(function()
        ModuleCleanup:Destroy()
    end)

    if Games then
        pcall(Games.Destroy)
    end

    if Keybinds then
        pcall(Keybinds.Destroy)
    end

    if keybindManager then
        pcall(function()
            keybindManager:Destroy()
        end)
    end

    Tracker.DestroyAll()

    pcall(GUI.DestroyAll)

    if GuiData then
        pcall(function()
            GuiData.Screen:Destroy()
        end)
    end

    if Logger then
        pcall(Logger.Destroy)
    end

    if Env[GLOBAL_NAME] == Dawn then
        Env[GLOBAL_NAME] = nil
    end
end

-- Debug log (Settings > Console). Lines from the running copy carry over.
Logger = CreateLogger({
    Entries = Saved and type(Saved.LogEntries) == "table" and Saved.LogEntries or nil
})

local Log = Logger.Log

-- Everything the menu logs also goes to the watchdog's activity log (for crash logs).
if Watchdog then
    pcall(Logger.OnEntry, function(entry)
        if entry and entry.Source == "Menu" then
            pcall(Watchdog.Note, "LOG/" .. tostring(entry.Level), entry.Text)
        end
    end)
end

-- Universal GUI

GuiData = DrawGUI(GUI)

GuiData.Screen:GetInstance().Destroying:Connect(DestroyCopy)

-- Everything inside this group fades together (the opacity setting).
-- It covers the whole screen because the tabs sit outside the panel.
local MenuGroup = Instance.new("CanvasGroup")

MenuGroup.Name = "MenuGroup"
MenuGroup.BackgroundTransparency = 1
MenuGroup.BorderSizePixel = 0
MenuGroup.Size = UDim2.fromScale(1, 1)
MenuGroup.Parent = GuiData.Screen:GetRoot()

GuiData.Panel.Parent = MenuGroup
GuiData.Group = MenuGroup

GuiData.CloseButton = CreateCloseButton(GUI, GuiData)
GuiData.Window = ApplyWindowBehavior(GUI, GuiData)

local RestoreFunction = CreateRestoreFunction(GUI, GuiData)

GuiData.Restore = CreateRestore(GUI, GuiData, RestoreFunction)

if Saved and Saved.Window then
    pcall(function()
        GuiData.Panel.Position = Saved.Window.Position
        GuiData.Panel.Size = Saved.Window.Size
    end)
end

-- Tabs

local layout = CreateLayout(GUI, GuiData, Style)

GuiData.Layout = layout

-- Game tabs go between these two (orders 100 and up).
layout:AddSide("Universal", "Universal", 0)
layout:AddSide("Other", "Other", 50) -- after Universal and this game's own tab, before other games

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


local espPage = layout:AddTop("Universal", "ESP", "ESP")
local movementPage = layout:AddTop("Universal", "Movement", "Movement")
local teleportPage = layout:AddTop("Universal", "Teleport", "Teleport")

-- Universal > Debug: dumps, recordings, client code and the research tools (tools.lua + debugtools.lua).
local toolsPage = layout:AddTop("Universal", "DebugTools", "Debug")

-- Other

local otherMain = layout:AddTop("Other", "Main", "Main")
local nativePage = layout:AddTop("Other", "DawnNative", "Dawn native")


Placeholder(layout:AddTop("Other", "Others", "Others"), "Other scripts will go here.")

-- Saved settings (file first, then whatever the running copy had)

local Storage = CreateStorage()
local FileSettings = Storage.Read("Settings.json")

if type(FileSettings) ~= "table" then
    FileSettings = {}
end

local savedKeybinds = {}

if type(FileSettings.Keybinds) == "table" then
    for name, data in pairs(FileSettings.Keybinds) do
        local binding = Storage.DecodeBinding(data)

        if binding ~= nil then
            savedKeybinds[name] = binding
        end
    end
end

if Saved and type(Saved.Keybinds) == "table" then
    for name, binding in pairs(Saved.Keybinds) do
        savedKeybinds[name] = binding
    end
end

-- Config: settings that modules keep (Settings.json), and settings for this game
-- only (Games/<GameId>.json). Each is a table of sections; call Save() after a change.

local SaveSettings -- defined once Settings and Keybinds exist
local SaveGameConfig

local function NewConfig(data, save)
    if type(data) ~= "table" then
        data = {}
    end

    local config = {Data = data}

    function config.Section(name)
        if type(data[name]) ~= "table" then
            data[name] = {}
        end

        return data[name]
    end

    function config.Save()
        save()
    end

    return config
end

local GAME_FILE = "Games/" .. tostring(game.GameId) .. ".json"

local Config = NewConfig(
    (Saved and Saved.Config) or FileSettings.Config,
    function() SaveSettings() end
)

local GameConfig = NewConfig(
    (Saved and Saved.GameConfig) or Storage.Read(GAME_FILE),
    function() SaveGameConfig() end
)

local initialOpacity = (Saved and Saved.Opacity)
    or (type(FileSettings.Opacity) == "number" and FileSettings.Opacity)
    or 0.65

-- Settings (gear button, bottom-left)

local Settings = CreateSettings(GUI, GuiData, layout, {
    Style = Style,
    Group = MenuGroup,
    Opacity = initialOpacity,

    OnOpacityChanged = function()
        SaveSettings()
    end,

    OnDestroy = DestroyCopy
})

GuiData.Settings = Settings

-- Keybinds (Settings > Main, under the opacity slider)

keybindManager = KeybindManager.new()

GuiData.Keybinds = keybindManager

Keybinds = CreateKeybinds(GUI, GuiData, Settings.MainPage, {
    Manager = keybindManager,
    Saved = savedKeybinds,
    Style = Style,
    FirstOrder = 20,

    OnChanged = function()
        SaveSettings()
    end
})

-- Writes Settings.json shortly after the last change (dragging the slider
-- would otherwise write the file dozens of times).
local saveToken = 0

SaveSettings = function()
    saveToken = saveToken + 1

    local token = saveToken

    task.delay(0.5, function()
        if token ~= saveToken then
            return
        end

        local keybindData = {}

        for name, binding in pairs(Keybinds.Export()) do
            keybindData[name] = Storage.EncodeBinding(binding)
        end

        Storage.Write("Settings.json", {
            Version = 1,
            Opacity = Settings.GetOpacity(),
            Keybinds = keybindData,
            Config = Config.Data
        })
    end)
end

local gameSaveToken = 0

SaveGameConfig = function()
    gameSaveToken = gameSaveToken + 1

    local token = gameSaveToken

    task.delay(0.5, function()
        if token == gameSaveToken then
            Storage.Write(GAME_FILE, GameConfig.Data)
        end
    end)
end

local function ToggleMenu()
    if GuiData.Screen:IsVisible() then
        GuiData.Screen:Hide()
    else
        GuiData.Restore.OnKeybind()
    end
end

-- While the menu is open, the mouse is always free: first-person lock, shift lock and games
-- that pin the mouse are all overridden. Re-applied every frame after the camera scripts run,
-- plus a Modal button (Roblox's own way of freeing the mouse in first person).
do
    local UserInputService = game:GetService("UserInputService")
    local RunService = game:GetService("RunService")
    local BIND = "DawnsMenuMouseUnlock"

    local modal = Instance.new("TextButton")
    modal.Name = "MouseUnlock"
    modal.BackgroundTransparency = 1
    modal.Text = ""
    modal.Size = UDim2.fromOffset(0, 0)
    modal.Modal = true
    modal.Parent = GuiData.Screen:GetRoot()

    pcall(RunService.UnbindFromRenderStep, RunService, BIND)
    local guard = Watchdog and Watchdog.Guard or function(_, fn) return fn end
    local savedIcons = nil

    -- Game tabs can react when the menu opens / closes (Dead Rails asks its own mouse
    -- controller to unlock the cursor). Dawn.OnMenuToggle(fn(open)) -> disconnect function.
    local toggleListeners = {}
    local lastOpen = nil
    Dawn.OnMenuToggle = function(fn)
        toggleListeners[fn] = true
        task.spawn(pcall, fn, GuiData.Screen:IsVisible())
        return function() toggleListeners[fn] = nil end
    end
    local mouse = nil
    pcall(function() mouse = game:GetService("Players").LocalPlayer:GetMouse() end)
    RunService:BindToRenderStep(BIND, Enum.RenderPriority.Last.Value + 1, guard("Mouse unlock (main.lua)", function()
        do
            local open = GuiData.Screen:IsVisible()
            if open ~= lastOpen then
                lastOpen = open
                for fn in pairs(toggleListeners) do task.spawn(pcall, fn, open) end
            end
            -- Holding right-click turns the camera: let the camera lock the mouse for that.
            local turning = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
            modal.Visible = open and not turning
            if open and not turning then
                if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
                    UserInputService.MouseBehavior = Enum.MouseBehavior.Default
                end
                if not UserInputService.MouseIconEnabled then
                    UserInputService.MouseIconEnabled = true
                end
            end

            -- Custom cursors (Dead Rails and others swap in an invisible / crosshair image):
            -- show Roblox's normal cursor while the menu is open, give theirs back when it closes.
            if open then
                if not savedIcons then
                    savedIcons = {Uis = UserInputService.MouseIcon, Mouse = mouse and mouse.Icon or ""}
                end
                if UserInputService.MouseIcon ~= "" then
                    savedIcons.Uis = UserInputService.MouseIcon -- the game changed it: keep its newest
                    UserInputService.MouseIcon = ""
                end
                if mouse and mouse.Icon ~= "" then
                    savedIcons.Mouse = mouse.Icon
                    mouse.Icon = ""
                end
            elseif savedIcons then
                if UserInputService.MouseIcon == "" then UserInputService.MouseIcon = savedIcons.Uis end
                if mouse and mouse.Icon == "" then mouse.Icon = savedIcons.Mouse end
                savedIcons = nil
            end
        end
    end))

    ModuleCleanup:Add(function()
        pcall(RunService.UnbindFromRenderStep, RunService, BIND)
        if savedIcons then
            pcall(function()
                UserInputService.MouseIcon = savedIcons.Uis
                if mouse then mouse.Icon = savedIcons.Mouse end
            end)
        end
    end)
end

GuiData.ToggleKeybind = Keybinds.Add("ToggleMenu", {
    Text = "Toggle menu",
    Default = DEFAULT_TOGGLE_KEY,
    OnPress = ToggleMenu,
    AlwaysShow = true,
    Order = 1
})

-- Modules

Modules = CreateModules(GUI, {
    Keybinds = Keybinds,
    Config = Config,
    Log = Log
})

-- Settings > Active Modules and Settings > Console

BuildActiveModules(GUI, Settings.ActivePage, {
    Modules = Modules,
    Style = Style
})

BuildDebugTab(GUI, Settings.DebugPage, {
    Logger = Logger,
    Storage = Storage,
    Style = Style,
    Config = Config
})

-- Universal > ESP

-- Unlimited chams (Highlight look-alikes), shared by the ESP and game scripts (Dawn.Chams).
local DawnChams = Fetch("Universal/chams.lua")(GuiData.Screen:GetInstance().Parent)
ModuleCleanup:Add(function() DawnChams.Destroy() end)

local ESP = BuildESP(GUI, GuiData, espPage, {
    Modules = Modules,
    Chams = DawnChams,
    Config = Config,
    GameConfig = GameConfig,
    Style = Style,
    Log = Log,
    ScreenParent = GuiData.Screen:GetInstance().Parent,

    AddCleanup = function(resource)
        return ModuleCleanup:Add(resource)
    end
})

-- Universal > Movement and Universal > Teleport

local UI = CreateUI(GUI, Style, Config)

local function AddModuleCleanup(resource)
    return ModuleCleanup:Add(resource)
end

local Movement = BuildMovement(GUI, movementPage, {
    Modules = Modules,
    Keybinds = Keybinds,
    UI = UI,
    Config = Config,
    Log = Log,
    AddCleanup = AddModuleCleanup
})

local Teleport = BuildTeleport(GUI, teleportPage, {
    Modules = Modules,
    UI = UI,
    Config = Config,
    GameConfig = GameConfig,
    Style = Style,
    Log = Log,
    AddCleanup = AddModuleCleanup
})

-- Game list helpers

local function ListHas(list, value)
    if type(list) ~= "table" then
        return false
    end

    return table.find(list, value) ~= nil
end

local function FindGame(placeId, gameId)
    for _, entry in ipairs(GameList) do
        if ListHas(entry.PlaceIds, placeId) or ListHas(entry.GameIds, gameId) then
            return entry
        end
    end

    return nil
end

local function FindEntry(id)
    for _, entry in ipairs(GameList) do
        if entry.Id == id then
            return entry
        end
    end

    return nil
end

local function IsCurrentGame(entry)
    return ListHas(entry.PlaceIds, game.PlaceId) or ListHas(entry.GameIds, game.GameId)
end

-- Game tabs

local changeListeners = {}

Games = CreateGameTabs(GUI, GuiData, layout, {
    Dawn = Dawn,
    Modules = Modules,
    Style = Style,
    Keybinds = Keybinds,
    Tracker = Tracker,

    -- The tab for the game you're in goes between Universal and Other.
    IsNative = function(id)
        for _, entry in ipairs(GameList) do
            if entry.Id == id then
                return IsCurrentGame(entry)
            end
        end
        return false
    end,

    OnChanged = function()
        for _, listener in ipairs(changeListeners) do
            local ok, err = pcall(listener)

            if not ok then
                warn("[Scriptbase] " .. tostring(err))
            end
        end
    end
})

local function IsLoaded(entry)
    return Games.Has(entry.Id)
end

-- Loads a game script from gamelist.lua (an entry or its Id). The script gets
-- Dawn and its entry as `...`, so it doesn't need to load Universal again.
local function LoadGame(entry)
    if type(entry) == "string" then
        entry = FindEntry(entry)
    end

    assert(type(entry) == "table" and type(entry.Script) == "string", "Unknown game")

    return RunScript(entry.Script, Dawn, entry)
end

-- Other > Dawn native and Other > Main

local Native = BuildNativeTab(GUI, GuiData, nativePage, {
    Style = Style,
    Games = GameList,
    IsLoaded = IsLoaded,
    IsCurrentGame = IsCurrentGame,
    Load = LoadGame,
    Updates = (function()
        local ok, data = pcall(Fetch, "Universal/updates.lua")
        return ok and data or nil
    end)(),
    Config = Config,
    Unload = function(entry)
        if not Games.Remove(entry.Id) then
            error("it isn't loaded")
        end
    end
})

local Detector = BuildOtherTab(GUI, GuiData, layout, otherMain, {
    Style = Style,
    AutoDetect = AUTO_DETECT,
    FindGame = FindGame,
    IsLoaded = IsLoaded,
    RunScript = LoadGame
})

table.insert(changeListeners, Native.Refresh)
table.insert(changeListeners, Detector.Refresh)

-- Everything the next run needs to rebuild this copy.
local function Export()
    local state = {
        Format = STATE_FORMAT,
        Games = Games.Export(),
        Keybinds = Keybinds.Export(),
        Opacity = Settings.GetOpacity(),
        Side = Settings.GetReturnSide(),
        ActiveModules = Modules.GetActiveIds(),
        Config = Config.Data,
        GameConfig = GameConfig.Data,
        LogEntries = Logger.Entries,
        Tops = {}
    }

    for _, sideId in ipairs(layout:GetSideIds()) do
        state.Tops[sideId] = layout:GetSelectedTop(sideId)
    end

    state.SettingsOpen = Settings.IsOpen()
    state.Visible = GuiData.Screen:IsVisible()

    pcall(function()
        state.Window = {
            Position = GuiData.Panel.Position,
            Size = GuiData.Panel.Size
        }
    end)

    return state
end

-- Dawn API (what this file returns, and what game scripts get)

Dawn.GUI = GUI
Dawn.GuiData = GuiData
Dawn.Layout = layout
Dawn.Style = Style
Dawn.Chams = DawnChams
Dawn.GameList = GameList
Dawn.KeybindManager = keybindManager

Dawn.Fetch = Fetch
Dawn.RunScript = RunScript
Dawn.Export = Export
Dawn.Destroy = DestroyCopy
Dawn.Settings = Settings
Dawn.Storage = Storage
Dawn.Modules = Modules
Dawn.Config = Config
Dawn.GameConfig = GameConfig
Dawn.Log = Log
Dawn.ESP = ESP
Dawn.Movement = Movement
Dawn.Teleport = Teleport
Dawn.UI = UI

-- Dawn.AddModule({Id, Name, Group, OnEnable, OnDisable, DefaultKey, Mode})
-- Game scripts should use tab:AddModule instead, so the module belongs to the game.
function Dawn.AddModule(definition)
    return Modules.Add(definition)
end

function Dawn.CreateModuleRow(id, parent, rowOptions)
    return Modules.CreateRow(id, parent, rowOptions)
end

-- For Universal features: anything given here is turned off when the menu is destroyed.
function Dawn.AddCleanup(resource, method)
    return ModuleCleanup:Add(resource, method)
end

-- Dawn.AddGame({Id = "MyGame", Name = "My Game", Build = function(tab) ... end})
-- Adds a side tab for a game, or rebuilds it if that Id is already loaded.
function Dawn.AddGame(definition)
    local tab = Games.Add(definition)

    Log("Event", "Game tab added: " .. tostring(definition.Name or definition.Id))

    return tab
end

function Dawn.RemoveGame(id)
    return Games.Remove(id)
end

function Dawn.HasGame(id)
    return Games.Has(id)
end

function Dawn.GetGames()
    return Games.GetIds()
end

Dawn.LoadGame = LoadGame
Dawn.FindGame = FindGame

-- Universal-wide keybinds (games should use tab:AddKeybind instead).
function Dawn.AddKeybind(name, options)
    return Keybinds.Add(name, options)
end

function Dawn.RemoveKeybind(name)
    return Keybinds.Remove(name)
end

function Dawn.Show()
    GuiData.Screen:Show()
end

function Dawn.Hide()
    GuiData.Screen:Hide()
end

Dawn.Toggle = ToggleMenu

function Dawn.IsDestroyed()
    return destroyed
end

-- Universal > Debug (dumps + recordings, any game). Built once the Dawn API is
-- filled in, and before game tabs come back so they can add their extras
-- (Dawn.Tools.AddProfile).

Dawn.Tools = BuildTools(Dawn, toolsPage)

-- Universal > Debug: Explorer, Watch, Connections, Script dump, Remote spy, Find, Anti-cheat scan,
-- Kick catcher, Input logger.
do
    local ok, debugTools = pcall(BuildDebugTools, Dawn, Dawn.Tools)
    if ok then
        Dawn.DebugTools = debugTools
    else
        Log("Error", "Debug tools failed to load: " .. tostring(debugTools))
    end
end

-- Universal > Main: Reload Universal (same as re-running the loadstring:
-- downloads the newest main.lua and updates in place).

local reloadButton = UI.Button(universalMain.Frame, "Reload Universal", 1, function()
    Log("Event", "Reloading Universal...")

    -- Spawned: the reload replaces this copy, including this button.
    task.spawn(function()
        local ok, err = pcall(function()
            Download("Universal/main.lua")()
        end)

        if not ok then
            Log("Error", "Reload failed: " .. tostring(err))
        end
    end)
end, 200)

reloadButton:GetInstance().Name = "ReloadUniversal"

-- Universal > Main > Servers (rejoin, hop, new server, blacklist).
Dawn.Servers = BuildServers(Dawn, universalMain.Frame, 2)

-- Universal > Main > Auto-load (after teleports / when rejoining the same game).
Dawn.AutoLoad = BuildAutoLoad(Dawn, universalMain.Frame, 3, {
    Base = BASE,
    OnGamesChanged = function(listener)
        table.insert(changeListeners, listener)
    end
})

-- Universal > Main > Game key remap (per game; never touches Dawn's keybinds or typing).
do
    local ok, remap = pcall(BuildKeyRemap, Dawn, universalMain.Frame, 4)
    if ok and remap then
        Dawn.KeyRemap = remap
        ModuleCleanup:Add(function() remap.Destroy() end)
    elseif not ok then
        Log("Error", "Key remap failed to load: " .. tostring(remap))
    end
end

-- Bring back what the previous copy had

if Saved then
    for _, savedGame in ipairs(Saved.Games or {}) do
        local ok, err = pcall(Games.Add, savedGame.Definition, {
            Order = savedGame.Order,
            Data = savedGame.Data,
            Select = false
        })

        if not ok then
            warn("[Scriptbase] Couldn't bring back a game tab: " .. tostring(err))
        end
    end

    for sideId, topId in pairs(Saved.Tops or {}) do
        if layout:HasTop(sideId, topId) then
            layout:SelectTop(sideId, topId)
        end
    end
end

if Saved and Saved.Side and layout:HasSide(Saved.Side) and Saved.Side ~= "Settings" then
    layout:SelectSide(Saved.Side)
else
    layout:SelectSide("Universal")
end

if Saved and Saved.SettingsOpen then
    Settings.Open()
end

-- Updating doesn't pop the menu open: if it was closed, it stays closed
-- (the restore icon shows instead). A fresh load always opens it.
if Saved and Saved.Visible == false then
    GuiData.Screen:Hide()
end

-- Modules that were on stay on through an update (not through Destroy menu).
if Saved and type(Saved.ActiveModules) == "table" then
    for _, id in ipairs(Saved.ActiveModules) do
        Modules.SetEnabled(id, true)
    end
end

Log("Event", "Universal " .. (Saved and "updated" or "loaded"))

-- Auto-loaded:
--   teleport  this game's script loads too (if Dawn has one)
--   join      (autoexec loader) only the game scripts you had before, and only if
--             this is the same game you left
local autoReason = Env.DawnsAutoLoadReason
local autoPrevious = Env.DawnsAutoLoadPrevious
Env.DawnsAutoLoadReason = nil
Env.DawnsAutoLoadPrevious = nil

local function AutoLoadGame(entry)
    if entry and not IsLoaded(entry) then
        Log("Event", "Auto-load (" .. tostring(autoReason) .. "): loading " .. tostring(entry.Name or entry.Id))

        task.spawn(function()
            local ok, err = pcall(LoadGame, entry)

            if not ok then
                Log("Error", "Auto-load couldn't load the game script: " .. tostring(err))
            end
        end)
    end
end

-- Heartbeat for the watchdog: every frame the menu checks itself (screen, layout, its own
-- input connection) and only then says it's alive.
if Watchdog then
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local probe = UserInputService.InputBegan:Connect(function() end)

    local function Healthy()
        GuiData.Screen:IsVisible()
        layout:GetCurrentSide()
        assert(probe.Connected, "input probe disconnected")
        return true
    end

    local beat = RunService.Heartbeat:Connect(function()
        if not destroyed and pcall(Healthy) then
            Watchdog.Beat()
        end
    end)

    ModuleCleanup:Add(function()
        beat:Disconnect()
        probe:Disconnect()
    end)

    -- Hidden button the watchdog clicks (through the GUI library) to check buttons still answer.
    local clickTestButton, clickTestGot = nil, false
    pcall(function()
        clickTestButton = GUI.CreateWidget("Button", GuiData.Screen:GetRoot(), {
            Name = "DawnsClickTest",
            Text = "",
            Size = UDim2.fromOffset(1, 1),
            Position = UDim2.fromOffset(-50, -50)
        })
        clickTestButton:GetInstance().BackgroundTransparency = 1
        clickTestButton.OnClick:Connect(function() clickTestGot = true end)
    end)

    pcall(Watchdog.Attach, {
        Style = Style,
        Hide = function() GuiData.Screen:Hide() end,
        Destroy = DestroyCopy,
        ScreenInstance = GuiData.Screen:GetInstance(),
        IsVisible = function() return GuiData.Screen:IsVisible() end,
        GetPanel = function() return GuiData.Panel end,
        GetToggleKey = function()
            local binding = keybindManager:Get("ToggleMenu")
            return binding and binding.Key
        end,
        ResetPosition = function()
            local panel = GuiData.Panel
            local anchor = panel.AnchorPoint
            local size = panel.AbsoluteSize
            panel.Position = UDim2.new(0.5, (anchor.X - 0.5) * size.X, 0.5, (anchor.Y - 0.5) * size.Y)
            pcall(function() GuiData.Screen:Show() end)
            Log("Event", "Menu position reset (Ctrl + Shift + R)")
        end,
        ClickTest = function()
            if not clickTestButton or type(firesignal) ~= "function" then return nil end
            clickTestGot = false
            firesignal(clickTestButton:GetInstance().Activated)
            return function() return clickTestGot end
        end,
        GetActiveModules = function() return Modules.GetActiveIds() end,
        GetGames = function() return Games.GetIds() end,
        GetLog = function() return Logger.Entries end
    })
    pcall(Watchdog.CheckLeftovers)
end

if autoReason and not Saved then
    if autoReason == "teleport" then
        AutoLoadGame(FindGame(game.PlaceId, game.GameId))
    elseif autoReason == "join" and type(autoPrevious) == "table"
        and autoPrevious.LastGameId == game.GameId
        and type(autoPrevious.LastScripts) == "table" then
        for _, id in ipairs(autoPrevious.LastScripts) do
            local entry = FindEntry(id)

            if entry and IsCurrentGame(entry) then
                AutoLoadGame(entry)
            end
        end
    end
end

return Dawn
