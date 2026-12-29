-- Dawn's Scriptbase
-- Universal/watchdog.lua
-- Crash protection. Started once by Universal; keeps running on its own thread even if the
-- menu breaks, and stays the same copy across Universal reloads.
--
-- What it watches:
--   * heartbeat: the menu checks itself every frame (screen, layout, input probe) and beats
--   * errors: every error from a Dawn file (chunks are named Dawn/<path>), and how often each repeats
--   * guarded handlers: Dawn's own render / input handlers report their errors here by name
--   * click test: a hidden Dawn button is clicked through the GUI library every few seconds
--   * toggle key: if you press it and the menu doesn't open or close, that's a crash
--   * layout: the menu panel has a real size and is at least partly on screen
--   * movement: holding WASD with no movement for a while (controls died)
--   * mouse: locked for a while with the menu open and no right-click
--   * frame time: long stretches of low FPS
--   * leftovers: more than one Dawn screen after a reload
-- Everything Dawn does is kept in an activity log (last 1500 entries). The recovery menu has a
-- Save Crash Log button; a crash log is also saved automatically when recovery opens.
--
-- Keys (polled, so they work when every input connection is dead):
--   Ctrl + Shift + End   open the recovery menu
--   Ctrl + Shift + R     put the menu back in the middle of the screen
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
local ERROR_FLOOD = 25      -- the same Dawn error this many times in ERROR_WINDOW seconds = crashed
local ERROR_WINDOW = 5
local CLICK_TEST_EVERY = 5
local TOGGLE_WAIT = 2       -- seconds to wait for the menu to open/close after its key
local TOGGLE_MISSES = 2     -- misses in a row before it counts as a crash
local STUCK_MOVE_AFTER = 4  -- seconds holding WASD without moving
local MOUSE_LOCK_AFTER = 4
local LOW_FPS = 12
local ACTIVITY_MAX = 1500
local CHECK_EVERY = 0.5
local UNIVERSAL_URL = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/Universal/main.lua"

local Env = (type(getgenv) == "function" and getgenv()) or shared
local KEY = "DawnsWatchdog"

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- One watchdog per session: a reload only refreshes what it knows about the menu.
-- Each Universal run brings the newest watchdog: the old one stops, and its logs carry over.
local old = Env[KEY]
if type(old) == "table" then
    old.Running = false
    if old.Recovering and old.CloseRecovery then pcall(old.CloseRecovery) end
    for _, c in ipairs(type(old.Conns) == "table" and old.Conns or {}) do pcall(function() c:Disconnect() end) end
end
local state

