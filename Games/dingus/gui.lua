-- Dawn's Scriptbase
-- Games/dingus/gui.lua
--
-- From the client code:
--   ClientDataManager: GetLocalPlayerData() / GetAllRegisteredPlayerData() -> {Team = "Hider"/"Hunter",
--     CurrentTaskList, CurrentExitTask, IsGhost, ...}. Players tagged CLIENTDATA_RESTRICTED have
--     hidden data (asking for it gets logged), so only already-known data is read.
--   ClientTaskManager.GetRegisteredTasks() -> tasks {TaskID, TaskType, CFrame, Instance, IsAvailable}.
--   Doing a task: hold its ProximityPrompt (HoldDuration from the task), which sends
--     TypedRemotes.TellStartDoingTask(TaskID), then TypedRemotes.RequestFinishTask(TaskID) -> success.
--   Real players are Players' characters; everything else that looks like a dingus is an NPC.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local TASK_COLORS = {
    WHITE = Color3.fromRGB(235, 235, 235), GREEN = Color3.fromRGB(90, 255, 120),
    RED = Color3.fromRGB(255, 70, 70), PURPLE = Color3.fromRGB(190, 110, 255),
}

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("dingus")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {PlayerEsp = true, HunterEsp = true, TaskEsp = true, OnlyMyTasks = true,
        AutoTeleport = true, ReturnAfter = true})

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "DingusMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[dingus] " .. msg) end
    local alive = true
    tab:Add(function() alive = false end)

    -- The game's own module tables, found in memory.
    local found = {}
    local lastLook = {}
    local function Find(name, keys)
        if found[name] then return found[name] end
        if type(getgc) ~= "function" or os.clock() - (lastLook[name] or -10) < 3 then return nil end
        lastLook[name] = os.clock()
        for _, v in ipairs(getgc(true)) do
            if type(v) == "table" then
                local ok = true
                for _, k in ipairs(keys) do
                    if rawget(v, k) == nil then ok = false break end
                end
                if ok then found[name] = v return v end
            end
        end
    end
    local function DataManager() return Find("data", {"GetLocalPlayerData", "GetAllRegisteredPlayerData"}) end
    local function TaskManager() return Find("tasks", {"GetRegisteredTasks", "GetTask", "TaskAdded"}) end
    local function Remotes() return Find("remotes", {"RequestFinishTask", "TellStartDoingTask"}) end

    local function MyData()
        local dm = DataManager()
        local ok, d = pcall(function() return dm and dm.GetLocalPlayerData() end)
        return ok and d or nil
    end

    local function TeamOf(player)
        if player == LocalPlayer then
            local d = MyData()
            return d and d.Team
        end
        local dm = DataManager()
        local all = dm and dm.GetAllRegisteredPlayerData()
        local d = all and all[player]
        local ok, team = pcall(function() return d and d.Team end)
        return ok and team or nil
    end

    -- Drawing ------------------------------------------------------------------------------
    local espGui = Instance.new("ScreenGui")
    espGui.Name = "DawnsDingusEsp"
    espGui.ResetOnSpawn = false
    espGui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() espGui:Destroy() end)

    local tags = {} -- [object] = {Chams?, Label, Text}
    local function Drop(obj)
        local t = tags[obj]
        if t then
            if t.Chams then pcall(function() t.Chams:Destroy() end) end
            t.Label:Destroy()
            tags[obj] = nil
        end
    end
    tab:Add(function() for o in pairs(tags) do Drop(o) end end)

    local function Tag(obj, adornee, color, withChams)
        local t = tags[obj]
        if t and t.Color ~= color then Drop(obj) t = nil end
        if not t then
            local chams
            if withChams then
                chams = Dawn.Chams and Dawn.Chams.new(obj) or Instance.new("Highlight")
                if typeof(chams) == "Instance" then
                    chams.Adornee = obj
                    chams.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    chams.Parent = espGui
                end
                chams.FillColor, chams.OutlineColor = color, color
                chams.FillTransparency, chams.OutlineTransparency = 0.55, 0
            end
            local b = Instance.new("BillboardGui")
            b.AlwaysOnTop = true
            b.Size = UDim2.fromOffset(200, 24)
            b.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
            b.Adornee = adornee
            b.Parent = espGui
            local l = Instance.new("TextLabel")
            l.BackgroundTransparency = 1
            l.Size = UDim2.fromScale(1, 1)
            l.Font = Enum.Font.GothamBold
            l.TextSize = 13
            l.TextColor3 = color
            l.TextStrokeTransparency = 0.3
            l.Parent = b
            t = {Chams = chams, Label = b, Text = l, Color = color}
            tags[obj] = t
        end
        return t
    end

    local function Root(model)
        return model:FindFirstChild("ControllerRootPart") or model:FindFirstChild("HumanoidRootPart")
            or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
    end

    local function MyPos()
        local c = LocalPlayer.Character
        local r = c and Root(c)
        return r and r.Position or Workspace.CurrentCamera.CFrame.Position
    end

    local acc = 0
    local loop = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.25 then return end
        acc = 0
        local keep = {}
        local origin = MyPos()
        local myTeam = TeamOf(LocalPlayer)

        -- Players: as Hunter, every real player (the NPCs are never players).
        -- As Hider (or unknown), only the hunter(s).
        for _, p in ipairs(Players:GetPlayers()) do
            local c = p.Character
            local r = c and Root(c)
            if p ~= LocalPlayer and r then
                local team = TeamOf(p)
                local isHunter = team == "Hunter"
                local show = (myTeam == "Hunter" and settings.PlayerEsp and not isHunter)
                    or (myTeam ~= "Hunter" and settings.HunterEsp and isHunter)
                if show then
                    keep[c] = true
                    local color = isHunter and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(90, 190, 255)
                    local t = Tag(c, r, color, true)
                    t.Text.Text = string.format("%s%s · %dm", isHunter and "HUNTER " or "", p.DisplayName,
                        (r.Position - origin).Magnitude)
                end
            end
        end

        -- Tasks
        local tm = TaskManager()
        if settings.TaskEsp and tm and myTeam ~= "Hunter" then
            local mine = {}
            local d = MyData()
            pcall(function()
                for id in pairs(d and d.CurrentTaskList or {}) do mine[tostring(id)] = true end
                if d and d.CurrentExitTask then mine[tostring(d.CurrentExitTask)] = true end
            end)
            local ok, tasks = pcall(tm.GetRegisteredTasks)
            for _, tk in pairs(ok and tasks or {}) do
                local inst = tk.Instance
                local base = inst and (inst:FindFirstChild("Base") or inst:FindFirstChildWhichIsA("BasePart", true))
                local isMine = mine[tostring(tk.TaskID)] or tk.IsAvailable
                if base and (isMine or not settings.OnlyMyTasks) then
                    keep[inst] = true
                    local color = TASK_COLORS[tk.TaskType] or TASK_COLORS.WHITE
                    local t = Tag(inst, base:IsA("BasePart") and base or inst, color, false)
                    local pos = tk.CFrame and tk.CFrame.Position or origin
                    t.Text.Text = string.format("%s task%s · %dm", tostring(tk.TaskType):lower(),
                        isMine and " (yours)" or "", (pos - origin).Magnitude)
                end
            end
        end

        for o in pairs(tags) do
            if not keep[o] or not o.Parent then Drop(o) end
        end
    end)
    tab:Add(function() loop:Disconnect() end)

    -- Tasks: instant + automatic ---------------------------------------------------------------
    local function MyTasks()
        local tm, d = TaskManager(), MyData()
        local out = {}
        if not (tm and d) then return out end
        local ok, tasks = pcall(tm.GetRegisteredTasks)
        local want = {}
        pcall(function()
            for id in pairs(d.CurrentTaskList or {}) do want[tostring(id)] = true end
        end)
        for _, tk in pairs(ok and tasks or {}) do
            if want[tostring(tk.TaskID)] or tk.IsAvailable then table.insert(out, tk) end
        end
        return out
    end

    local function Call(remote, method, ...)
        local r = Remotes()
        local obj = r and r[remote]
        if not obj then return false, "remote not found" end
        local fn = obj[method]
        if type(fn) ~= "function" then return false, "no " .. method end
        return pcall(fn, obj, ...)
    end

    local busy = false
    local status

    -- 1) Instant: tell the server each task is done without doing it.
    local function InstantTasks()
        local tasks = MyTasks()
        if #tasks == 0 then status.Text = "No tasks to do (are you a Hider in a round?)" return 0, 0 end
        local done = 0
        for _, tk in ipairs(tasks) do
            Call("TellStartDoingTask", "FireServer", tk.TaskID)
            local ok, result = Call("RequestFinishTask", "InvokeServer", tk.TaskID)
            if ok and result then done = done + 1 end
            log("Event", string.format("Instant %s task %s -> %s", tostring(tk.TaskType), tostring(tk.TaskID), tostring(result)))
        end
        status.Text = string.format("Instant: %d / %d accepted", done, #tasks)
        return done, #tasks
    end

    -- 2) Automatic: actually do each task (go to it, hold its prompt for the full time).
    local function PromptOf(tk)
        local inst = tk.Instance
        return inst and inst:FindFirstChildWhichIsA("ProximityPrompt", true)
    end

    local function AutoTasks()
        local tasks = MyTasks()
        local c = LocalPlayer.Character
        local root = c and Root(c)
        if #tasks == 0 or not root then status.Text = "No tasks to do" return end
        local home = root.CFrame
        local done = 0
        for i, tk in ipairs(tasks) do
            if not alive then break end
            local prompt = PromptOf(tk)
            if prompt then
                status.Text = string.format("Auto: task %d / %d (%s)", i, #tasks, tostring(tk.TaskType))
                if settings.AutoTeleport and tk.CFrame then
                    root.CFrame = tk.CFrame * CFrame.new(0, 3, -3)
                    task.wait(0.3)
                end
                local hold = prompt.HoldDuration
                local ok = pcall(function() prompt:InputHoldBegin() end)
                if ok then
                    task.wait(hold + 0.25)
                    pcall(function() prompt:InputHoldEnd() end)
                elseif type(fireproximityprompt) == "function" then
                    pcall(fireproximityprompt, prompt, hold)
                    task.wait(hold + 0.25)
                end
                task.wait(0.4)
                if not tk.IsAvailable then done = done + 1 end
            end
        end
        if settings.AutoTeleport and settings.ReturnAfter and root.Parent then root.CFrame = home end
        status.Text = string.format("Auto: finished (%d tasks tried)", #tasks)
    end

    -- UI ----------------------------------------------------------------------------------------
    local espSection = ui.Section(list, "ESP", 1, "dingus.Esp", true)
    ui.Toggle(espSection, "As Hunter: show real players (blue)", settings, "PlayerEsp", 1, Save)
    ui.Toggle(espSection, "As Hider: show the hunter (red)", settings, "HunterEsp", 2, Save)
    ui.Toggle(espSection, "As Hider: task ESP", settings, "TaskEsp", 3, Save)
    ui.Toggle(espSection, "Only my tasks", settings, "OnlyMyTasks", 4, Save)
    ui.Label(espSection, "The NPC dinguses are never players, so every player character is real. The hunter "
        .. "is found from the team data your game already has; if the game hides it, it won't show.",
        5, {Faded = true, Height = 44})

    local taskSection = ui.Section(list, "Tasks", 2, "dingus.Tasks", true)
    ui.Button(taskSection, "Instant tasks (tell the server they're done)", 1, function()
        if busy then return end
        busy = true
        task.spawn(function()
            pcall(InstantTasks)
            busy = false
        end)
    end)
    ui.Button(taskSection, "Auto tasks (actually do them)", 2, function()
        if busy then return end
        busy = true
        task.spawn(function()
            pcall(AutoTasks)
            busy = false
        end)
    end)
    ui.Button(taskSection, "Instant, then auto for any that fail", 3, function()
        if busy then return end
        busy = true
        task.spawn(function()
            local ok, done, total = pcall(InstantTasks)
            if not ok or (total or 0) > (done or 0) then pcall(AutoTasks) end
            busy = false
        end)
    end)
    ui.Toggle(taskSection, "Auto: teleport to each task", settings, "AutoTeleport", 4, Save)
    ui.Toggle(taskSection, "Auto: go back where I was afterwards", settings, "ReturnAfter", 5, Save)
    status = ui.Label(taskSection, "", 6, {Faded = true, Height = 30})
end
