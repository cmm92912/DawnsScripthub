-- Dawn's Scriptbase
-- Games/SURVIVAL/gui.lua   (SURVIVAL)
--
-- This game has a real client anti-cheat (Client.Plugins.Anti_Cheat, parented to nil): it looks
-- for executor functions and hooks, reads the console / errors, and watches for new objects.
-- So this tab only READS the world: no hooks, no remotes, nothing added to the game's folders.
-- Everything it draws goes in Dawn's own hidden screen.
--
--   Locations: Workspace.Misc.Zones.LocationNotifiers.<part> {LocationName, Warn, MaxDistance}
--              (the parts that pop the "POWER STATION" style location banner)
--   CHAIN:     Workspace.Misc.AI.CHAIN (the chainsaw killer); anything else in Misc.AI too

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("Survival")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {Locations = true, Chain = true, ChainChams = true, OtherAI = true, Range = 3000})

    local alive = true
    tab:Add(function() alive = false end)

    local gui = Instance.new("ScreenGui")
    gui.Name = "DawnsSurvival"
    gui.ResetOnSpawn = false
    gui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() gui:Destroy() end)

    local function Root()
        local c = LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart")
    end

    local marks = {}
    local function Unmark(key)
        local m = marks[key]
        if not m then return end
        m.Bill:Destroy()
        if m.Cham then pcall(function() m.Cham:Destroy() end) end
        marks[key] = nil
    end

    local function Mark(key, part, text, color, chams, model)
        local m = marks[key]
        if not m then
            local bill = Instance.new("BillboardGui")
            bill.AlwaysOnTop = true
            bill.Size = UDim2.fromOffset(200, 34)
            bill.StudsOffset = Vector3.new(0, 3, 0)
            bill.Parent = gui
            local t = Instance.new("TextLabel")
            t.BackgroundTransparency = 1
            t.Size = UDim2.fromScale(1, 1)
            t.Font = Enum.Font.GothamBold
            t.TextSize = 13
            t.TextStrokeTransparency = 0.3
            t.Parent = bill
            m = {Bill = bill, Text = t}
            marks[key] = m
        end
        m.Bill.Adornee = part
        m.Text.Text = text
        m.Text.TextColor3 = color
        if chams and model and not m.Cham then
            m.Cham = Dawn.Chams and Dawn.Chams.new() or nil
            if m.Cham then
                m.Cham.Adornee = model
                m.Cham.FillColor = color
                m.Cham.OutlineColor = Color3.new(1, 1, 1)
                m.Cham.FillTransparency = 0.5
                m.Cham.OutlineTransparency = 0
            end
        elseif not chams and m.Cham then
            pcall(function() m.Cham:Destroy() end)
            m.Cham = nil
        end
    end
    tab:Add(function() for k in pairs(marks) do Unmark(k) end end)

    local function Scan()
        local keep = {}
        local root = Root()
        local misc = Workspace:FindFirstChild("Misc")
        local origin = root and root.Position or (Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position)
        if not misc or not origin then return end

        if settings.Locations then
            local zones = misc:FindFirstChild("Zones")
            local notifiers = zones and zones:FindFirstChild("LocationNotifiers")
            local seenNames = {}
            for _, p in ipairs(notifiers and notifiers:GetDescendants() or {}) do
                local name = p:IsA("BasePart") and p:GetAttribute("LocationName")
                if name and not seenNames[name] then
                    seenNames[name] = true
                    local d = (p.Position - origin).Magnitude
                    if d <= settings.Range then
                        keep[p] = true
                        local warn = p:GetAttribute("Warn") == true
                        Mark(p, p, ("%s%s\n%dm"):format(tostring(name), warn and "  (danger)" or "", math.floor(d)),
                            warn and Color3.fromRGB(255, 110, 90) or Color3.fromRGB(120, 210, 255))
                    end
                end
            end
        end

        local ai = misc:FindFirstChild("AI")
        for _, model in ipairs(ai and ai:GetChildren() or {}) do
            local isChain = model.Name:upper() == "CHAIN"
            if model:IsA("Model") and ((isChain and settings.Chain) or (not isChain and settings.OtherAI)) then
                local part = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head") or model.PrimaryPart
                if part then
                    local d = (part.Position - origin).Magnitude
                    keep[model] = true
                    local hum = model:FindFirstChildOfClass("Humanoid")
                    local hp = hum and ("  %d hp"):format(hum.Health) or ""
                    Mark(model, part, ("%s%s\n%dm"):format(model.Name, hp, math.floor(d)),
                        isChain and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(255, 170, 60),
                        isChain and settings.ChainChams, model)
                end
            end
        end

        for key in pairs(marks) do
            if not keep[key] then Unmark(key) end
        end
    end

    task.spawn(function()
        while alive do
            pcall(Scan)
            task.wait(0.25)
        end
    end)

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "SurvivalMain")
    local esp = ui.Section(list, "ESP", 1, "Survival.Esp", true)
    ui.Toggle(esp, "Locations (names + distance; red = the game warns about it)", settings, "Locations", 1, Save)
    ui.Toggle(esp, "CHAIN (name, health, distance)", settings, "Chain", 2, Save)
    ui.Toggle(esp, "CHAIN chams (see him through walls)", settings, "ChainChams", 3, Save)
    ui.Toggle(esp, "Other AI (anything else that spawns in Misc.AI)", settings, "OtherAI", 4, Save)
    ui.Slider(esp, "Location range (studs)", settings, "Range", 5, {Min = 100, Max = 10000, Step = 100}, Save)
    ui.Label(esp, "This game has an anti-cheat that looks for hooks and executor stuff. This tab only reads the world, nothing else.", 6, {Faded = true, Height = 44})
end
