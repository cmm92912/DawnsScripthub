-- Dawn's Scriptbase
-- Games/Flee The Facility/esp.lua
-- FTF > ESP: beast, players, computers, freeze pods, exits, vents (each its own
-- module, colors changeable and saved for FTF), plus notifications for
-- computer finished / exit opened / someone rescued.
--
-- What it reads (from the game dumps):
--   ReplicatedStorage.CurrentMap (ObjectValue)  -> the round's map
--   ReplicatedStorage.ComputersLeft (IntValue)
--   Player.TempPlayerStatsModule.IsBeast
--   Map: ComputerTable (Screen turns green when done), FreezePod
--        (PodTrigger.CapturedTorso), ExitDoor (Door swings open), vents:
--        models named "...Vent" (Vent, AirVent...); VentBlock parts if a map has none

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

local SCAN_INTERVAL = 0.5
local MAP_RESCAN_INTERVAL = 3

local DEFAULT_COLORS = {
    Beast = "FF2828",
    Players = "FFFFFF",
    Computers = "2F7DFF",
    ComputersDone = "2EE05A",
    Pods = "00F0FF",
    Exits = "FFE14D",
    ExitsOpen = "FF6EC7",
    Vents = "FF8C1A"
}

local COLOR_LABELS = {
    {"Beast", "Beast"},
    {"Players", "Players"},
    {"Computers", "Computers"},
    {"ComputersDone", "Finished computers"},
    {"Pods", "Freeze pods"},
    {"Exits", "Exits"},
    {"ExitsOpen", "Open exits"},
    {"Vents", "Vents"}
}

local TYPES = {
    {Id = "Beast", Name = "Beast"},
    {Id = "Players", Name = "Players"},
    {Id = "Computers", Name = "Computers"},
    {Id = "Pods", Name = "Freeze pods"},
    {Id = "Exits", Name = "Exits"},
    {Id = "Vents", Name = "Vents"}
}

local function FromHex(hex, fallback)
    local ok, color = pcall(Color3.fromHex, hex)

    return ok and color or Color3.fromHex(fallback)
end

