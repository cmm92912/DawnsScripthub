-- Dawn's Scriptbase
-- Universal/watchdog.lua
-- Crash protection. Started once by Universal; keeps running on its own thread even if the
-- menu breaks, and stays the same copy across Universal reloads.
--
-- The menu posts a heartbeat every frame (Universal/main.lua) after checking itself. If the
-- heartbeat stops for CRASH_AFTER seconds, or you press Ctrl + Shift + End (works even when
-- every input connection is dead, it's polled), the watchdog:
--   1. hides the Dawn menu and gives the mouse back,
--   2. opens its own small recovery menu in Dawn's theme with three options.
--
-- Everything is client-side and executor-only: the state lives in getgenv() (game scripts can't
-- see it), the recovery menu is parented to gethui() with a random name, and nothing is sent
-- to the server.

local CRASH_AFTER = 4       -- seconds without a heartbeat = crashed
local CHECK_EVERY = 0.5
local UNIVERSAL_URL = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/Universal/main.lua"

local Env = (type(getgenv) == "function" and getgenv()) or shared
local KEY = "DawnsWatchdog"

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- One watchdog per session: a reload only refreshes what it knows about the menu.
local state = Env[KEY]
if type(state) == "table" and state.Running then
    return state
end

state = {
    Running = true,
    LastBeat = os.clock(),
    Alive = false,       -- true while a menu is loaded and beating
    Grace = 0,           -- os.clock() until which a missing heartbeat is fine (loading / reloading)
    Recovering = false,
    Style = nil,         -- {Fill, Outline, Text, Selected} from the menu
    Hide = nil,          -- function that hides the menu
    Destroy = nil,       -- function that destroys the menu
    ScreenInstance = nil,
}
Env[KEY] = state

function state.Beat()
    state.LastBeat = os.clock()
end

-- Called by Universal once it's loaded.
function state.Attach(info)
    state.Style = info.Style or state.Style
    state.Hide = info.Hide
    state.Destroy = info.Destroy
    state.ScreenInstance = info.ScreenInstance
    state.Alive = true
    state.LastBeat = os.clock()
    state.Grace = os.clock() + 3
end

-- Called when the menu is destroyed on purpose (Danger Zone, reload): no alarm.
function state.Detach()
    state.Alive = false
end

-- While Universal reloads, the old copy stops beating before the new one starts.
function state.ExpectReload(seconds)
    state.Grace = os.clock() + (seconds or 20)
end

local function Random()
    local t = {}
    for i = 1, 12 do t[i] = string.char(math.random(97, 122)) end
    return table.concat(t)
end

local function GuiParent()
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and hui then return hui end
    end
    local ok, core = pcall(function() return game:GetService("CoreGui") end)
    if ok then return core end
    return LocalPlayer:FindFirstChildOfClass("PlayerGui")
end

local function FreeMouse()
    pcall(RunService.UnbindFromRenderStep, RunService, "DawnsMenuMouseUnlock")
    pcall(function() UserInputService.MouseBehavior = Enum.MouseBehavior.Default end)
    pcall(function() UserInputService.MouseIconEnabled = true end)
end

local function HideMenu()
    if state.Hide then pcall(state.Hide) end
    if state.ScreenInstance then
        pcall(function() state.ScreenInstance.Enabled = false end)
    end
    -- Any Dawn screen left over (restore button, overlays) goes too.
    local parent = GuiParent()
    for _, container in ipairs({parent, LocalPlayer:FindFirstChildOfClass("PlayerGui")}) do
        pcall(function()
            for _, child in ipairs(container:GetChildren()) do
                if child:IsA("ScreenGui") and (child.Name == "DawnsUniversal" or child.Name == "DawnsRestore") then
                    child.Enabled = false
                end
            end
        end)
    end
    FreeMouse()
end

local function DestroyMenu()
    state.Alive = false
    if state.Destroy then pcall(state.Destroy) end
    local parent = GuiParent()
    for _, container in ipairs({parent, LocalPlayer:FindFirstChildOfClass("PlayerGui")}) do
        pcall(function()
            for _, child in ipairs(container:GetChildren()) do
                if child:IsA("ScreenGui") and (child.Name == "DawnsUniversal" or child.Name == "DawnsRestore") then
                    child:Destroy()
                end
            end
        end)
    end
    pcall(function() Env.DawnsUniversal = nil end)
    FreeMouse()
end

local function RunUniversal()
    state.ExpectReload(25)
    local ok, err = pcall(function()
        loadstring(game:HttpGet(UNIVERSAL_URL .. "?cb=" .. os.time(), true))()
    end)
    return ok, err
end

-- Recovery menu -----------------------------------------------------------------------------
local function OpenRecovery(reason)
    if state.Recovering then return end
    state.Recovering = true
    HideMenu()

    local style = state.Style or {}
    local fill = style.Fill or Color3.fromRGB(24, 22, 34)
    local outline = style.Outline or Color3.fromRGB(150, 120, 255)
    local textColor = style.Text or Color3.fromRGB(240, 240, 250)
    local accent = style.Selected or outline

    local gui = Instance.new("ScreenGui")
    gui.Name = Random()
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 1000000
    pcall(function() gui.OnTopOfCoreBlur = true end)
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local panel = Instance.new("Frame")
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    panel.Size = UDim2.fromOffset(420, 290)
    panel.BackgroundColor3 = fill
    panel.BackgroundTransparency = 0.1
    panel.Parent = gui
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
    local stroke = Instance.new("UIStroke", panel)
    stroke.Color = outline
    stroke.Thickness = 3
    stroke.Transparency = 0.2

    -- Frees the mouse while this menu is up (Roblox's own first-person escape hatch).
    local modal = Instance.new("TextButton")
    modal.BackgroundTransparency = 1
    modal.Text = ""
    modal.Size = UDim2.fromOffset(0, 0)
    modal.Modal = true
    modal.Parent = panel

    local padding = Instance.new("UIPadding", panel)
    for _, side in ipairs({"PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight"}) do
        padding[side] = UDim.new(0, 18)
    end
    local list = Instance.new("UIListLayout", panel)
    list.Padding = UDim.new(0, 10)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.HorizontalAlignment = Enum.HorizontalAlignment.Center

    local function Label(text, order, height, bold)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Size = UDim2.new(1, 0, 0, height)
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
        l.TextSize = bold and 17 or 14
        l.TextColor3 = textColor
        l.TextWrapped = true
        l.Text = text
        l.LayoutOrder = order
        l.Parent = panel
        return l
    end

    local message = Label(("Hey, %s! Dawn's Scripthub has crashed, and an automated system has caught it. Here are your options:")
        :format(LocalPlayer.DisplayName ~= "" and LocalPlayer.DisplayName or LocalPlayer.Name), 1, 76, true)
    local status = Label(reason or "", 5, 22, false)
    status.TextTransparency = 0.35

    local buttons = {}
    local function Button(text, order, onClick)
        local b = Instance.new("TextButton")
        b.AutoButtonColor = false
        b.Size = UDim2.new(1, 0, 0, 38)
        b.BackgroundColor3 = fill
        b.BackgroundTransparency = 0
        b.Font = Enum.Font.GothamBold
        b.TextSize = 15
        b.TextColor3 = textColor
        b.Text = text
        b.LayoutOrder = order
        b.Parent = panel
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
        local s = Instance.new("UIStroke", b)
        s.Color = outline
        s.Thickness = 2
        s.Transparency = 0.3
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        b.MouseEnter:Connect(function() s.Color = accent b.BackgroundColor3 = fill:Lerp(Color3.new(1, 1, 1), 0.08) end)
        b.MouseLeave:Connect(function() s.Color = outline b.BackgroundColor3 = fill end)
        b.Activated:Connect(onClick)
        table.insert(buttons, b)
        return b
    end

    local function Close(after)
        task.delay(after or 0, function()
            gui:Destroy()
            state.Recovering = false
        end)
    end

    local busy = false
    local function Busy(text)
        busy = true
        for _, b in ipairs(buttons) do b.Visible = false end
        message.Text = text
        status.Text = ""
    end

    Button("Re-run", 2, function()
        if busy then return end
        Busy("Re-running Dawn's Scripthub...")
        task.spawn(function()
            local ok, err = RunUniversal()
            if ok then
                message.Text = "Re-ran it! You should be good to go."
                Close(1.5)
            else
                busy = false
                for _, b in ipairs(buttons) do b.Visible = true end
                message.Text = "That didn't work. Try one of the other options?"
                status.Text = tostring(err):sub(1, 120)
            end
        end)
    end)

    Button("Destroy and re-run", 3, function()
        if busy then return end
        Busy("Destroying the old menu and starting fresh...")
        task.spawn(function()
            DestroyMenu()
            task.wait(0.2)
            local ok, err = RunUniversal()
            if ok then
                message.Text = "Fresh start! You should be good to go."
                Close(1.5)
            else
                message.Text = "Couldn't start it again: " .. tostring(err):sub(1, 120)
                Close(6)
            end
        end)
    end)

    Button("Destroy", 4, function()
        if busy then return end
        Busy("Sorry for the inconvenience! Thanks for using Dawn")
        task.spawn(function()
            DestroyMenu()
            Close(3)
        end)
    end)

    gui.Parent = GuiParent()
end

state.OpenRecovery = OpenRecovery

-- Watch loop ------------------------------------------------------------------------------
-- A plain loop (not an input or render connection), so it keeps going whatever breaks.
task.spawn(function()
    while state.Running do
        task.wait(CHECK_EVERY)

        -- Ctrl + Shift + End: open the recovery menu yourself (polled, so dead inputs don't matter).
        local ok, held = pcall(function()
            return (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl))
                and (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift))
                and UserInputService:IsKeyDown(Enum.KeyCode.End)
        end)
        if ok and held and not state.Recovering then
            OpenRecovery("Opened with Ctrl + Shift + End.")
        end

        if state.Alive and not state.Recovering and os.clock() > state.Grace
            and os.clock() - state.LastBeat > CRASH_AFTER then
            OpenRecovery(("The menu stopped responding for %d seconds."):format(math.floor(os.clock() - state.LastBeat)))
        end
    end
end)

return state
