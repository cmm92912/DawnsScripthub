-- Dawn's Scriptbase
-- Games/The Unaffiliated/gui.lua
--
-- From the dump (PlaceId 18961595456): every puzzle panel is a Part > SurfaceGui > Frame whose
-- attributes hold the puzzle: question, awnser (sic), awnser2 + has_anwser2, case_sensitive,
-- cooldown, prereq, id. So answers can be read straight off the panel.
--
-- This game baits hooks (it calls workspace:FireServer() to catch __namecall hooks), so this tab
-- hooks nothing: it only reads attributes and draws billboards.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local ANSWER_COLOR = Color3.fromRGB(120, 255, 160)
local PICK_COLOR = Color3.fromRGB(255, 220, 90)
local SOLVED_COLOR = Color3.fromRGB(150, 150, 160)

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("TheUnaffiliated")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {RangeEsp = false, Range = 40, ShowQuestion = true, AutoAnswer = false, PreferSecond = true, AuraRange = 15, AuraDelay = 0.6, SolvedMode = "Different colour"})

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "UnaffiliatedMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Unaffiliated] " .. msg) end

    local holder = Instance.new("Folder")
    holder.Name = "DawnsUnaffiliated"
    holder.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() holder:Destroy() end)

    -- Panels ---------------------------------------------------------------------------------

    local panels = {} -- [frame] = part

    local function Track(d)
        if d:IsA("Frame") and d:GetAttribute("awnser") ~= nil then
            local part = d:FindFirstAncestorWhichIsA("BasePart")
            if part then panels[d] = part end
        end
    end

    task.spawn(function()
        local all = Workspace:GetDescendants()
        for i, d in ipairs(all) do
            Track(d)
            if i % 5000 == 0 then task.wait() end
        end
        local n = 0
        for _ in pairs(panels) do n = n + 1 end
        log("Event", "Found " .. n .. " puzzle panels")
    end)
    local added = Workspace.DescendantAdded:Connect(Track)
    local removed = Workspace.DescendantRemoving:Connect(function(d) panels[d] = nil end)
    tab:Add(function() added:Disconnect() removed:Disconnect() end)

    local function Info(frame)
        local a = tostring(frame:GetAttribute("awnser") or "")
        local a2 = frame:GetAttribute("has_anwser2") and frame:GetAttribute("awnser2")
        local text = a
        if a2 and tostring(a2) ~= "" then text = text .. "\n  or: " .. tostring(a2) end
        local extras = {}
        if frame:GetAttribute("case_sensitive") then table.insert(extras, "case sensitive") end
        if frame:GetAttribute("prereq") then table.insert(extras, "needs " .. tostring(frame:GetAttribute("prereq"))) end
        if #extras > 0 then text = text .. "\n(" .. table.concat(extras, ", ") .. ")" end
        return text, tostring(frame:GetAttribute("question") or "")
    end

    local function Billboard(part, color)
        local b = Instance.new("BillboardGui")
        b.AlwaysOnTop = true
        b.LightInfluence = 0
        b.Size = UDim2.fromOffset(260, 70)
        b.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + 1.5, 0)
        b.Adornee = part
        b.Parent = holder
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = UDim2.fromScale(1, 1)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 14
        t.TextWrapped = true
        t.TextColor3 = color
        t.TextStrokeTransparency = 0.2
        t.TextYAlignment = Enum.TextYAlignment.Bottom
        t.Parent = b
        return b, t
    end

    -- Solved puzzles -----------------------------------------------------------------------------
    -- Asked from the server with LoadPlayerDataTable (the request the game makes on join),
    -- kept up to date from PanelSolvedSub, and from anything auto answer submits.

    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local solved = {} -- [id] = true
    local solvedCount = 0

    local function MarkFrom(value, depth)
        depth = depth or 0
        if depth > 3 then return end
        if type(value) == "string" then
            if not solved[value] then solved[value] = true solvedCount = solvedCount + 1 end
        elseif type(value) == "table" then
            for k, v in pairs(value) do
                if type(k) == "string" and (v == true or type(v) == "number" or type(v) == "table" or type(v) == "string") then
                    if not solved[k] then solved[k] = true solvedCount = solvedCount + 1 end
                end
                if type(v) == "string" or type(v) == "table" then MarkFrom(v, depth + 1) end
            end
        end
    end

    local function Preview(v)
        if type(v) ~= "table" then return tostring(v) end
        local parts, n = {}, 0
        for k, x in pairs(v) do
            n = n + 1
            if n <= 6 then table.insert(parts, tostring(k) .. "=" .. tostring(x)) end
        end
        return "{" .. table.concat(parts, ", ") .. (n > 6 and (", … " .. n .. " total") or "") .. "}"
    end

    local lastSolvedRaw
    local function Serialize(v, depth, out)
        depth = depth or 0
        out = out or {}
        local pad = string.rep("  ", depth)
        if type(v) ~= "table" then
            table.insert(out, pad .. typeof(v) .. ": " .. tostring(v))
            return out
        end
        for k, x in pairs(v) do
            if type(x) == "table" and depth < 4 then
                table.insert(out, pad .. tostring(k) .. " =")
                Serialize(x, depth + 1, out)
            else
                table.insert(out, pad .. tostring(k) .. " = " .. typeof(x) .. ": " .. tostring(x))
            end
        end
        return out
    end

    local function RefreshSolved()
        -- Same request the game makes when you join: {[panelId] = 0 unsolved / 1 solved / 2 second answer}.
        local fn = ReplicatedStorage:FindFirstChild("LoadPlayerDataTable")
        if not fn then return end
        local ok, result = pcall(fn.InvokeServer, fn)
        lastSolvedRaw = result
        if ok and type(result) == "table" then
            for id, status in pairs(result) do
                local n = status == true and 1 or tonumber(status) or 0
                if n >= 1 and not solved[tostring(id)] then
                    solved[tostring(id)] = true
                    solvedCount = solvedCount + 1
                elseif n == 0 and solved[tostring(id)] then
                    solved[tostring(id)] = nil
                    solvedCount = solvedCount - 1
                end
            end
            log("Event", "Solved list: " .. Preview(result) .. "  (" .. solvedCount .. " marked)")
        else
            log("Warning", "LoadPlayerDataTable failed: " .. tostring(result))
        end
    end
    task.spawn(RefreshSolved)

    local sub = ReplicatedStorage:FindFirstChild("PanelSolvedSub")
    if sub then
        local c = sub.OnClientEvent:Connect(function(...)
            local args = {...}
            for _, a in ipairs(args) do MarkFrom(a) end
            log("Event", "PanelSolvedSub: " .. Preview(args))
        end)
        tab:Add(function() c:Disconnect() end)
    end

    -- The game marks solved panels on the panel itself (it fills the box in / locks it), so
    -- that's checked too: box text already equals an accepted answer, or the box is locked.
    local function IsSolved(frame)
        local id = frame:GetAttribute("id")
        if id ~= nil and solved[tostring(id)] then return true end
        local box = frame:FindFirstChildWhichIsA("TextBox", true)
        if box then
            if box.TextEditable == false then return true end
            local t = box.Text:lower()
            if t ~= "" then
                local a = tostring(frame:GetAttribute("awnser") or ""):lower()
                local a2 = tostring(frame:GetAttribute("awnser2") or ""):lower()
                if t == a or (a2 ~= "" and t == a2) then return true end
            end
        end
        return false
    end

    -- Click to reveal ---------------------------------------------------------------------------

    local picking = false
    local revealed = {} -- [frame] = billboard

    local function PanelAt(screenPos)
        local cam = Workspace.CurrentCamera
        local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {LocalPlayer.Character}
        local hit = Workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
        if not hit then return nil end
        -- The hit part itself, or something a couple of levels up, holds the panel's frame.
        local node = hit.Instance
        for _ = 1, 3 do
            if not node then break end
            for frame, part in pairs(panels) do
                if part == node or frame:IsDescendantOf(node) then return frame, part end
            end
            node = node.Parent
        end
        -- Fallback: nearest panel to the hit point.
        local best, bp, bd = nil, nil, 4
        for frame, part in pairs(panels) do
            local d = (part.Position - hit.Position).Magnitude
            if d < bd then best, bp, bd = frame, part, d end
        end
        return best, bp
    end

    local pickStatus
    local clickConn = UserInputService.InputBegan:Connect(function(input)
        if not picking then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
        picking = false
        local frame, part = PanelAt(Vector2.new(input.Position.X, input.Position.Y))
        if not frame then
            if pickStatus then pickStatus.Text = "That wasn't a puzzle panel. Press Reveal and try again." end
            return
        end
        if revealed[frame] then revealed[frame]:Destroy() end
        local b, t = Billboard(part, PICK_COLOR)
        local answer, question = Info(frame)
        t.Text = answer
        revealed[frame] = b
        if pickStatus then pickStatus.Text = "“" .. question:sub(1, 40) .. "” → " .. answer:gsub("\n.*", "") end
        log("Event", "Panel " .. tostring(frame:GetAttribute("id")) .. ": " .. question .. " -> " .. answer)
    end)
    tab:Add(function() clickConn:Disconnect() end)

    -- Range ESP -----------------------------------------------------------------------------------

    local rangeTags = {}
    local acc = 0
    local loop = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.3 then return end
        acc = 0
        local keep = {}
        if settings.RangeEsp then
            local c = LocalPlayer.Character
            local root = c and c:FindFirstChild("HumanoidRootPart")
            local origin = root and root.Position or Workspace.CurrentCamera.CFrame.Position
            for frame, part in pairs(panels) do
                local done = IsSolved(frame)
                local hide = done and settings.SolvedMode == "Hide"
                if not hide and not revealed[frame] and part.Parent and (part.Position - origin).Magnitude <= settings.Range then
                    keep[frame] = true
                    local tag = rangeTags[frame]
                    if settings.SolvedMode == "Show normally" then done = false end
                    local color = done and SOLVED_COLOR or ANSWER_COLOR
                    if tag and tag.Done ~= done then tag.B:Destroy() tag = nil end
                    if not tag then
                        local b, t = Billboard(part, color)
                        tag = {B = b, T = t, Done = done}
                        rangeTags[frame] = tag
                    end
                    local answer, question = Info(frame)
                    tag.T.Text = settings.ShowQuestion and (question:sub(1, 30) .. " →\n" .. answer) or answer
                end
            end
        end
        for frame, tag in pairs(rangeTags) do
            if not keep[frame] then tag.B:Destroy() rangeTags[frame] = nil end
        end
    end)
    tab:Add(function() loop:Disconnect() end)

    -- Submitting: the game checks a panel's answer every time its box's Text changes
    -- (LingloxScript setupTextboxLogic), so just setting Text solves it: no focus, no keyboard.
    -- Panels tagged SubmitOnReturn only check on Enter, so their Enter handler is run directly.
    local function Submit(box, frame, answer)
        box.Text = answer
        if frame:HasTag("SubmitOnReturn") and type(getconnections) == "function" then
            for _, conn in ipairs(getconnections(box.FocusLost)) do
                if conn.Function then pcall(conn.Function, true) end
            end
        end
    end

    local function AnswerFor(frame)
        local a2 = frame:GetAttribute("awnser2")
        if settings.PreferSecond and a2 and tostring(a2) ~= "" then return tostring(a2) end
        return tostring(frame:GetAttribute("awnser") or "")
    end

    -- Auto answer ---------------------------------------------------------------------------------
    -- When you click into a panel's text box, fill in the answer and submit it the same way
    -- pressing Enter does, through Submit() below, after handing the keyboard straight back.

    local function PanelFrameOf(box)
        local node = box.Parent
        for _ = 1, 4 do
            if not node then return nil end
            if node:IsA("Frame") and node:GetAttribute("awnser") ~= nil then return node end
            node = node.Parent
        end
    end

    local focusConn = UserInputService.TextBoxFocused:Connect(function(box)
        if not settings.AutoAnswer then return end
        local frame = PanelFrameOf(box)
        if not frame then return end
        local answer = AnswerFor(frame)
        if answer == "" or not box.TextEditable then return end
        do
            -- Hand the keyboard straight back, then fill the answer in (that's what solves it).
            task.defer(function()
                if box:IsFocused() then box:ReleaseFocus(false) end
                Submit(box, frame, answer)
            end)
            local id = frame:GetAttribute("id")
            if id and not solved[tostring(id)] then solved[tostring(id)] = true solvedCount = solvedCount + 1 end
            log("Event", "Auto-answered " .. tostring(frame:GetAttribute("id")) .. ": " .. answer)
        end
    end)
    tab:Add(function() focusConn:Disconnect() end)

    -- Solve aura ----------------------------------------------------------------------------------
    -- Same as auto answer, but for every unsolved puzzle in range: focus its box, type the
    -- answer, submit like Enter. One at a time, spaced out, respecting each panel's cooldown.

    local auraOn = false
    local tried = {} -- [frame] = os.clock() of last attempt

    local function BoxOf(frame)
        return frame:FindFirstChildWhichIsA("TextBox", true)
    end

    task.spawn(function()
        while true do
            task.wait(0.2)
            if not tab.Dawn or not holder.Parent then break end
            if auraOn then
                local c = LocalPlayer.Character
                local root = c and c:FindFirstChild("HumanoidRootPart")
                if root then
                    local best, bestD
                    for frame, part in pairs(panels) do
                        if part.Parent and not IsSolved(frame) and frame:GetAttribute("prereq") == nil then
                            local d = (part.Position - root.Position).Magnitude
                            local cool = (tonumber(frame:GetAttribute("cooldown")) or 0) + 2
                            if d <= settings.AuraRange and (not tried[frame] or os.clock() - tried[frame] > cool)
                                and (not bestD or d < bestD) then
                                best, bestD = frame, d
                            end
                        end
                    end
                    local box = best and BoxOf(best)
                    if box then
                        tried[best] = os.clock()
                        local answer = AnswerFor(best)
                        if box.TextEditable then Submit(box, best, answer) end
                        local id = best:GetAttribute("id")
                        log("Event", "Aura solved " .. tostring(id) .. ": " .. answer)
                        if id and not solved[tostring(id)] then solved[tostring(id)] = true solvedCount = solvedCount + 1 end
                        task.wait(settings.AuraDelay)
                    end
                end
            end
        end
    end)
    tab:Add(function() auraOn = false end)

    -- UI ----------------------------------------------------------------------------------------

    local answers = ui.Section(list, "Answers", 1, "Unaffiliated.Answers", true)
    ui.Button(answers, "Reveal: then click a puzzle", 1, function()
        picking = true
        if pickStatus then pickStatus.Text = "Click a puzzle panel..." end
    end)
    ui.Button(answers, "Clear revealed answers", 2, function()
        for f, b in pairs(revealed) do b:Destroy() revealed[f] = nil end
    end)
    pickStatus = ui.Label(answers, "", 3, {Faded = true, Height = 34})

    local auto = ui.Section(list, "Auto answer", 2, "Unaffiliated.Auto", true)
    ui.Toggle(auto, "Answer instantly when I click a puzzle's input", settings, "AutoAnswer", 1, Save)
    ui.Toggle(auto, "Use the second answer when a puzzle has one (counts as the better solve)", settings, "PreferSecond", 3, Save)
    ui.Label(auto, "Fills in the stored answer; the game checks answers as you type, so that's all it takes. "
        .. "Careful: clicking a puzzle that's ALREADY solved un-solves it (that's the game's own feature).",
        2, {Faded = true, Height = 44})

    local auraSection = ui.Section(list, "Solve aura", 3, "Unaffiliated.Aura", false)
    local auraStatus
    local confirmUntil = 0
    ui.Button(auraSection, "Start / stop solve aura", 1, function()
        if auraOn then
            auraOn = false
            auraStatus.Text = "Solve aura is off."
            return
        end
        if os.clock() > confirmUntil then
            confirmUntil = os.clock() + 5
            auraStatus.Text = "This answers every puzzle around you automatically, which is obvious to anyone "
                .. "watching your solve count. Press again within 5s to turn it on."
            return
        end
        confirmUntil = 0
        auraOn = true
        auraStatus.Text = "Solve aura is ON. Press again to stop."
    end)
    ui.Slider(auraSection, "Aura range (studs)", settings, "AuraRange", 2, {Min = 5, Max = 40}, Save)
    ui.Slider(auraSection, "Seconds between solves", settings, "AuraDelay", 3, {Min = 0.1, Max = 5, Step = 0.1}, Save)
    auraStatus = ui.Label(auraSection, "Solve aura is off. It always starts off when the tab loads.", 4, {Faded = true, Height = 44})

    local range = ui.Section(list, "Range Answer ESP", 4, "Unaffiliated.Range", true)
    ui.Toggle(range, "Show answers on every puzzle in range", settings, "RangeEsp", 1, Save)
    ui.Slider(range, "Range (studs)", settings, "Range", 2, {Min = 5, Max = 300}, Save)
    ui.Toggle(range, "Show the question too", settings, "ShowQuestion", 3, Save)
    ui.Choice(range, "Already solved puzzles", settings, "SolvedMode", 5, {"Different colour", "Hide", "Show normally"}, Save)
    ui.Button(range, "Refresh solved list", 6, function() task.spawn(RefreshSolved) end)
    ui.Button(range, "Save solved list to a file (for Claude)", 8, function()
        task.spawn(function()
            RefreshSolved()
            local path = Dawn.Storage.WriteText("Dumps/Linglox Solved List " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt",
                table.concat(Serialize(lastSolvedRaw), "\n"))
            log("Event", "Saved solved list to " .. tostring(path))
        end)
    end)
    ui.Label(range, "Solved ones are grey with 'Different colour'. The solved list is asked from the server "
        .. "when the tab loads.", 7, {Faded = true, Height = 30})
end
