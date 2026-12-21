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

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("TheUnaffiliated")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {RangeEsp = false, Range = 40, ShowQuestion = true, AutoAnswer = false})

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
                if not revealed[frame] and part.Parent and (part.Position - origin).Magnitude <= settings.Range then
                    keep[frame] = true
                    local tag = rangeTags[frame]
                    if not tag then
                        local b, t = Billboard(part, ANSWER_COLOR)
                        tag = {B = b, T = t}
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

    -- Auto answer ---------------------------------------------------------------------------------
    -- When you click into a panel's text box, fill in the answer and submit it the same way
    -- pressing Enter does (ReleaseFocus(true) fires the game's own FocusLost(enterPressed)).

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
        local answer = tostring(frame:GetAttribute("awnser") or "")
        if answer == "" then return end
        task.defer(function()
            box.Text = answer
            box:ReleaseFocus(true)
            log("Event", "Auto-answered " .. tostring(frame:GetAttribute("id")) .. ": " .. answer)
        end)
    end)
    tab:Add(function() focusConn:Disconnect() end)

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
    ui.Label(auto, "Types the stored answer and submits it like pressing Enter, so it goes through the "
        .. "game's normal check. Puzzles you can't access yet (prereq) still get refused by the game.",
        2, {Faded = true, Height = 44})

    local range = ui.Section(list, "Range Answer ESP", 3, "Unaffiliated.Range", true)
    ui.Toggle(range, "Show answers on every puzzle in range", settings, "RangeEsp", 1, Save)
    ui.Slider(range, "Range (studs)", settings, "Range", 2, {Min = 5, Max = 300}, Save)
    ui.Toggle(range, "Show the question too", settings, "ShowQuestion", 3, Save)
    ui.Label(range, "Reads the answer stored on each panel; nothing is sent or hooked.", 4, {Faded = true, Height = 20})
end