state = {
    Version = 3,
    Conns = {},
    Running = true,
    Activity = type(old) == "table" and type(old.Activity) == "table" and old.Activity or {},  -- {Time, Kind, Text}
    Errors = type(old) == "table" and type(old.Errors) == "table" and old.Errors or {},      -- [key] = {Count, Times, Text, Trace}
    Flags = type(old) == "table" and type(old.Flags) == "table" and old.Flags or {},        -- problems seen, newest last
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

state.Frames = 0
state.BeatFrame = 0
function state.Beat()
    state.LastBeat = os.clock()
    state.BeatFrame = state.Frames
end

local startClock = os.clock()

-- Everything worth knowing goes in the activity log.
function state.Note(kind, text)
    local a = state.Activity
    a[#a + 1] = {Time = os.clock() - startClock, Wall = os.date("%H:%M:%S"), Kind = tostring(kind), Text = tostring(text)}
    if #a > ACTIVITY_MAX then table.remove(a, 1) end
end

local function Flag(text)
    local last = state.Flags[#state.Flags]
    if last and last.Text == text and os.clock() - last.Clock < 10 then return end
    table.insert(state.Flags, {Clock = os.clock(), Wall = os.date("%H:%M:%S"), Text = text})
    if #state.Flags > 100 then table.remove(state.Flags, 1) end
    state.Note("FLAG", text)
end
state.Flag = Flag

-- An error from a Dawn file or a guarded handler. Floods of the same one = crashed.
local OpenRecovery
local function RecordError(where, message, trace)
    local key = tostring(where) .. "|" .. tostring(message):sub(1, 200)
    local e = state.Errors[key]
    if not e then
        e = {Count = 0, Times = {}, Where = where, Text = tostring(message), Trace = trace}
        state.Errors[key] = e
    end
    e.Count = e.Count + 1
    e.Last = os.date("%H:%M:%S")
    e.Trace = trace or e.Trace
    table.insert(e.Times, os.clock())
    while e.Times[1] and os.clock() - e.Times[1] > ERROR_WINDOW do table.remove(e.Times, 1) end
    if e.Count <= 3 or e.Count % 50 == 0 then
        state.Note("ERROR", ("%s: %s (x%d)"):format(tostring(where), tostring(message), e.Count))
    end
    if #e.Times >= ERROR_FLOOD and state.Alive and not state.Recovering and OpenRecovery then
        task.spawn(OpenRecovery, ("The same error keeps happening in %s:\n%s"):format(tostring(where), tostring(message):sub(1, 140)))
    end
end
state.RecordError = RecordError

-- Wraps one of Dawn's handlers: errors are recorded under its name instead of vanishing.
function state.Guard(name, fn)
    return function(...)
        local ok, err = xpcall(fn, function(m) return {m, debug.traceback("", 2)} end, ...)
        if not ok then
            RecordError(name, type(err) == "table" and err[1] or err, type(err) == "table" and err[2] or nil)
        end
    end
end

-- Called by Universal once it's loaded.
function state.Attach(info)
    state.Info = info
    state.Note("ATTACH", "Dawn loaded" .. (info.Version and (" (" .. tostring(info.Version) .. ")") or ""))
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
    state.Note("DETACH", "Dawn was destroyed or is reloading")
end

-- While Universal reloads, the old copy stops beating before the new one starts.
function state.ExpectReload(seconds)
    state.Grace = os.clock() + (seconds or 20)
    state.Note("RELOAD", "Universal is (re)loading")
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

-- Crash log --------------------------------------------------------------------------------
local function CrashLogText(reason)
    local out = {}
    local function add(s) out[#out + 1] = s end
    local ok, info = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name
    end)
    add("Dawn's Scripthub - Crash Log")
    add("Reason: " .. tostring(reason))
    add("Time: " .. os.date("%Y-%m-%d %H:%M:%S") .. "   Session: " .. math.floor(os.clock() - startClock) .. "s")
    add("Game: " .. (ok and tostring(info) or "?") .. "   PlaceId " .. game.PlaceId .. "   GameId " .. game.GameId .. "   JobId " .. game.JobId)
    add("Player: " .. LocalPlayer.Name)
    local okExec, exec = pcall(function() return identifyexecutor and table.concat({identifyexecutor()}, " ") end)
    add("Executor: " .. tostring(okExec and exec or "?"))
    add("Last heartbeat: " .. string.format("%.1f", os.clock() - state.LastBeat) .. "s ago")
    add("")

    add("==================== Problems seen ====================")
    for _, f in ipairs(state.Flags) do add(f.Wall .. "  " .. f.Text) end
    if #state.Flags == 0 then add("(none)") end
    add("")

    add("==================== Errors (from Dawn files) ====================")
    local list = {}
    for _, e in pairs(state.Errors) do table.insert(list, e) end
    table.sort(list, function(a, b) return a.Count > b.Count end)
    for _, e in ipairs(list) do
        add(("x%d  last %s  %s\n    %s"):format(e.Count, tostring(e.Last), tostring(e.Where), e.Text))
        if e.Trace then add("    trace: " .. tostring(e.Trace):gsub("\n", " | ")) end
    end
    if #list == 0 then add("(none)") end
    add("")

    local i = state.Info or {}
    if i.GetActiveModules then
        add("==================== Modules that were on ====================")
        local okM, mods = pcall(i.GetActiveModules)
        add(okM and table.concat(mods or {}, ", ") or "(couldn't read)")
        add("")
    end
    if i.GetGames then
        add("==================== Game tabs loaded ====================")
        local okG, games = pcall(i.GetGames)
        add(okG and table.concat(games or {}, ", ") or "(couldn't read)")
        add("")
    end

    add("==================== Activity (oldest first) ====================")
    for _, a in ipairs(state.Activity) do
        add(("%s  %8.2fs  %-8s %s"):format(a.Wall, a.Time, a.Kind, a.Text))
    end
    add("")

    if i.GetLog then
        add("==================== Console (Settings > Console) ====================")
        local okL, entries = pcall(i.GetLog)
        if okL and type(entries) == "table" then
            local from = math.max(1, #entries - 400)
            for n = from, #entries do
                local e = entries[n]
                add(("%s  [%s/%s] %s"):format(os.date("%H:%M:%S", e.Time or 0), tostring(e.Source), tostring(e.Level), tostring(e.Text)))
            end
        end
    end
    return table.concat(out, "\n")
end

function state.SaveCrashLog(reason)
    local text = CrashLogText(reason)
    local name = "Dawn's Scripthub/Crash Logs/Crash " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt"
    local ok = pcall(function()
        if not isfolder("Dawn's Scripthub") then makefolder("Dawn's Scripthub") end
        if not isfolder("Dawn's Scripthub/Crash Logs") then makefolder("Dawn's Scripthub/Crash Logs") end
        writefile(name, text)
    end)
    if ok then return name end
    if type(setclipboard) == "function" and pcall(setclipboard, text) then return "your clipboard" end
    return nil
end

-- Recovery menu -----------------------------------------------------------------------------
OpenRecovery = function(reason)
    if state.Recovering then return end
    state.Recovering = true
    Flag("Recovery opened: " .. tostring(reason))
    local autoSaved = state.SaveCrashLog(reason)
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
    panel.Size = UDim2.fromOffset(420, 360)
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
    local status = Label((reason or "") .. (autoSaved and ("\nCrash log saved to " .. autoSaved) or ""), 6, 52, false)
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
            state.CloseRecovery = nil
        end)
    end

    -- Closing it with the keys (when you opened it yourself): the Dawn menu comes back as it was.
    state.CloseRecovery = function()
        if gui.Parent == nil then return end
        gui:Destroy()
        state.Recovering = false
        state.CloseRecovery = nil
        state.LastBeat = os.clock()
        state.Grace = os.clock() + 3
        if state.ScreenInstance then pcall(function() state.ScreenInstance.Enabled = true end) end
        pcall(function()
            for _, child in ipairs(GuiParent():GetChildren()) do
                if child:IsA("ScreenGui") and (child.Name == "DawnsUniversal" or child.Name == "DawnsRestore") then
                    child.Enabled = true
                end
            end
        end)
        pcall(function()
            local open = state.Info and state.Info.IsVisible and state.Info.IsVisible()
            if not open then
                UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            end
        end)
        state.Note("ACTION", "Recovery menu closed with Ctrl + Shift + End")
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

    Button("Save Crash Log", 5, function()
        local where = state.SaveCrashLog(reason)
        status.Text = where and ("Saved to " .. where) or "Couldn't save (your executor can't write files)."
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

-- Error listener: every error whose source is a Dawn file.
pcall(function()
    table.insert(state.Conns, game:GetService("ScriptContext").Error:Connect(function(message, trace)
        if tostring(message):find("Dawn/", 1, true) or tostring(trace):find("Dawn/", 1, true) then
            RecordError(tostring(message):match("(Dawn/[^:]+:%d+)") or "Dawn", message, trace)
        end
    end))
end)
pcall(function()
    table.insert(state.Conns, game:GetService("LogService").MessageOut:Connect(function(message, kind)
        if kind == Enum.MessageType.MessageError and tostring(message):find("Dawn/", 1, true) then
            RecordError(tostring(message):match("(Dawn/[^:]+:%d+)") or "Dawn", message)
        end
    end))
end)

-- Input activity (what you pressed / clicked), for the crash log.
pcall(function()
    table.insert(state.Conns, UserInputService.InputBegan:Connect(function(input, processed)
        local t = input.UserInputType
        if t == Enum.UserInputType.Keyboard then
            state.Note("KEY", input.KeyCode.Name .. (processed and " (taken by UI)" or ""))
        elseif t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 then
            local pos = UserInputService:GetMouseLocation()
            state.Note("CLICK", ("%s at %d,%d%s"):format(t.Name, pos.X, pos.Y, processed and " (on UI)" or ""))
        end
    end))
end)

-- Frame time.
local frameTimes, lowSince = {}, nil
pcall(function()
    table.insert(state.Conns, RunService.RenderStepped:Connect(function(dt)
        state.Frames = state.Frames + 1
        frameTimes[#frameTimes + 1] = dt
        if #frameTimes > 60 then table.remove(frameTimes, 1) end
    end))
end)

local function Down(k) return UserInputService:IsKeyDown(k) end
local function Combo(key)
    return (Down(Enum.KeyCode.LeftControl) or Down(Enum.KeyCode.RightControl))
        and (Down(Enum.KeyCode.LeftShift) or Down(Enum.KeyCode.RightShift)) and Down(key)
end

-- Keys: Ctrl + Shift + End opens / closes the recovery menu, Ctrl + Shift + R resets the menu's
-- position. Caught two ways so a quick tap still counts: an input listener, and a fast poll
-- (the poll still works if input connections die).
local lastKeyAction = {}
local function KeyAction(key)
    if lastKeyAction[key] and os.clock() - lastKeyAction[key] < 0.4 then return end
    lastKeyAction[key] = os.clock()
    if key == Enum.KeyCode.End then
        if state.Recovering then
            if state.CloseRecovery then state.CloseRecovery() end
        elseif OpenRecovery then
            OpenRecovery("Opened with Ctrl + Shift + End.")
        end
    elseif key == Enum.KeyCode.R then
        local info = state.Info or {}
        if info.ResetPosition and not state.Recovering then
            state.Note("ACTION", "Ctrl + Shift + R: menu position reset")
            pcall(info.ResetPosition)
        end
    end
end

pcall(function()
    table.insert(state.Conns, UserInputService.InputBegan:Connect(function(input)
        if not state.Running then return end
        local k = input.KeyCode
        if (k == Enum.KeyCode.End or k == Enum.KeyCode.R) and pcall(Combo, k) and Combo(k) then
            KeyAction(k)
        end
    end))
end)

task.spawn(function()
    local was = {}
    while state.Running do
        task.wait(0.05)
        for _, k in ipairs({Enum.KeyCode.End, Enum.KeyCode.R}) do
            local ok, held = pcall(Combo, k)
            held = ok and held
            if held and not was[k] then KeyAction(k) end
            was[k] = held
        end
    end
end)

-- Watch loop ------------------------------------------------------------------------------
-- A plain loop (not an input or render connection), so it keeps going whatever breaks.
local lastClickTest, clickPending = 0, nil
local toggleWasDown, togglePending, toggleMisses = false, nil, 0
local moveSince, lastRootPos = nil, nil
local lockSince = nil

task.spawn(function()
    while state.Running do
        task.wait(CHECK_EVERY)
        local now = os.clock()
        local info = state.Info or {}
        local live = state.Alive and not state.Recovering and now > state.Grace
        local typing = false
        pcall(function() typing = UserInputService:GetFocusedTextBox() ~= nil end)


        -- Heartbeat.
        -- only if the game itself kept drawing frames (a lag spike freezes everything, menu included)
        if live and now - state.LastBeat > CRASH_AFTER and state.Frames - state.BeatFrame > 120 then
            OpenRecovery(("The menu stopped responding for %d seconds."):format(math.floor(now - state.LastBeat)))
        end

        if live then
            -- Click test: a hidden Dawn button must answer a click through the GUI library.
            if info.ClickTest and now - lastClickTest > CLICK_TEST_EVERY then
                lastClickTest = now
                local okT, answered = pcall(info.ClickTest)
                if okT and answered ~= nil then
                    -- ClickTest returns a function that says whether the click came through
                    clickPending = {At = now, Check = answered}
                end
            end
            if clickPending and now - clickPending.At > 1 then
                local okC, came = pcall(clickPending.Check)
                clickPending = nil
                if okC and came == false then
                    Flag("Click test failed: the menu's buttons aren't answering")
                    OpenRecovery("The menu's buttons stopped answering clicks.")
                end
            end

            -- Toggle key: pressing it has to open or close the menu.
            if info.GetToggleKey and info.IsVisible and not typing then
                local okK, key = pcall(info.GetToggleKey)
                local down = okK and key and Down(key) or false
                if down and not toggleWasDown then
                    if togglePending then
                        -- pressed again before we checked (open + close): can't tell, skip it
                        togglePending = nil
                    else
                        local okV, vis = pcall(info.IsVisible)
                        togglePending = okV and {At = now, Was = vis} or nil
                    end
                end
                toggleWasDown = down
                if togglePending and now - togglePending.At > TOGGLE_WAIT then
                    local okV, vis = pcall(info.IsVisible)
                    if okV and vis == togglePending.Was then
                        toggleMisses = toggleMisses + 1
                        Flag(("The toggle key was pressed but the menu didn't open/close (%d in a row)"):format(toggleMisses))
                        -- Only noted for the crash log: the menu's keybind skips presses Roblox
                        -- marks as taken (chat, text boxes, some game UI), so this can't tell a
                        -- skipped press from a dead menu. The heartbeat and click test catch real crashes.
                    else
                        toggleMisses = 0
                    end
                    togglePending = nil
                end
            end

            -- Layout: the panel has to have a size and be at least partly on screen.
            if info.GetPanel then
                local okP, panel = pcall(info.GetPanel)
                if okP and panel and info.IsVisible and select(2, pcall(info.IsVisible)) then
                    local cam = workspace.CurrentCamera
                    local view = cam and cam.ViewportSize or Vector2.new(1920, 1080)
                    local pos, size = panel.AbsolutePosition, panel.AbsoluteSize
                    if size.X < 20 or size.Y < 20 then
                        Flag("The menu panel has no size")
                    elseif pos.X > view.X - 20 or pos.Y > view.Y - 20 or pos.X + size.X < 20 or pos.Y + size.Y < 20 then
                        Flag("The menu is off screen (Ctrl + Shift + R brings it back)")
                    end
                end
            end
        end

        -- Movement: holding WASD with nothing happening.
        pcall(function()
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            local holding = not typing and (Down(Enum.KeyCode.W) or Down(Enum.KeyCode.A) or Down(Enum.KeyCode.S) or Down(Enum.KeyCode.D))
            if hum and root and holding and hum.WalkSpeed > 0 and not hum.Sit and hum.Health > 0 and not root.Anchored then
                local moved = lastRootPos and (root.Position - lastRootPos).Magnitude or 0
                if hum.MoveDirection.Magnitude < 0.05 and moved < 0.2 then
                    moveSince = moveSince or now
                    if now - moveSince > STUCK_MOVE_AFTER then
                        Flag("Holding WASD but not moving (controls aren't getting input)")
                        moveSince = now + 30 -- don't repeat for a bit
                    end
                else
                    moveSince = nil
                end
            else
                moveSince = nil
            end
            lastRootPos = root and root.Position
        end)

        -- Mouse: locked while the menu is open and you're not turning the camera.
        pcall(function()
            local open = info.IsVisible and select(2, pcall(info.IsVisible))
            local turning = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
            if state.Alive and open and not turning and UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
                lockSince = lockSince or now
                if now - lockSince > MOUSE_LOCK_AFTER then
                    Flag("The mouse stayed locked with the menu open; freed it")
                    FreeMouse()
                    lockSince = nil
                end
            else
                lockSince = nil
            end
        end)

        -- Frame time.
        if #frameTimes >= 30 then
            local sum = 0
            for _, dt in ipairs(frameTimes) do sum = sum + dt end
            local fps = #frameTimes / sum
            if fps < LOW_FPS then
                lowSince = lowSince or now
                if now - lowSince > 5 then
                    Flag(("Low FPS for a while (%d fps)"):format(math.floor(fps)))
                    lowSince = now + 60
                end
            else
                lowSince = nil
            end
        end
    end
end)

-- Leftovers: called after Universal attaches.
function state.CheckLeftovers()
    local count = 0
    for _, container in ipairs({GuiParent(), LocalPlayer:FindFirstChildOfClass("PlayerGui")}) do
        pcall(function()
            for _, child in ipairs(container:GetChildren()) do
                if child:IsA("ScreenGui") and child.Name == "DawnsUniversal" then
                    count = count + 1
                    if state.ScreenInstance and child ~= state.ScreenInstance then
                        Flag("Removed a leftover Dawn screen from an older copy")
                        child:Destroy()
                    end
                end
            end
        end)
    end
    return count
end

return state