-- Vent models are named "Vent", "AirVent", ... (case-sensitive, so "Event" doesn't count).
local function IsVentName(name)
    return name:match("Vent%d*$") ~= nil
end

-- Green screen = finished (FTF turns the screen green when it's hacked).
local function IsGreen(color)
    return color.G > 0.45 and color.G > color.R * 1.4 and color.G > color.B * 1.4
end

local function IsBeast(player)
    local stats = player:FindFirstChild("TempPlayerStatsModule")
    local value = stats and stats:FindFirstChild("IsBeast")

    if value then
        return value.Value == true
    end

    -- Fallback: the beast carries BeastPowers.
    return player.Character ~= nil and player.Character:FindFirstChild("BeastPowers") ~= nil
end

return function(tab)
    local GUI = tab.GUI
    local Dawn = tab.Dawn
    local ui = Dawn.UI
    local style = tab.Style

    local settings = Dawn.GameConfig.Section("FTF")

    if type(settings.Colors) ~= "table" then settings.Colors = {} end
    if type(settings.Notify) ~= "table" then settings.Notify = {} end

    for _, key in ipairs({"ComputerDone", "ExitOpened", "Rescued"}) do
        if settings.Notify[key] == nil then
            settings.Notify[key] = true
        end
    end

    local function Color(key)
        return FromHex(settings.Colors[key] or DEFAULT_COLORS[key], DEFAULT_COLORS[key])
    end

    local on = {}

    -- Drawing --------------------------------------------------------------------

    local folder = nil
    local marks = {}          -- object -> {Kind, Adornment}
    local mapObjects = {Computers = {}, Pods = {}, Exits = {}, Vents = {}}
    local currentMap = nil
    local lastMapScan = 0
    local exitStart = {}      -- exit model -> door position when first seen
    local exitOpen = {}

    local function Folder()
        if not folder or not folder.Parent then
            folder = Instance.new("ScreenGui")
            folder.Name = "DawnsFTF"
            folder.ResetOnSpawn = false
            folder.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end

        return folder
    end

    local function Unmark(object)
        local mark = marks[object]

        if mark then
            marks[object] = nil
            pcall(function() mark.Adornment:Destroy() end)
        end
    end

    local function UnmarkKind(kind)
        for object, mark in pairs(marks) do
            if mark.Kind == kind then
                Unmark(object)
            end
        end
    end

    -- Highlight for models/characters (shows through walls).
    local function Highlight(object, kind, color)
        local mark = marks[object]

        if not mark then
            local highlight = Instance.new("Highlight")

            highlight.Name = kind
            highlight.Adornee = object
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.FillTransparency = 0.6
            highlight.OutlineTransparency = 0
            highlight.Parent = Folder()

            mark = {Kind = kind, Adornment = highlight}
            marks[object] = mark
        end

        mark.Adornment.FillColor = color
        mark.Adornment.OutlineColor = color
    end

    -- Vents use boxes instead: Roblox only draws ~31 highlights at once, and
    -- maps can have a lot of vents.
    local function Box(object, kind, color)
        local mark = marks[object]

        if not mark then
            local ok, cframe, size = pcall(function()
                if object:IsA("BasePart") then
                    return object.CFrame, object.Size
                end

                return object:GetBoundingBox()
            end)

            if not ok then
                return
            end

            local root = object:IsA("BasePart") and object or object:FindFirstChildWhichIsA("BasePart", true)

            if not root then
                return
            end

            local box = Instance.new("BoxHandleAdornment")

            box.Name = kind
            box.Adornee = root
            box.AlwaysOnTop = true
            box.ZIndex = 5
            box.Transparency = 0.55
            box.Size = size
            box.CFrame = root.CFrame:ToObjectSpace(cframe)
            box.Parent = Folder()

            mark = {Kind = kind, Adornment = box}
            marks[object] = mark
        end

        mark.Adornment.Color3 = color
    end

    -- newMap: forget each exit's closed position (only when the map changes;
    -- the periodic rescan keeps it, or open doors would look closed again).
    local function ScanMap(map, newMap)
        for _, list in pairs(mapObjects) do
            table.clear(list)
        end

        if newMap then
            table.clear(exitStart)
            table.clear(exitOpen)
        end

        if not map then
            return
        end

        local ventBlocks = {}

        local function InsideVent(object)
            local parent = object.Parent

            while parent and parent ~= map do
                if parent:IsA("Model") and IsVentName(parent.Name) then
                    return true
                end

                parent = parent.Parent
            end

            return false
        end

        for _, object in ipairs(map:GetDescendants()) do
            if object:IsA("Model") then
                if object.Name == "ComputerTable" then
                    table.insert(mapObjects.Computers, object)
                elseif object.Name == "FreezePod" then
                    table.insert(mapObjects.Pods, object)
                elseif object.Name == "ExitDoor" then
                    table.insert(mapObjects.Exits, object)
                elseif IsVentName(object.Name) and not InsideVent(object) then
                    table.insert(mapObjects.Vents, object)
                end
            elseif object.Name == "VentBlock" and object:IsA("BasePart") then
                table.insert(ventBlocks, object)
            end
        end

        -- Maps without vent models: mark their VentBlock parts instead.
        if #mapObjects.Vents == 0 then
            for _, block in ipairs(ventBlocks) do
                table.insert(mapObjects.Vents, block)
            end
        end
    end

    local function ComputerDone(computer)
        local screen = computer:FindFirstChild("Screen")

        return screen ~= nil and screen:IsA("BasePart") and IsGreen(screen.Color)
    end

    -- The door swings or slides when someone opens it.
    local function DoorPart(exit)
        local door = exit:FindFirstChild("Door")

        return door and (door:FindFirstChild("Hinge") or door:FindFirstChildWhichIsA("BasePart", true)) or nil
    end

    local function ExitIsOpen(exit)
        local part = DoorPart(exit)

        if not part then
            return false
        end

        local start = exitStart[exit]

        if not start then
            exitStart[exit] = {Position = part.Position, Look = part.CFrame.LookVector}
            return false
        end

        local moved = (part.Position - start.Position).Magnitude > 1
        local turned = part.CFrame.LookVector:Dot(start.Look) < 0.95

        return moved or turned
    end

    -- Notifications ----------------------------------------------------------------

    -- FTF's notifications have their own position (saved for FTF).
    if type(settings.NotifyPosition) ~= "table" then settings.NotifyPosition = {} end

    local notifier = Dawn.Fetch("Universal/notifier.lua")(Dawn, {
        Name = "FTF",
        Settings = settings.NotifyPosition,
        Save = function() Dawn.GameConfig.Save() end
    })

    local function Notify(title, text)
        Dawn.Log("Event", "FTF: " .. title .. (text ~= "" and (" - " .. text) or ""))
        notifier.Notify(title, text)
    end

    local lastComputersLeft = nil
    local podOccupant = {}

    local function CheckEvents()
        if not on.Notifications then
            return
        end

        -- Computer finished
        local left = ReplicatedStorage:FindFirstChild("ComputersLeft")

        if left then
            if lastComputersLeft and left.Value < lastComputersLeft and left.Value >= 0 and settings.Notify.ComputerDone then
                Notify("Computer finished", left.Value .. " left")
            end

            lastComputersLeft = left.Value
        end

        -- Exit opened
        for _, exit in ipairs(mapObjects.Exits) do
            local open = ExitIsOpen(exit)

            if open and not exitOpen[exit] and settings.Notify.ExitOpened then
                Notify("Exit opened", "")
            end

            exitOpen[exit] = open
        end

        -- Rescued: someone was in a pod, and now the pod is empty
        for _, pod in ipairs(mapObjects.Pods) do
            local trigger = pod:FindFirstChild("PodTrigger")
            local captured = trigger and trigger:FindFirstChild("CapturedTorso")
            local occupant = captured and captured.Value or nil
            local name = nil

            if typeof(occupant) == "Instance" and occupant.Parent then
                name = occupant.Parent.Name
            end
            local previous = podOccupant[pod]

            if previous and not name and settings.Notify.Rescued then
                Notify("Rescued", previous .. " is out of the freeze pod")
            end

            podOccupant[pod] = name
        end
    end

    -- Main loop --------------------------------------------------------------------

    local function Update()
        local mapValue = ReplicatedStorage:FindFirstChild("CurrentMap")
        local map = mapValue and mapValue.Value or nil

        if map ~= currentMap or os.clock() - lastMapScan > MAP_RESCAN_INTERVAL then
            if map ~= currentMap then
                lastComputersLeft = nil
                table.clear(podOccupant)
            end

            local newMap = map ~= currentMap

            currentMap = map
            lastMapScan = os.clock()
            ScanMap(map, newMap)
        end

        local seen = {}

        -- Players and beast
        if on.Beast or on.Players then
            for _, player in ipairs(Players:GetPlayers()) do
                local character = player.Character

                if player ~= LocalPlayer and character then
                    local beast = IsBeast(player)
                    local kind = beast and "Beast" or "Players"

                    if on[kind] then
                        local mark = marks[character]

                        if mark and mark.Kind ~= kind then
                            Unmark(character)
                        end

                        Highlight(character, kind, Color(kind))
                        seen[character] = true
                    end
                end
            end
        end

        if on.Computers then
            for _, computer in ipairs(mapObjects.Computers) do
                Highlight(computer, "Computers", Color(ComputerDone(computer) and "ComputersDone" or "Computers"))
                seen[computer] = true
            end
        end

        if on.Pods then
            for _, pod in ipairs(mapObjects.Pods) do
                Highlight(pod, "Pods", Color("Pods"))
                seen[pod] = true
            end
        end

        if on.Exits then
            for _, exit in ipairs(mapObjects.Exits) do
                Highlight(exit, "Exits", Color(ExitIsOpen(exit) and "ExitsOpen" or "Exits"))
                seen[exit] = true
            end
        end

        if on.Vents then
            for _, vent in ipairs(mapObjects.Vents) do
                Box(vent, "Vents", Color("Vents"))
                seen[vent] = true
            end
        end

        for object in pairs(marks) do
            if not seen[object] or not object.Parent then
                Unmark(object)
            end
        end

        CheckEvents()
    end

    local running = false

    local function AnyOn()
        for _, value in pairs(on) do
            if value then
                return true
            end
        end

        return false
    end

    local function StartLoop()
        if running then
            return
        end

        running = true

        task.spawn(function()
            while running do
                local ok, err = pcall(Update)

                if not ok then
                    Dawn.Log("Warning", "FTF ESP: " .. tostring(err))
                end

                task.wait(SCAN_INTERVAL)
            end
        end)
    end

    local function StopLoop()
        running = false

        for object in pairs(marks) do
            Unmark(object)
        end

        if folder then
            folder:Destroy()
            folder = nil
        end
    end

    local function SetOn(id, value)
        on[id] = value

        if value then
            StartLoop()
            task.spawn(function() pcall(Update) end)
        else
            if id ~= "Notifications" then
                UnmarkKind(id)
            end

            if not AnyOn() then
                StopLoop()
            end
        end
    end

    tab:Add(function()
        table.clear(on)
        StopLoop()
        notifier.Destroy()
    end)

    -- Modules ------------------------------------------------------------------

    for _, info in ipairs(TYPES) do
        tab:AddModule({
            Id = "ESP." .. info.Id,
            Name = "ESP: " .. info.Name,
            OnEnable = function() SetOn(info.Id, true) end,
            OnDisable = function() SetOn(info.Id, false) end
        })
    end

    tab:AddModule({
        Id = "Notifications",
        Name = "Notifications",
        OnEnable = function()
            lastComputersLeft = nil
            table.clear(podOccupant)
            SetOn("Notifications", true)
        end,
        OnDisable = function() SetOn("Notifications", false) end
    })

    -- Page -----------------------------------------------------------------------

    local page = tab:AddTop("ESP", "ESP")
    local list = ui.ScrollPage(page, "FTFESPList")

    local espSection = ui.Section(list, "ESP", 1, "FTF.ESP", true)
    local colorSection = ui.Section(list, "Colors (saved for FTF)", 2, "FTF.Colors", false)
    local notifySection = ui.Section(list, "Notifications", 3, "FTF.Notifications", true)

    for index, info in ipairs(TYPES) do
        tab:CreateModuleRow("ESP." .. info.Id, espSection, {Text = info.Name, LayoutOrder = index})
    end

    ui.Label(espSection, "Works alongside Universal ESP. If you use Universal chams too, players get both outlines.",
        #TYPES + 1, {Faded = true, Height = 34})

    for index, entry in ipairs(COLOR_LABELS) do
        local key, text = entry[1], entry[2]

        local picker = GUI.CreateWidget("ColorPicker", colorSection, {
            Name = "Color_" .. key,
            Text = text,
            Value = Color(key),
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = index
        })

        picker.OnChanged:Connect(function(color)
            settings.Colors[key] = color:ToHex()
            Dawn.GameConfig.Save()
        end)
    end

    ui.Button(colorSection, "Reset colors", #COLOR_LABELS + 1, function()
        table.clear(settings.Colors)
        Dawn.GameConfig.Save()
        Dawn.Log("Event", "FTF colors reset (re-run or reload the FTF tab to see the pickers update)")
    end, 140)

    tab:CreateModuleRow("Notifications", notifySection, {Text = "Notifications", LayoutOrder = 1})

    local function SaveGame()
        Dawn.GameConfig.Save()
    end

    ui.Toggle(notifySection, "Computer finished", settings.Notify, "ComputerDone", 2, SaveGame)
    ui.Toggle(notifySection, "Exit opened", settings.Notify, "ExitOpened", 3, SaveGame)
    ui.Toggle(notifySection, "Someone rescued", settings.Notify, "Rescued", 4, SaveGame)

    notifier.BuildSettings(notifySection, 5)

    return {
        Update = Update,
        IsBeast = IsBeast
    }
end
