-- Dawn's Scriptbase
-- Games/Passport Pls/gui.lua
--
-- Farming (ReplicatedStorage.Features.Jobs.JobsClient.Farming):
--   Wheat parts are tagged "JobWheat". Each has GrowStart (server time it was planted/cut) and
--   GrownCFrame; the field (wheat.Parent.Parent) has GrowTime (100s by default).
--   Ready to harvest = GetServerTimeNow() >= GrowStart + GrowTime.
-- How a harvest is sent isn't in the client code (it's a server-side click/prompt/touch), so
-- the harvester tries whatever the wheat has: ClickDetector, ProximityPrompt, or a touch.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("PassportPls")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {WheatEsp = true, ShowGrowing = false, InstantWheat = true, InstantAll = false, Harvest = false, HarvestRange = 25, HarvestRate = 10})

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "PassportMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Passport Pls] " .. msg) end
    local alive = true
    tab:Add(function() alive = false end)

    local function GrowTime(wheat)
        local field = wheat.Parent and wheat.Parent.Parent
        return (field and field:GetAttribute("GrowTime")) or 100
    end

    local function TimeLeft(wheat)
        local start = wheat:GetAttribute("GrowStart")
        if type(start) ~= "number" then return 0 end -- no timer = standing wheat, ready
        return start + GrowTime(wheat) - Workspace:GetServerTimeNow()
    end

    local function Root()
        local c = LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart")
    end

    -- ESP ------------------------------------------------------------------------------------
    local gui = Instance.new("ScreenGui")
    gui.Name = "DawnsPassportEsp"
    gui.ResetOnSpawn = false
    gui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() gui:Destroy() end)

    local marks = {} -- [wheat] = {Box, Label, Text}
    local function Unmark(w)
        local m = marks[w]
        if m then m.Box:Destroy() if m.Label then m.Label:Destroy() end marks[w] = nil end
    end

    local READY = Color3.fromRGB(90, 255, 110)
    local GROWING = Color3.fromRGB(255, 200, 60)

    local function Mark(w, ready, left)
        local m = marks[w]
        if not m then
            local box = Instance.new("BoxHandleAdornment")
            box.Adornee = w
            box.AlwaysOnTop = true
            box.ZIndex = 2
            box.Size = w.Size
            box.Transparency = 0.55
            box.Parent = gui
            local label
            if not ready then
                label = Instance.new("BillboardGui")
                label.Adornee = w
                label.AlwaysOnTop = true
                label.Size = UDim2.fromOffset(60, 18)
                label.StudsOffset = Vector3.new(0, w.Size.Y / 2 + 1, 0)
                label.Parent = gui
                local t = Instance.new("TextLabel")
                t.BackgroundTransparency = 1
                t.Size = UDim2.fromScale(1, 1)
                t.Font = Enum.Font.GothamBold
                t.TextSize = 12
                t.TextColor3 = GROWING
                t.TextStrokeTransparency = 0.3
                t.Parent = label
            end
            m = {Box = box, Label = label, Ready = ready}
            marks[w] = m
        end
        if m.Ready ~= ready then Unmark(w) return Mark(w, ready, left) end
        m.Box.Color3 = ready and READY or GROWING
        if m.Label then m.Label.TextLabel.Text = string.format("%ds", math.ceil(left)) end
    end

    local acc = 0
    local loop = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.3 then return end
        acc = 0
        local keep = {}
        if settings.WheatEsp then
            for _, w in ipairs(CollectionService:GetTagged("JobWheat")) do
                if w:IsA("BasePart") and w:IsDescendantOf(Workspace) then
                    local left = TimeLeft(w)
                    local ready = left <= 0
                    if ready or settings.ShowGrowing then
                        keep[w] = true
                        Mark(w, ready, left)
                    end
                end
            end
        end
        for w in pairs(marks) do
            if not keep[w] or not w.Parent then Unmark(w) end
        end
    end)
    tab:Add(function() loop:Disconnect() for w in pairs(marks) do Unmark(w) end end)

    -- Instant prompts ------------------------------------------------------------------------
    -- Holding a prompt still works the normal way; its hold time is just set to 0, so the
    -- harvest finishes the moment you press. Original hold times come back when turned off.
    local ProximityPromptService = game:GetService("ProximityPromptService")
    local savedHold = {} -- [prompt] = original HoldDuration

    local function IsWheatPrompt(prompt)
        local node = prompt.Parent
        for _ = 1, 4 do
            if not node then return false end
            if CollectionService:HasTag(node, "JobWheat") or node.Name == "WheatField" then return true end
            node = node.Parent
        end
        return false
    end

    local function Fix(prompt)
        local want = settings.InstantAll or (settings.InstantWheat and IsWheatPrompt(prompt))
        if want then
            if savedHold[prompt] == nil then savedHold[prompt] = prompt.HoldDuration end
            if prompt.HoldDuration ~= 0 then prompt.HoldDuration = 0 end
        elseif savedHold[prompt] ~= nil then
            prompt.HoldDuration = savedHold[prompt]
            savedHold[prompt] = nil
        end
    end

    -- Catch prompts the moment they show up for you, plus a sweep for ones already on screen.
    local shown = ProximityPromptService.PromptShown:Connect(function(prompt) pcall(Fix, prompt) end)
    local began = ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt) pcall(Fix, prompt) end)
    tab:Add(function() shown:Disconnect() began:Disconnect() end)
    task.spawn(function()
        while alive do
            for prompt in pairs(savedHold) do
                if prompt.Parent then pcall(Fix, prompt) else savedHold[prompt] = nil end
            end
            task.wait(0.5)
        end
    end)
    tab:Add(function()
        for prompt, hold in pairs(savedHold) do pcall(function() prompt.HoldDuration = hold end) end
    end)

    -- Auto harvest (optional) --------------------------------------------------------------------------------------------------------------------------------
    local recent = {}
    local method = nil -- what worked last, logged once

    local function Harvest(w)
        local root = Root()
        local cd = w:FindFirstChildWhichIsA("ClickDetector", true) or (w.Parent and w.Parent:FindFirstChildWhichIsA("ClickDetector"))
        if cd and type(fireclickdetector) == "function" then
            pcall(fireclickdetector, cd)
            return "click"
        end
        local pp = w:FindFirstChildWhichIsA("ProximityPrompt", true) or (w.Parent and w.Parent:FindFirstChildWhichIsA("ProximityPrompt", true))
        if pp and type(fireproximityprompt) == "function" then
            pcall(fireproximityprompt, pp)
            return "prompt"
        end
        if type(firetouchinterest) == "function" and root then
            -- touch with the held tool if there is one (scythe), else the body
            local tool = LocalPlayer.Character:FindFirstChildOfClass("Tool")
            local part = tool and tool:FindFirstChild("Handle") or root
            pcall(firetouchinterest, part, w, 0)
            pcall(firetouchinterest, part, w, 1)
            return "touch"
        end
        return nil
    end

    local harvestStatus
    task.spawn(function()
        while alive do
            task.wait(1 / math.max(1, settings.HarvestRate))
            if settings.Harvest then
                local root = Root()
                if root then
                    local best, bd
                    for _, w in ipairs(CollectionService:GetTagged("JobWheat")) do
                        if w:IsA("BasePart") and TimeLeft(w) <= 0 and (not recent[w] or os.clock() - recent[w] > 2) then
                            local d = (w.Position - root.Position).Magnitude
                            if d <= settings.HarvestRange and (not bd or d < bd) then best, bd = w, d end
                        end
                    end
                    if best then
                        recent[best] = os.clock()
                        local how = Harvest(best)
                        if how ~= method then
                            method = how
                            log("Event", "Harvesting by " .. tostring(how))
                            if harvestStatus then
                                harvestStatus.Text = how and ("Harvesting by " .. how) or "Couldn't find a way to harvest this wheat"
                            end
                        end
                    end
                end
            end
        end
    end)

    -- UI ---------------------------------------------------------------------------------------
    local farm = ui.Section(list, "Farming", 1, "Passport.Farming", true)
    ui.Toggle(farm, "Wheat ESP (green = ready to harvest)", settings, "WheatEsp", 1, Save)
    ui.Toggle(farm, "Also show growing wheat (yellow, with seconds left)", settings, "ShowGrowing", 2, Save)
    ui.Toggle(farm, "Instant harvest (no hold time on wheat)", settings, "InstantWheat", 3, Save)
    ui.Toggle(farm, "No hold time on every prompt in the game", settings, "InstantAll", 4, Save)
    ui.Toggle(farm, "Auto harvest (harvests ready wheat around you by itself)", settings, "Harvest", 5, Save)
    ui.Slider(farm, "Auto harvest range (studs)", settings, "HarvestRange", 6, {Min = 5, Max = 100}, Save)
    ui.Slider(farm, "Auto harvests per second", settings, "HarvestRate", 7, {Min = 1, Max = 30}, Save)
    harvestStatus = ui.Label(farm, "Instant harvest: press the prompt and it finishes right away.", 8, {Faded = true, Height = 30})
end
