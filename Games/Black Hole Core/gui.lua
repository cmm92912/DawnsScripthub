-- Dawn's Scriptbase
-- Games/Black Hole Core/gui.lua   ([UPD] Black Hole Core)
--
-- Core state lives in Workspace.Facility.Core.VALUES:
--   Variables (Temperature, Stability, Status, CoolantLaser1/2, Meltdown, CoolantLeak, ...)
--   Aggregate (Opening1-5, Anti1-3, Light1-2: 1 = on/open)
--   NonCore.Variables (CoolantReserve, IntakePump, OutletPump, BrokenGens, BrokenAntiLasers,
--   BrokenHeatLasers, ...)
-- Every button, switch, valve and prompt in Workspace.Facility can be pressed from the Remote
-- control page. Situations (Smart stability) press those controls when their conditions are met.
-- Ores carry the CollectionService tag "Ore" and a Health attribute.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI
    local GUI = Dawn.GUI

    local settings = Dawn.GameConfig.Section("BlackHoleCore")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {
        Hud = true, EspProblems = true, EspFuel = false, EspOres = false, EspRange = 600,
        TeleportToPress = true, SmartOn = false, AutoOn = false, AutoGoal = 6000, AutoDeviation = 500,
    })
    if type(settings.Situations) ~= "table" then settings.Situations = {} end

    local alive = true
    tab:Add(function() alive = false end)
    local function log(kind, msg) pcall(Dawn.Log, kind, "[BHC] " .. msg) end

    local function Root()
        local c = LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart")
    end

    -- Values ------------------------------------------------------------------------------------
    local function ValuesFolder()
        local f = Workspace:FindFirstChild("Facility")
        f = f and f:FindFirstChild("Core")
        return f and f:FindFirstChild("VALUES")
    end

    local valueCache = {}
    local function Value(name)
        local v = valueCache[name]
        if v and v.Parent then return v.Value end
        local root = ValuesFolder()
        if not root then return nil end
        for _, path in ipairs({{"Variables"}, {"Aggregate"}, {"NonCore", "Variables"}, {"NonCore", "Aggregate"}, {"Weather"}, {"Constants"}}) do
            local folder = root
            for _, p in ipairs(path) do folder = folder and folder:FindFirstChild(p) end
            local found = folder and folder:FindFirstChild(name)
            if found and found:IsA("ValueBase") then
                valueCache[name] = found
                return found.Value
            end
        end
        return nil
    end

    -- The values a situation can check, in menu order.
    local VARS = {
        {"Temperature", "Temperature (K)"}, {"Stability", "Stability (%)"}, {"CoolantReserve", "Coolant reserve (%)"},
        {"OpeningsOpen", "Openings open (0-5)"}, {"AntiOn", "Anti lasers on (0-3)"}, {"HeatOn", "Heat lasers on (0-2)"},
        {"CoolantLaser1", "Coolant laser 1 (0-1)"}, {"CoolantLaser2", "Coolant laser 2 (0-1)"},
        {"IntakePump", "Intake pump on"}, {"OutletPump", "Outlet pump on"},
        {"BrokenAntiLasers", "Broken anti lasers"}, {"BrokenHeatLasers", "Broken heat lasers"}, {"BrokenGens", "Broken generators"},
        {"CoolantLeak", "Coolant leak"}, {"ElectricBroken", "Electric broken"}, {"RadiationLeak", "Radiation leak"},
        {"Meltdown", "Meltdown"}, {"Freezedown", "Freezedown"}, {"Started", "Core started"}, {"ShellUp", "Shell up"},
    }
    for i = 1, 5 do table.insert(VARS, {"Opening" .. i, "Opening " .. i .. " open"}) end
    for i = 1, 3 do table.insert(VARS, {"Anti" .. i, "Anti laser " .. i .. " on"}) end
    for i = 1, 2 do table.insert(VARS, {"Light" .. i, "Heat laser " .. i .. " on"}) end

    local function Read(var)
        local function count(prefix, n)
            local c = 0
            for i = 1, n do if Value(prefix .. i) == 1 then c = c + 1 end end
            return c
        end
        if var == "OpeningsOpen" then return count("Opening", 5) end
        if var == "AntiOn" then return count("Anti", 3) end
        if var == "HeatOn" then return count("Light", 2) end
        local v = Value(var)
        if type(v) == "boolean" then return v and 1 or 0 end
        return v
    end

    -- HUD (bottom right) --------------------------------------------------------------------------
    local gui = Instance.new("ScreenGui")
    gui.Name = "DawnsBHC"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() gui:Destroy() end)

    local hud = Instance.new("TextLabel")
    hud.AnchorPoint = Vector2.new(1, 1)
    hud.Position = UDim2.new(1, -16, 1, -16)
    hud.Size = UDim2.fromOffset(260, 150)
    hud.BackgroundTransparency = 1
    hud.Font = Enum.Font.GothamBold
    hud.TextSize = 16
    hud.TextColor3 = Color3.new(1, 1, 1)
    hud.TextStrokeTransparency = 0.4
    hud.TextXAlignment = Enum.TextXAlignment.Right
    hud.TextYAlignment = Enum.TextYAlignment.Bottom
    hud.RichText = true
    hud.Parent = gui

    local function Color(hex, text) return ('<font color="#%s">%s</font>'):format(hex, text) end

    local function HudText()
        local temp, stab = Read("Temperature"), Read("Stability")
        if not temp then return "Core: no data" end
        local lines = {}
        local tempHex = temp > 50000 and "FF5050" or temp < 3000 and "7FD4FF" or "FFFFFF"
        table.insert(lines, "Temperature: " .. Color(tempHex, ("%s K"):format(math.floor(temp))))
        local stabHex = (stab or 100) < 40 and "FF5050" or (stab or 100) < 75 and "FFC850" or "7CFF8A"
        table.insert(lines, "Stability: " .. Color(stabHex, ("%.1f%%"):format(stab or 0)))
        table.insert(lines, ("Openings: %d/5   Anti: %d/3   Heat: %d/2"):format(Read("OpeningsOpen"), Read("AntiOn"), Read("HeatOn")))
        table.insert(lines, ("Coolant lasers: %d%% / %d%%"):format((Read("CoolantLaser1") or 0) * 100, (Read("CoolantLaser2") or 0) * 100))
        table.insert(lines, ("Coolant: %d%%   Pumps: %s / %s"):format(Read("CoolantReserve") or 0,
            Read("IntakePump") == 1 and "in on" or Color("FF5050", "in off"), Read("OutletPump") == 1 and "out on" or Color("FF5050", "out off")))
        local problems = {}
        for _, p in ipairs({{"BrokenAntiLasers", "anti lasers"}, {"BrokenHeatLasers", "heat lasers"}, {"BrokenGens", "generators"}}) do
            local n = Read(p[1]) or 0
            if n > 0 then table.insert(problems, n .. " " .. p[2]) end
        end
        for _, p in ipairs({{"CoolantLeak", "coolant leak"}, {"ElectricBroken", "electric"}, {"RadiationLeak", "radiation"}, {"Meltdown", "MELTDOWN"}, {"Freezedown", "FREEZEDOWN"}}) do
            if Read(p[1]) == 1 then table.insert(problems, p[2]) end
        end
        if #problems > 0 then table.insert(lines, Color("FF5050", "Broken: " .. table.concat(problems, ", "))) end
        local status = Value("Status")
        if status then table.insert(lines, Color("BBBBBB", tostring(status))) end
        if settings.AutoOn then
            table.insert(lines, Color("C9A8FF", ("Auto stability: goal %d K ±%d"):format(settings.AutoGoal, settings.AutoDeviation)))
        end
        return table.concat(lines, "\n")
    end

    -- ESP: problems, fuel, ores ----------------------------------------------------------------------
    local marks = {}
    local function Unmark(key)
        local m = marks[key]
        if m then m.Box:Destroy() m.Bill:Destroy() marks[key] = nil end
    end
    local function Mark(key, adornee, text, color)
        local m = marks[key]
        if not m then
            local box = Instance.new("BoxHandleAdornment")
            box.AlwaysOnTop = true
            box.ZIndex = 2
            box.Transparency = 0.6
            box.Parent = gui
            local bill = Instance.new("BillboardGui")
            bill.AlwaysOnTop = true
            bill.Size = UDim2.fromOffset(160, 28)
            bill.StudsOffset = Vector3.new(0, 2.5, 0)
            bill.Parent = gui
            local t = Instance.new("TextLabel")
            t.BackgroundTransparency = 1
            t.Size = UDim2.fromScale(1, 1)
            t.Font = Enum.Font.GothamBold
            t.TextSize = 12
            t.TextStrokeTransparency = 0.3
            t.Parent = bill
            m = {Box = box, Bill = bill, Text = t}
            marks[key] = m
        end
        local part = adornee:IsA("BasePart") and adornee or (adornee:IsA("Model") and (adornee.PrimaryPart or adornee:FindFirstChildWhichIsA("BasePart", true)))
        m.Box.Adornee = part
        m.Box.Size = part and part.Size or Vector3.one
        m.Box.Color3 = color
        m.Bill.Adornee = part
        m.Text.Text = text
        m.Text.TextColor3 = color
    end

    local PROBLEM_WORDS = {"fix", "repair", "extinguish", "restore", "reset", "replace", "patch"}
    local function IsProblemPrompt(p)
        local text = (tostring(p.ActionText) .. " " .. tostring(p.ObjectText)):lower()
        for _, w in ipairs(PROBLEM_WORDS) do if text:find(w, 1, true) then return true end end
        return false
    end

    local function EspScan()
        local keep = {}
        local root = Root()
        local facility = Workspace:FindFirstChild("Facility")
        if not root then return end
        local function within(obj)
            local part = obj:IsA("BasePart") and obj or obj:FindFirstAncestorWhichIsA("BasePart") or (obj:IsA("Model") and obj.PrimaryPart)
            return part and (part.Position - root.Position).Magnitude <= settings.EspRange
        end
        if facility then
            for _, d in ipairs(facility:GetDescendants()) do
                if settings.EspProblems then
                    if d:IsA("ProximityPrompt") and d.Enabled and IsProblemPrompt(d) and within(d) then
                        keep[d] = true
                        Mark(d, d.Parent, d.ActionText .. " " .. d.ObjectText, Color3.fromRGB(255, 80, 80))
                    elseif (d:IsA("Fire") and d.Enabled) and within(d.Parent) then
                        keep[d] = true
                        Mark(d, d.Parent, "Fire", Color3.fromRGB(255, 140, 40))
                    end
                end
                if settings.EspFuel and d:IsA("Model") and (d.Name == "Canister" or d.Name:lower():find("fuel")) and within(d) then
                    keep[d] = true
                    Mark(d, d, "Fuel", Color3.fromRGB(255, 220, 60))
                end
            end
        end
        if settings.EspOres then
            for _, ore in ipairs(CollectionService:GetTagged("Ore")) do
                local hp = ore:GetAttribute("Health")
                if (not hp or hp > 0) and ore:IsDescendantOf(Workspace) and within(ore) then
                    keep[ore] = true
                    Mark(ore, ore, ore.Name .. (hp and (" (" .. hp .. ")") or ""), Color3.fromRGB(120, 230, 255))
                end
            end
        end
        for key in pairs(marks) do
            if not keep[key] then Unmark(key) end
        end
    end
    tab:Add(function() for k in pairs(marks) do Unmark(k) end end)

    -- Remote control ---------------------------------------------------------------------------------
    -- Every ClickDetector / ProximityPrompt in Workspace.Facility, by its path.
    local controls = {}   -- list of {Id, Name, Room, Object}
    local controlById = {}

    local function Describe(obj)
        local facility = Workspace:FindFirstChild("Facility")
        local parts = {}
        local node = obj.Parent
        while node and node ~= facility and node ~= Workspace do
            table.insert(parts, 1, node.Name)
            node = node.Parent
        end
        local id = table.concat(parts, ".") .. "." .. obj.ClassName .. "#" .. obj.Name
        local room = parts[2] and (parts[1] .. " / " .. parts[2]) or (parts[1] or "?")
        local label = obj:IsA("ProximityPrompt") and ((obj.ActionText ~= "" and obj.ActionText or "Prompt") .. (obj.ObjectText ~= "" and (" " .. obj.ObjectText) or ""))
            or (parts[#parts] or obj.Name)
        return id, room, label .. "  (" .. table.concat(parts, ".", math.max(1, #parts - 2)) .. ")"
    end

    local function ScanControls()
        table.clear(controls)
        table.clear(controlById)
        local facility = Workspace:FindFirstChild("Facility")
        if not facility then return end
        local dup = {}
        for _, d in ipairs(facility:GetDescendants()) do
            if d:IsA("ClickDetector") or d:IsA("ProximityPrompt") then
                local id, room, label = Describe(d)
                dup[id] = (dup[id] or 0) + 1
                if dup[id] > 1 then id = id .. "#" .. dup[id] label = label .. " #" .. dup[id] end
                local c = {Id = id, Room = room, Name = label, Object = d}
                table.insert(controls, c)
                controlById[id] = c
            end
        end
        table.sort(controls, function(a, b) if a.Room ~= b.Room then return a.Room < b.Room end return a.Name < b.Name end)
    end

    local function ControlPart(obj)
        local p = obj.Parent
        if p and p:IsA("Attachment") then return p.Parent end
        if p and p:IsA("BasePart") then return p end
        return p and p:FindFirstChildWhichIsA("BasePart", true)
    end

    local pressing = false
    local function Press(control)
        local obj = control and control.Object
        if not obj or not obj.Parent then
            if control then
                ScanControls()
                control = controlById[control.Id]
                obj = control and control.Object
            end
            if not obj then return false, "control not found" end
        end
        while pressing do task.wait() end
        pressing = true
        local ok, err = pcall(function()
            local root = Root()
            local part = ControlPart(obj)
            local back
            local range = obj:IsA("ClickDetector") and obj.MaxActivationDistance or obj.MaxActivationDistance
            if settings.TeleportToPress and root and part and (part.Position - root.Position).Magnitude > range - 2 then
                back = root.CFrame
                root.CFrame = CFrame.new(part.Position + Vector3.new(0, 3, 0))
                task.wait(0.2)
            end
            if obj:IsA("ClickDetector") then
                fireclickdetector(obj)
            else
                local hold = obj.HoldDuration
                obj.HoldDuration = 0
                fireproximityprompt(obj)
                obj.HoldDuration = hold
            end
            if back then
                task.wait(0.25)
                root.CFrame = back
            end
        end)
        pressing = false
        log(ok and "Event" or "Error", (ok and "Pressed " or "Couldn't press ") .. control.Name .. (ok and "" or (": " .. tostring(err))))
        return ok, err
    end

    -- Smart stability: situations ---------------------------------------------------------------------
    -- A situation: when ALL its conditions are true, press its control (then wait its cooldown).
    local OPS = {
        {">", "is above"}, {"<", "is below"}, {"=", "equals"}, {"~", "is not"},
    }
    local function Check(cond)
        local v = Read(cond.Var)
        local want = tonumber(cond.Value)
        if v == nil or want == nil then return false end
        if cond.Op == ">" then return v > want end
        if cond.Op == "<" then return v < want end
        if cond.Op == "=" then return math.abs(v - want) < 1e-6 end
        if cond.Op == "~" then return math.abs(v - want) >= 1e-6 end
        return false
    end

    local lastFired = {}
    local function RunSituations()
        for i, s in ipairs(settings.Situations) do
            if s.Enabled and s.Control and #s.Conditions > 0 then
                local all = true
                for _, c in ipairs(s.Conditions) do
                    if not c.Off and not Check(c) then all = false break end
                end
                if all and os.clock() - (lastFired[i] or 0) >= (s.Cooldown or 3) then
                    lastFired[i] = os.clock()
                    local control = controlById[s.Control]
                    if control then
                        log("Event", ("Situation \"%s\": pressing %s"):format(s.Name or ("#" .. i), control.Name))
                        task.spawn(Press, control)
                    end
                end
            end
        end
    end

    -- Auto smart stability -------------------------------------------------------------------------
    -- Needs to know which controls heat and which cool. Until a recording maps them, it uses the
    -- controls YOU tag as "heats the core" / "cools the core" on the Remote control page.
    if type(settings.Heaters) ~= "table" then settings.Heaters = {} end
    if type(settings.Coolers) ~= "table" then settings.Coolers = {} end
    local lastAuto = 0
    local function RunAuto()
        if os.clock() - lastAuto < 4 then return end
        local temp = Read("Temperature")
        if not temp then return end
        local goal, dev = settings.AutoGoal, settings.AutoDeviation
        local list
        if temp > goal + dev then list = settings.Coolers
        elseif temp < goal - dev then list = settings.Heaters end
        if not list or #list == 0 then return end
        lastAuto = os.clock()
        -- try the tagged controls in order; skip ones that are gone
        for _, id in ipairs(list) do
            local control = controlById[id]
            if control then
                log("Event", ("Auto stability: %d K (goal %d ±%d) → %s"):format(math.floor(temp), goal, dev, control.Name))
                task.spawn(Press, control)
                break
            end
        end
    end

    -- Loops ----------------------------------------------------------------------------------------
    task.spawn(function()
        ScanControls()
        local tick = 0
        while alive do
            task.wait(0.5)
            tick = tick + 1
            hud.Visible = settings.Hud
            if settings.Hud then pcall(function() hud.Text = HudText() end) end
            if tick % 2 == 0 then pcall(EspScan) end
            if tick % 20 == 0 then pcall(ScanControls) end
            if settings.SmartOn then pcall(RunSituations) end
            if settings.AutoOn then pcall(RunAuto) end
        end
    end)

    -- UI --------------------------------------------------------------------------------------------
    local mainPage = tab:AddTop("Main", "Main")
    local mainList = ui.ScrollPage(mainPage, "BHCMain")

    local hudSection = ui.Section(mainList, "Core HUD", 1, "BHC.Hud", true)
    ui.Toggle(hudSection, "Show the core HUD (bottom right)", settings, "Hud", 1, Save)

    local espSection = ui.Section(mainList, "ESP", 2, "BHC.Esp", true)
    ui.Toggle(espSection, "Problems (things to fix, fires)", settings, "EspProblems", 1, Save)
    ui.Toggle(espSection, "Fuel", settings, "EspFuel", 2, Save)
    ui.Toggle(espSection, "Ores", settings, "EspOres", 3, Save)
    ui.Slider(espSection, "Range (studs)", settings, "EspRange", 4, {Min = 50, Max = 2000, Step = 50}, Save)

    -- Remote control page
    local remotePage = tab:AddTop("Remote", "Remote control")
    local remoteList = ui.ScrollPage(remotePage, "BHCRemote")
    local remoteTop = ui.Section(remoteList, "Settings", 0, "BHC.RemoteSettings", true)
    ui.Toggle(remoteTop, "Teleport over to press it if it's too far (then come back)", settings, "TeleportToPress", 1, Save)
    ui.Label(remoteTop, "\"Heats\" / \"Cools\" tag a control for Auto smart stability.", 2, {Faded = true, Height = 30})
    local remoteSections = {}

    local function Tagged(list, id) return table.find(list, id) ~= nil end
    local function ToggleTag(list, id)
        local i = table.find(list, id)
        if i then table.remove(list, i) else table.insert(list, id) end
        Save()
    end

    local function DrawRemote()
        for _, s in ipairs(remoteSections) do pcall(function() s:Destroy() end) end
        table.clear(remoteSections)
        ScanControls()
        local byRoom, rooms = {}, {}
        for _, c in ipairs(controls) do
            if not byRoom[c.Room] then byRoom[c.Room] = {} table.insert(rooms, c.Room) end
            table.insert(byRoom[c.Room], c)
        end
        for r, room in ipairs(rooms) do
            local section = ui.Section(remoteList, room, r + 1, "BHC.Room." .. room, false)
            table.insert(remoteSections, section.Parent)
            for i, c in ipairs(byRoom[room]) do
                local row = Instance.new("Frame")
                row.BackgroundTransparency = 1
                row.Size = UDim2.new(1, 0, 0, 32)
                row.LayoutOrder = i
                row.Parent = section
                local press = ui.Button(row, c.Name, 0, function() task.spawn(Press, c) end)
                local function size(w, inst) pcall(function() local x = inst.GetInstance and inst:GetInstance() or inst x.Size = w end) end
                size(UDim2.new(1, -132, 1, 0), press)
                local heat, cool
                heat = ui.Button(row, Tagged(settings.Heaters, c.Id) and "Heats ✓" or "Heats", 1, function()
                    ToggleTag(settings.Heaters, c.Id)
                    pcall(function() heat:SetText(Tagged(settings.Heaters, c.Id) and "Heats ✓" or "Heats") end)
                end, 62)
                cool = ui.Button(row, Tagged(settings.Coolers, c.Id) and "Cools ✓" or "Cools", 2, function()
                    ToggleTag(settings.Coolers, c.Id)
                    pcall(function() cool:SetText(Tagged(settings.Coolers, c.Id) and "Cools ✓" or "Cools") end)
                end, 62)
                pcall(function()
                    local h = heat.GetInstance and heat:GetInstance() or heat
                    local k = cool.GetInstance and cool:GetInstance() or cool
                    h.AnchorPoint, k.AnchorPoint = Vector2.new(1, 0), Vector2.new(1, 0)
                    h.Position, k.Position = UDim2.new(1, -66, 0, 0), UDim2.new(1, 0, 0, 0)
                end)
            end
        end
    end
    ui.Button(remoteTop, "Refresh the list", 3, DrawRemote)
    task.defer(DrawRemote)

    -- Smart stability page
    local smartPage = tab:AddTop("Smart", "Smart stability")
    local smartList = ui.ScrollPage(smartPage, "BHCSmart")

    local autoSection = ui.Section(smartList, "Auto smart stability", 0, "BHC.Auto", true)
    ui.Toggle(autoSection, "Keep the temperature around the goal automatically", settings, "AutoOn", 1, Save)
    ui.Slider(autoSection, "Goal temperature (K)", settings, "AutoGoal", 2, {Min = 2000, Max = 150000, Step = 500, TypeMin = 0, TypeMax = 1000000}, Save)
    ui.Slider(autoSection, "Allowed deviation (± K)", settings, "AutoDeviation", 3, {Min = 50, Max = 20000, Step = 50}, Save)
    ui.Label(autoSection, "Uses the controls you tagged \"Heats\" / \"Cools\" on the Remote control page. It presses one every 4s while outside the range.", 4, {Faded = true, Height = 44})

    local sitTop = ui.Section(smartList, "Situations", 1, "BHC.SitTop", true)
    ui.Toggle(sitTop, "Run my situations", settings, "SmartOn", 1, Save)
    ui.Label(sitTop, "A situation presses one control whenever ALL its turned-on conditions are true.", 2, {Faded = true, Height = 30})
    local sitSections = {}
    local DrawSituations

    local function Dropdown(parent, options, value, order, onChanged, width)
        local d = GUI.CreateWidget("Dropdown", parent, {
            Name = "Dropdown", Options = options, Value = value, LayoutOrder = order,
            Size = width or UDim2.new(1, 0, 0, 32),
        })
        d.OnChanged:Connect(onChanged)
        return d
    end

    local function ControlOptions()
        local opts = {{Text = "(pick a control)", Value = ""}}
        for _, c in ipairs(controls) do table.insert(opts, {Text = c.Room .. ": " .. c.Name, Value = c.Id}) end
        return opts
    end
    local VAR_OPTIONS, OP_OPTIONS = {}, {}
    for _, v in ipairs(VARS) do table.insert(VAR_OPTIONS, {Text = v[2], Value = v[1]}) end
    for _, o in ipairs(OPS) do table.insert(OP_OPTIONS, {Text = o[2], Value = o[1]}) end

    DrawSituations = function()
        for _, s in ipairs(sitSections) do pcall(function() s:Destroy() end) end
        table.clear(sitSections)
        for i, s in ipairs(settings.Situations) do
            local section = ui.Section(smartList, s.Name ~= "" and s.Name or ("Situation " .. i), i + 1, "BHC.Sit." .. i, true)
            table.insert(sitSections, section.Parent)
            local name = GUI.CreateWidget("TextField", section, {Name = "Name", Text = s.Name or "", Placeholder = "Name", Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 1})
            name.OnChanged:Connect(function(t) s.Name = tostring(t or "") Save() end)
            ui.Toggle(section, "On", s, "Enabled", 2, Save)
            for ci, c in ipairs(s.Conditions) do
                local row = Instance.new("Frame")
                row.BackgroundTransparency = 1
                row.Size = UDim2.new(1, 0, 0, 34)
                row.LayoutOrder = 10 + ci
                row.Parent = section
                local use = GUI.CreateWidget("Switch", row, {Name = "Use", Value = not c.Off, Size = UDim2.fromOffset(44, 32)})
                use.OnChanged:Connect(function(v) c.Off = not v Save() end)
                local var = Dropdown(row, VAR_OPTIONS, c.Var, 0, function(v) c.Var = v Save() end, UDim2.new(0.42, -26, 1, 0))
                local op = Dropdown(row, OP_OPTIONS, c.Op, 0, function(v) c.Op = v Save() end, UDim2.new(0.24, 0, 1, 0))
                local val = GUI.CreateWidget("TextField", row, {Name = "Value", Text = tostring(c.Value or ""), Placeholder = "value", Size = UDim2.new(0.2, 0, 1, 0)})
                val.OnChanged:Connect(function(t) c.Value = tostring(t or "") Save() end)
                local del = ui.Button(row, "X", 0, function() table.remove(s.Conditions, ci) Save() DrawSituations() end, 30)
                pcall(function()
                    local d = del.GetInstance and del:GetInstance() or del
                    d.AnchorPoint = Vector2.new(1, 0)
                    d.Position = UDim2.new(1, 0, 0, 0)
                    var:GetInstance().Position = UDim2.new(0, 48, 0, 0)
                    op:GetInstance().Position = UDim2.new(0.42, 26, 0, 0)
                    val:GetInstance().Position = UDim2.new(0.66, 30, 0, 0)
                end)
            end
            ui.Button(section, "+ Add condition", 50, function()
                table.insert(s.Conditions, {Var = "Temperature", Op = ">", Value = "50000"})
                Save()
                DrawSituations()
            end)
            ui.Label(section, "Then press:", 51, {Faded = true})
            Dropdown(section, ControlOptions(), s.Control or "", 52, function(v) s.Control = v ~= "" and v or nil Save() end)
            ui.Slider(section, "Wait between presses (s)", s, "Cooldown", 53, {Min = 0.5, Max = 30, Step = 0.5}, Save)
            ui.Button(section, "Test: press it now", 54, function() local c = controlById[s.Control or ""] if c then task.spawn(Press, c) end end)
            ui.Button(section, "Delete this situation", 55, function() table.remove(settings.Situations, i) Save() DrawSituations() end)
        end
    end

    ui.Button(sitTop, "+ New situation", 3, function()
        table.insert(settings.Situations, {Name = "", Enabled = false, Conditions = {{Var = "Temperature", Op = ">", Value = "50000"}}, Cooldown = 3})
        Save()
        DrawSituations()
    end)
    task.defer(function()
        ScanControls()
        DrawSituations()
    end)
end
