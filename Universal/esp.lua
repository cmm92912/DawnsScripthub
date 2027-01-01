-- Dawn's Scriptbase
-- Universal/esp.lua
-- Universal > ESP. Three collapsible sections:
--   ESP: seven player types, each its own module (switch, keybind, Toggle/Hold):
--     Chams, Skeleton, Box, Name, Distance, Health, Tracers.
--   ESP settings.
--   Part ESP: Teleport, Ghost (walk-through), Barrier (invisible walls), Killbrick,
--     drawn with our own adornments (no Highlight limit).
--
-- Saved in Settings.json (all games): team check, NPCs, show yourself,
-- distance limit, per-type colors.
-- Saved per game (Games/<GameId>.json): chams team colors / single color.
--
-- Drawing uses its own ScreenGui ("DawnsESP") plus Highlights for chams. It's
-- only created while at least one type is on, and removed when all are off.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Teams = game:GetService("Teams")

local LocalPlayer = Players.LocalPlayer

local RIGHT_GAP = 36
local POPUP_ROOM = 260      -- empty space under the list so color pickers can open
local NPC_SCAN_INTERVAL = 1
local LINE_THICKNESS = 1.5

local TYPES = {
    {Id = "Chams", Name = "Chams"},
    {Id = "Skeleton", Name = "Skeleton"},
    {Id = "Box", Name = "Box"},
    {Id = "Name", Name = "Name"},
    {Id = "Distance", Name = "Distance"},
    {Id = "Health", Name = "Health"},
    {Id = "Tracers", Name = "Tracers"}
}

-- Types that get their own color picker (chams use team colors / one color,
-- health goes green to red).
local COLORED = {"Skeleton", "Box", "Name", "Distance", "Tracers"}

local DEFAULT_COLORS = {
    Skeleton = "FFFFFF",
    Box = "FFFFFF",
    Name = "FFFFFF",
    Distance = "C8C8D2",
    Tracers = "FFFFFF",
    Chams = "FF5A5A"
}

local R15_BONES = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"}
}

local R6_BONES = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"}
}

local function ToHex(color)
    return color:ToHex()
end

local function FromHex(hex, fallback)
    local ok, color = pcall(Color3.fromHex, hex)

    return ok and color or Color3.fromHex(fallback)
end

return function(GUI, GuiData, page, Options)
    local modules = Options.Modules
    local style = Options.Style
    local log = Options.Log or function() end
    local addCleanup = Options.AddCleanup

    -- Settings for every game
    local settings = Options.Config.Section("ESP")

    if settings.TeamCheck == nil then settings.TeamCheck = true end
    if settings.IncludeNPCs == nil then settings.IncludeNPCs = false end
    if settings.ShowSelf == nil then settings.ShowSelf = false end
    if settings.LimitDistance == nil then settings.LimitDistance = false end
    if type(settings.MaxDistance) ~= "number" then settings.MaxDistance = 1000 end
    if type(settings.Colors) ~= "table" then settings.Colors = {} end
    if settings.Expanded == nil then settings.Expanded = false end
    if settings.ChamsMethod ~= "Highlight" then settings.ChamsMethod = "Dawn" end

    -- Dawn chams: unlimited Highlight look-alikes (Universal/chams.lua).
    local DawnChams = Options.Chams

    -- Settings for this game only
    local gameSettings = Options.GameConfig.Section("ESP")

    if gameSettings.ChamsMode ~= "Single" then gameSettings.ChamsMode = "Team" end
    if type(gameSettings.SingleColor) ~= "string" then gameSettings.SingleColor = DEFAULT_COLORS.Chams end
    if type(gameSettings.TeamColors) ~= "table" then gameSettings.TeamColors = {} end

    local function SaveSettings()
        Options.Config.Save()
    end

    local function SaveGameSettings()
        Options.GameConfig.Save()
    end

    local function TypeColor(typeId)
        return FromHex(settings.Colors[typeId] or DEFAULT_COLORS[typeId], DEFAULT_COLORS[typeId])
    end

    -- Drawing

    local enabled = {}
    local espGui = nil
    local highlightFolder = nil
    local renderConnection = nil
    local targets = {}
    local npcModels = {}
    local lastNpcScan = 0

    local function AnyEnabled()
        for _, on in pairs(enabled) do
            if on then
                return true
            end
        end

        return false
    end

    local function NewFrame(name, parent)
        local frame = Instance.new("Frame")

        frame.Name = name
        frame.BorderSizePixel = 0
        frame.BackgroundTransparency = 1
        frame.Visible = false
        frame.Parent = parent

        return frame
    end

    local function NewLine(parent)
        local line = NewFrame("Line", parent)

        line.AnchorPoint = Vector2.new(0.5, 0.5)
        line.BackgroundTransparency = 0

        return line
    end

    local function PlaceLine(line, from, to, color)
        local delta = to - from
        local length = delta.Magnitude

        line.Position = UDim2.fromOffset((from.X + to.X) / 2, (from.Y + to.Y) / 2)
        line.Size = UDim2.fromOffset(length, LINE_THICKNESS)
        line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
        line.BackgroundColor3 = color
        line.Visible = true
    end

    local function NewText(parent, name)
        local label = Instance.new("TextLabel")

        label.Name = name
        label.BackgroundTransparency = 1
        label.AnchorPoint = Vector2.new(0.5, 1)
        label.Size = UDim2.fromOffset(220, 14)
        label.Font = Enum.Font.GothamMedium
        label.TextSize = 13
        label.TextStrokeTransparency = 0.4
        label.Visible = false
        label.Parent = parent

        return label
    end

    -- Builds (once) the objects one type needs for one target.
    local function GetObjects(target, typeId)
        local objects = target.Objects[typeId]

        if objects then
            return objects
        end

        objects = {}

        if typeId == "Chams" then
            local highlight = (settings.ChamsMethod == "Dawn" and DawnChams) and DawnChams.new() or Instance.new("Highlight")

            highlight.Name = target.Model.Name
            highlight.Adornee = target.Model
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.FillTransparency = 0.5
            highlight.OutlineTransparency = 0
            highlight.Enabled = false
            highlight.Parent = highlightFolder

            objects.Highlight = highlight

        elseif typeId == "Box" then
            local box = NewFrame("Box", target.Container)
            local stroke = Instance.new("UIStroke")

            stroke.Thickness = LINE_THICKNESS
            stroke.Parent = box

            objects.Box = box
            objects.Stroke = stroke

        elseif typeId == "Name" then
            objects.Label = NewText(target.Container, "Name")

        elseif typeId == "Distance" then
            local label = NewText(target.Container, "Distance")

            label.AnchorPoint = Vector2.new(0.5, 0)
            objects.Label = label

        elseif typeId == "Health" then
            local back = NewFrame("HealthBack", target.Container)

            back.BackgroundColor3 = Color3.new(0, 0, 0)
            back.BackgroundTransparency = 0.4

            local fill = NewFrame("HealthFill", back)

            fill.AnchorPoint = Vector2.new(0, 1)
            fill.BackgroundTransparency = 0
            fill.Visible = true

            objects.Back = back
            objects.Fill = fill

        elseif typeId == "Tracers" then
            objects.Line = NewLine(target.Container)

        elseif typeId == "Skeleton" then
            objects.Lines = {}

            for index = 1, #R15_BONES do
                objects.Lines[index] = NewLine(target.Container)
            end
        end

        target.Objects[typeId] = objects

        return objects
    end

    local function DestroyObjects(target, typeId)
        local objects = target.Objects[typeId]

        if not objects then
            return
        end

        target.Objects[typeId] = nil

        if objects.Highlight then objects.Highlight:Destroy() end
        if objects.Box then objects.Box:Destroy() end
        if objects.Label then objects.Label:Destroy() end
        if objects.Back then objects.Back:Destroy() end
        if objects.Line then objects.Line:Destroy() end

        if objects.Lines then
            for _, line in ipairs(objects.Lines) do
                line:Destroy()
            end
        end
    end

    local function HideTarget(target)
        target.Container.Visible = false

        local chams = target.Objects.Chams

        if chams then
            chams.Highlight.Enabled = false
        end
    end

    local function RemoveTarget(model)
        local target = targets[model]

        if not target then
            return
        end

        targets[model] = nil

        for typeId in pairs(target.Objects) do
            DestroyObjects(target, typeId)
        end

        target.Container:Destroy()
    end

    local function GetTarget(model, player)
        local target = targets[model]

        if not target then
            -- One full-screen frame per target, so hiding a target is one property.
            local container = NewFrame(model.Name, espGui)
            container.Size = UDim2.fromScale(1, 1)

            target = {
                Model = model,
                Player = player,
                Container = container,
                Objects = {}
            }

            targets[model] = target
        end

        target.Player = player

        return target
    end

    local function ChamsColor(target)
        local player = target.Player

        if gameSettings.ChamsMode == "Team" and player and player.Team then
            local custom = gameSettings.TeamColors[player.Team.Name]

            if custom then
                return FromHex(custom, DEFAULT_COLORS.Chams)
            end

            return player.Team.TeamColor.Color
        end

        return FromHex(gameSettings.SingleColor, DEFAULT_COLORS.Chams)
    end

    local function ScanNpcs()
        table.clear(npcModels)

        for _, object in ipairs(Workspace:GetDescendants()) do
            if object:IsA("Humanoid") then
                local model = object.Parent

                if model and model:IsA("Model") and not Players:GetPlayerFromCharacter(model) then
                    table.insert(npcModels, model)
                end
            end
        end
    end

    -- Everything that should get ESP right now: {model, player or nil}.
    local function Collect()
        local list = {}
        local localTeam = LocalPlayer and LocalPlayer.Team

        for _, player in ipairs(Players:GetPlayers()) do
            local character = player.Character

            if character then
                local isSelf = player == LocalPlayer
                local teammate = settings.TeamCheck and not isSelf
                    and localTeam ~= nil and player.Team == localTeam

                if (not isSelf or settings.ShowSelf) and not teammate then
                    table.insert(list, {character, player})
                end
            end
        end

        if settings.IncludeNPCs then
            if os.clock() - lastNpcScan >= NPC_SCAN_INTERVAL then
                lastNpcScan = os.clock()
                ScanNpcs()
            end

            for _, model in ipairs(npcModels) do
                if model.Parent then
                    table.insert(list, {model, nil})
                end
            end
        end

        return list
    end

    local function UpdateTarget(target, camera, viewport)
        local model = target.Model
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        -- humanoid.RootPart is the real root whatever it's named, so custom rigs (SCPs, big
        -- monsters) with a non-standard root part still show instead of vanishing.
        local root = model:FindFirstChild("HumanoidRootPart") or (humanoid and humanoid.RootPart)
            or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")

        if not humanoid or not root or humanoid.Health <= 0 then
            HideTarget(target)
            return
        end

        local cameraPosition = camera.CFrame.Position
        local distance = (cameraPosition - root.Position).Magnitude

        if settings.LimitDistance and distance > settings.MaxDistance then
            HideTarget(target)
            return
        end

        -- Chams don't need screen positions.
        if enabled.Chams then
            local highlight = GetObjects(target, "Chams").Highlight
            local color = ChamsColor(target)

            highlight.FillColor = color
            highlight.OutlineColor = color
            highlight.Enabled = true
        end

        local top, topOnScreen = camera:WorldToViewportPoint(root.Position + Vector3.new(0, 3, 0))
        local bottom = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3.5, 0))

        -- Behind the camera: nothing 2D to draw.
        if top.Z <= 0 or bottom.Z <= 0 then
            target.Container.Visible = false
            return
        end

        target.Container.Visible = true

        local height = math.abs(bottom.Y - top.Y)
        local width = height * 0.55
        local centerX = (top.X + bottom.X) / 2
        local left = centerX - width / 2

        if enabled.Box then
            local objects = GetObjects(target, "Box")

            objects.Box.Position = UDim2.fromOffset(left, top.Y)
            objects.Box.Size = UDim2.fromOffset(width, height)
            objects.Stroke.Color = TypeColor("Box")
            objects.Box.Visible = true
        end

        if enabled.Name then
            local label = GetObjects(target, "Name").Label

            label.Text = target.Player and target.Player.DisplayName or model.Name
            label.TextColor3 = TypeColor("Name")
            label.Position = UDim2.fromOffset(centerX, top.Y - 2)
            label.Visible = true
        end

        if enabled.Distance then
            local label = GetObjects(target, "Distance").Label

            label.Text = math.floor(distance + 0.5) .. " studs"
            label.TextColor3 = TypeColor("Distance")
            label.Position = UDim2.fromOffset(centerX, bottom.Y + 2)
            label.Visible = true
        end

        if enabled.Health then
            local objects = GetObjects(target, "Health")
            local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)

            objects.Back.Position = UDim2.fromOffset(left - 6, top.Y)
            objects.Back.Size = UDim2.fromOffset(3, height)
            objects.Back.Visible = true

            objects.Fill.Position = UDim2.fromScale(0, 1)
            objects.Fill.Size = UDim2.fromScale(1, ratio)
            objects.Fill.BackgroundColor3 = Color3.fromRGB(235, 70, 70):Lerp(Color3.fromRGB(80, 220, 100), ratio)
        end

        if enabled.Tracers then
            PlaceLine(
                GetObjects(target, "Tracers").Line,
                Vector2.new(viewport.X / 2, viewport.Y),
                Vector2.new(centerX, bottom.Y),
                TypeColor("Tracers")
            )
        end

        if enabled.Skeleton then
            local lines = GetObjects(target, "Skeleton").Lines
            local bones = model:FindFirstChild("UpperTorso") and R15_BONES or R6_BONES
            local color = TypeColor("Skeleton")

            for index, line in ipairs(lines) do
                local bone = bones[index]
                local drawn = false

                if bone then
                    local a = model:FindFirstChild(bone[1])
                    local b = model:FindFirstChild(bone[2])

                    if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
                        local pa = camera:WorldToViewportPoint(a.Position)
                        local pb = camera:WorldToViewportPoint(b.Position)

                        if pa.Z > 0 and pb.Z > 0 then
                            PlaceLine(line, Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y), color)
                            drawn = true
                        end
                    end
                end

                if not drawn then
                    line.Visible = false
                end
            end
        end
    end

    local function Render()
        local camera = Workspace.CurrentCamera

        if not camera or not espGui then
            return
        end

        local viewport = camera.ViewportSize
        local seen = {}

        local okCollect, list = pcall(Collect)
        if okCollect and type(list) == "table" then
            for _, item in ipairs(list) do
                local model, player = item[1], item[2]
                local okT, target = pcall(GetTarget, model, player)
                if okT and target then
                    seen[model] = true

                    local ok, err = pcall(UpdateTarget, target, camera, viewport)

                    if not ok then
                        pcall(HideTarget, target)

                        if not target.Warned then
                            target.Warned = true
                            log("Warning", "ESP couldn't draw " .. model.Name .. ": " .. tostring(err))
                        end
                    end
                end
            end
        end

        for model, target in pairs(targets) do
            if not seen[model] then
                if model.Parent == nil then
                    pcall(RemoveTarget, model)
                else
                    pcall(HideTarget, target)
                end
            end
        end
    end

    local function Start()
        if renderConnection then
            return
        end

        espGui = Instance.new("ScreenGui")
        espGui.Name = "DawnsESP"
        espGui.ResetOnSpawn = false
        espGui.IgnoreGuiInset = true
        espGui.DisplayOrder = -1
        espGui.Parent = Options.ScreenParent

        highlightFolder = Instance.new("Folder")
        highlightFolder.Name = "Chams"
        highlightFolder.Parent = espGui

        renderConnection = RunService.RenderStepped:Connect(Render)
    end

    local function Stop()
        if renderConnection then
            renderConnection:Disconnect()
            renderConnection = nil
        end

        for model in pairs(targets) do
            RemoveTarget(model)
        end

        table.clear(npcModels)
        lastNpcScan = 0

        if espGui then
            espGui:Destroy()
            espGui = nil
            highlightFolder = nil
        end
    end

    local function SetType(typeId, on)
        enabled[typeId] = on

        if on then
            Start()
        else
            for _, target in pairs(targets) do
                DestroyObjects(target, typeId)
            end

            if not AnyEnabled() then
                Stop()
            end
        end
    end

    -- Stop drawing if the menu is destroyed (modules are switched off first,
    -- this is just a safety net).
    addCleanup(Stop)

    -- Modules

    for _, info in ipairs(TYPES) do
        modules.Add({
            Id = "ESP." .. info.Id,
            Name = "ESP: " .. info.Name,
            Group = "Universal",

            OnEnable = function()
                SetType(info.Id, true)
            end,

            OnDisable = function()
                SetType(info.Id, false)
            end
        })
    end

    -- Part ESP ------------------------------------------------------------------------------
    -- Finds parts by what they do, not by who they are:
    --   Teleport:  parts with a touch handler whose name/parent suggests teleporting
    --              (teleport, tp, portal, warp, destination...), or that carry a Destination/Target value.
    --   Ghost:     visible parts you can walk through (CanCollide off, not see-through).
    --   Barrier:   invisible parts that still block you (CanCollide on, fully see-through).
    --   Killbrick: parts with a touch handler named like kill/lava/death/acid/damage.
    -- Drawn with our own adornments (outline boxes or filled boxes), which have no limit,
    -- instead of Highlights (Roblox caps those at ~31). Chams stay available as an option.

    local PART_TYPES = {
        {Id = "Teleport", Name = "Teleport ESP", Color = "33D6FF"},
        {Id = "Ghost", Name = "Ghost ESP (walk-through)", Color = "C58CFF"},
        {Id = "Barrier", Name = "Barrier ESP (invisible walls)", Color = "FFFFFF"},
        {Id = "Kill", Name = "Killbrick ESP", Color = "FF3B3B"},
    }

    local TELEPORT_WORDS = {"teleport", "tele", "tp", "portal", "warp", "destination", "goto", "travel"}
    local KILL_WORDS = {"kill", "lava", "death", "deadly", "acid", "damage", "hurt", "die", "spike", "laser", "poison", "void"}
    local TELEPORT_VALUES = {"Destination", "Target", "TeleportTo", "TeleportPart", "Teleport", "Location", "Goal"}

    local partSettings = settings.Parts
    if type(partSettings) ~= "table" then partSettings = {} settings.Parts = partSettings end
    if partSettings.Draw ~= "Fill" and partSettings.Draw ~= "Chams" then partSettings.Draw = "Outline" end
    if type(partSettings.Range) ~= "number" then partSettings.Range = 400 end
    if type(partSettings.MaxPer) ~= "number" then partSettings.MaxPer = 150 end
    if partSettings.Labels == nil then partSettings.Labels = false end
    if type(partSettings.Colors) ~= "table" then partSettings.Colors = {} end

    local function PartColor(info)
        return FromHex(partSettings.Colors[info.Id] or info.Color, info.Color)
    end

    local function NameHas(name, words)
        name = string.lower(name)
        for _, w in ipairs(words) do
            if w == "tp" or w == "die" then
                -- short words: only as their own word (tp, tp1, TP_Part), not inside others
                if name == w or name:match("^" .. w .. "[%d_%s%-]") or name:match("[%s_%-]" .. w .. "$")
                    or name:match("[%s_%-]" .. w .. "[%d_%s%-]") then return true end
            elseif string.find(name, w, 1, true) then
                return true
            end
        end
        return false
    end

    local function InCharacter(part)
        local model = part:FindFirstAncestorOfClass("Model")
        while model do
            if model:FindFirstChildOfClass("Humanoid") then return true end
            model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model")
        end
        return part:FindFirstAncestorOfClass("Accessory") ~= nil or part:FindFirstAncestorOfClass("Tool") ~= nil
    end

    local function Touchy(part)
        return part:FindFirstChildOfClass("TouchTransmitter") ~= nil
    end

    -- Returns the set of type ids a part belongs to (or nil).
    local function Classify(part)
        if not part:IsA("BasePart") or part:IsA("Terrain") then return nil end
        if part:IsDescendantOf(Workspace.CurrentCamera) or InCharacter(part) then return nil end

        local result
        local parentName = part.Parent and part.Parent.Name or ""
        local touchy = Touchy(part)

        local hasTpValue = false
        for _, n in ipairs(TELEPORT_VALUES) do
            local v = part:FindFirstChild(n)
            if v and (v:IsA("ObjectValue") or v:IsA("CFrameValue") or v:IsA("Vector3Value")) then hasTpValue = true break end
        end
        if hasTpValue or (touchy and (NameHas(part.Name, TELEPORT_WORDS) or NameHas(parentName, TELEPORT_WORDS))) then
            result = result or {}
            result.Teleport = true
        end

        if (touchy or part.Name:lower():find("kill")) and (NameHas(part.Name, KILL_WORDS) or (touchy and NameHas(parentName, KILL_WORDS))) then
            result = result or {}
            result.Kill = true
        end

        local size = part.Size
        local big = size.X * size.Y * size.Z >= 0.5
        if big and not part.CanCollide and part.Transparency < 0.9 then
            result = result or {}
            result.Ghost = true
        elseif big and part.CanCollide and part.Transparency >= 0.95 then
            result = result or {}
            result.Barrier = true
        end

        return result
    end

    local partOn = {}          -- [typeId] = true
    local found = {}           -- [typeId] = {[part] = true}
    for _, info in ipairs(PART_TYPES) do found[info.Id] = {} end
    local drawn = {}           -- [typeId] = {[part] = {Adorn, Label}}
    for _, info in ipairs(PART_TYPES) do drawn[info.Id] = {} end

    local partGui, partConns, partLoop, rescanning = nil, {}, nil, false

    local function Track(part)
        local kinds = Classify(part)
        for _, info in ipairs(PART_TYPES) do
            if kinds and kinds[info.Id] then
                found[info.Id][part] = true
            else
                found[info.Id][part] = nil
            end
        end
    end

    local function Untrack(part)
        for _, info in ipairs(PART_TYPES) do
            found[info.Id][part] = nil
            local d = drawn[info.Id][part]
            if d then
                pcall(function() d.Adorn:Destroy() end)
                if d.Label then pcall(function() d.Label:Destroy() end) end
                drawn[info.Id][part] = nil
            end
        end
    end

    local function FullScan()
        if rescanning then return end
        rescanning = true
        local all = Workspace:GetDescendants()
        for i, d in ipairs(all) do
            if d:IsA("BasePart") then Track(d) end
            if i % 2000 == 0 then task.wait() end
            if not partGui then break end
        end
        rescanning = false
    end

    local function Undraw(typeId, part)
        local d = drawn[typeId][part]
        if d then
            pcall(function() d.Adorn:Destroy() end)
            if d.Label then pcall(function() d.Label:Destroy() end) end
            drawn[typeId][part] = nil
        end
    end

    local chamsUsed = 0

    local function Draw(info, part)
        local d = drawn[info.Id][part]
        local color = PartColor(info)
        local mode = partSettings.Draw
        if d and d.Mode ~= mode then Undraw(info.Id, part) d = nil end
        if not d then
            local adorn
            if mode == "Chams" then
                if not DawnChams and chamsUsed >= 30 then return end
                adorn = DawnChams and DawnChams.new() or Instance.new("Highlight")
                adorn.Adornee = part
                adorn.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                adorn.FillTransparency = 0.6
                chamsUsed = chamsUsed + 1
            elseif mode == "Fill" then
                adorn = Instance.new("BoxHandleAdornment")
                adorn.Adornee = part
                adorn.Size = part.Size
                adorn.AlwaysOnTop = true
                adorn.ZIndex = 2
                adorn.Transparency = 0.6
            else
                adorn = Instance.new("SelectionBox")
                adorn.Adornee = part
                adorn.LineThickness = 0.06
                adorn.SurfaceTransparency = 0.92
            end
            adorn.Name = "DawnsPart" .. info.Id
            adorn.Parent = partGui
            local label
            if partSettings.Labels then
                label = Instance.new("BillboardGui")
                label.Adornee = part
                label.AlwaysOnTop = true
                label.Size = UDim2.fromOffset(160, 22)
                label.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 1, 0)
                label.Parent = partGui
                local t = Instance.new("TextLabel")
                t.BackgroundTransparency = 1
                t.Size = UDim2.fromScale(1, 1)
                t.Font = Enum.Font.GothamBold
                t.TextSize = 12
                t.TextStrokeTransparency = 0.3
                t.Text = info.Id .. ": " .. part.Name
                t.TextColor3 = color
                t.Parent = label
            end
            d = {Adorn = adorn, Label = label, Mode = mode}
            drawn[info.Id][part] = d
        end
        local a = d.Adorn
        if type(a) == "table" or a:IsA("Highlight") then
            a.FillColor, a.OutlineColor = color, color
        elseif a:IsA("SelectionBox") then
            a.Color3, a.SurfaceColor3 = color, color
        else
            a.Color3 = color
            a.Size = part.Size
        end
    end

    local function PartFrame()
        local cam = Workspace.CurrentCamera
        local origin = cam and cam.CFrame.Position or Vector3.zero
        chamsUsed = 0
        for _, info in ipairs(PART_TYPES) do
            if partOn[info.Id] then
                local list = {}
                for part in pairs(found[info.Id]) do
                    if part.Parent then
                        local dist = (part.Position - origin).Magnitude
                        if dist <= partSettings.Range then table.insert(list, {part, dist}) end
                    else
                        found[info.Id][part] = nil
                    end
                end
                table.sort(list, function(a, b) return a[2] < b[2] end)
                local keep = {}
                for i = 1, math.min(#list, partSettings.MaxPer) do
                    keep[list[i][1]] = true
                    Draw(info, list[i][1])
                end
                for part in pairs(drawn[info.Id]) do
                    if not keep[part] then Undraw(info.Id, part) end
                end
            else
                for part in pairs(drawn[info.Id]) do Undraw(info.Id, part) end
            end
        end
    end

    local function PartStop()
        if partLoop then partLoop:Disconnect() partLoop = nil end
        for _, c in ipairs(partConns) do pcall(function() c:Disconnect() end) end
        table.clear(partConns)
        for _, info in ipairs(PART_TYPES) do
            for part in pairs(drawn[info.Id]) do Undraw(info.Id, part) end
            table.clear(found[info.Id])
        end
        if partGui then partGui:Destroy() partGui = nil end
    end

    local function PartStart()
        if partGui then return end
        partGui = Instance.new("ScreenGui")
        partGui.Name = "DawnsPartESP"
        partGui.ResetOnSpawn = false
        partGui.Parent = Options.ScreenParent or Workspace.CurrentCamera
        table.insert(partConns, Workspace.DescendantAdded:Connect(function(d)
            if d:IsA("BasePart") then task.defer(Track, d)
            elseif d:IsA("TouchTransmitter") and d.Parent and d.Parent:IsA("BasePart") then task.defer(Track, d.Parent) end
        end))
        table.insert(partConns, Workspace.DescendantRemoving:Connect(function(d)
            if d:IsA("BasePart") then Untrack(d) end
        end))
        task.spawn(FullScan)
        local acc, rescan = 0, 0
        partLoop = RunService.Heartbeat:Connect(function(dt)
            acc = acc + dt
            rescan = rescan + dt
            if acc >= 0.25 then
                acc = 0
                local ok, err = pcall(PartFrame)
                if not ok then log("Warning", "Part ESP: " .. tostring(err)) end
            end
            -- Collision/transparency can change at runtime: re-check everything now and then.
            if rescan >= 15 then
                rescan = 0
                task.spawn(FullScan)
            end
        end)
    end

    local function PartAny()
        for _, v in pairs(partOn) do if v then return true end end
        return false
    end

    for _, info in ipairs(PART_TYPES) do
        modules.Add({
            Id = "ESP.Part" .. info.Id,
            Name = "ESP: " .. info.Name,
            Group = "Universal",
            OnEnable = function()
                partOn[info.Id] = true
                PartStart()
            end,
            OnDisable = function()
                partOn[info.Id] = false
                for part in pairs(drawn[info.Id]) do Undraw(info.Id, part) end
                if not PartAny() then PartStop() end
            end
        })
    end

    addCleanup(PartStop)

    local function BuildPartESP(parent)
        local partRowsOut = {}
        local o = 0
        local function Next() o = o + 1 return o end

        for _, info in ipairs(PART_TYPES) do
            partRowsOut["Part" .. info.Id] = modules.CreateRow("ESP.Part" .. info.Id, parent, {
                Text = info.Name,
                LayoutOrder = Next()
            })
        end

        local function Note(text)
            local label = Instance.new("TextLabel")
            label.BackgroundTransparency = 1
            label.Size = UDim2.new(1, 0, 0, 0)
            label.AutomaticSize = Enum.AutomaticSize.Y
            label.LayoutOrder = Next()
            label.Text = text
            label.TextWrapped = true
            label.TextSize = 13
            label.Font = Enum.Font.GothamMedium
            label.TextColor3 = style.Text
            label.TextTransparency = 0.35
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = parent
        end

        local drawDropdown = GUI.CreateWidget("Dropdown", parent, {
            Name = "PartDraw",
            Options = {
                {Text = "Draw: outline boxes (ours, no limit)", Value = "Outline"},
                {Text = "Draw: filled boxes (ours, no limit)", Value = "Fill"},
                {Text = "Draw: chams (Dawn chams, no limit)", Value = "Chams"}
            },
            Value = partSettings.Draw,
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = Next()
        })
        drawDropdown.OnChanged:Connect(function(value)
            partSettings.Draw = value
            SaveSettings()
        end)

        local labelSwitch = GUI.CreateWidget("Switch", parent, {
            Name = "PartLabels",
            Text = "Name labels on parts",
            Value = partSettings.Labels == true,
            Size = UDim2.new(1, 0, 0, 32),
            LayoutOrder = Next()
        })
        labelSwitch.OnChanged:Connect(function(value)
            partSettings.Labels = value == true
            SaveSettings()
            for _, info in ipairs(PART_TYPES) do
                for part in pairs(drawn[info.Id]) do Undraw(info.Id, part) end
            end
        end)

        local rangeSlider = GUI.CreateWidget("Slider", parent, {
            Name = "PartRange", Text = "Range", Min = 25, Max = 3000, Step = 25,
            Value = partSettings.Range, Suffix = " studs",
            Size = UDim2.new(1, 0, 0, 48), LayoutOrder = Next()
        })
        rangeSlider.OnChanged:Connect(function(v) partSettings.Range = v SaveSettings() end)

        local maxSlider = GUI.CreateWidget("Slider", parent, {
            Name = "PartMax", Text = "Max parts per type (closest first)", Min = 10, Max = 1000, Step = 10,
            Value = partSettings.MaxPer,
            Size = UDim2.new(1, 0, 0, 48), LayoutOrder = Next()
        })
        maxSlider.OnChanged:Connect(function(v) partSettings.MaxPer = v SaveSettings() end)

        for _, info in ipairs(PART_TYPES) do
            local picker = GUI.CreateWidget("ColorPicker", parent, {
                Name = "PartColor_" .. info.Id,
                Text = info.Id .. " color",
                Value = PartColor(info),
                Size = UDim2.new(1, 0, 0, 34),
                LayoutOrder = Next()
            })
            picker.OnChanged:Connect(function(color)
                partSettings.Colors[info.Id] = ToHex(color)
                SaveSettings()
            end)
        end

        Note("Teleports and killbricks are found by touch parts with telling names (tp, portal, kill, lava...), "
            .. "so oddly named ones can be missed. Ghost and barrier are exact: they check collision and see-through.")

        return partRowsOut
    end


    -- Page

    local scroll = Instance.new("ScrollingFrame")

    scroll.Name = "ESPList"
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.Size = UDim2.fromScale(1, 1)
    scroll.CanvasSize = UDim2.new()
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.ScrollBarThickness = 4
    scroll.ScrollBarImageColor3 = style.Outline
    scroll.Parent = page.Root

    local scrollPadding = Instance.new("UIPadding")

    scrollPadding.PaddingRight = UDim.new(0, RIGHT_GAP)
    scrollPadding.PaddingBottom = UDim.new(0, POPUP_ROOM)
    scrollPadding.Parent = scroll

    local scrollLayout = Instance.new("UIListLayout")

    scrollLayout.Padding = UDim.new(0, 6)
    scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
    scrollLayout.Parent = scroll

    -- Collapsible section: a header button and a content frame under it.
    local function Collapsible(name, title, order, key, default)
        if settings[key] == nil then settings[key] = default end

        local button = GUI.CreateWidget("Button", scroll, {
            Name = name .. "Header",
            Text = "",
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = order
        })

        local frame = Instance.new("Frame")
        frame.Name = name
        frame.BackgroundTransparency = 1
        frame.BorderSizePixel = 0
        frame.Size = UDim2.new(1, 0, 0, 0)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.LayoutOrder = order + 1
        frame.Parent = scroll

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 6)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = frame

        local function Refresh()
            button:SetText((settings[key] and "-  " or "+  ") .. title)
            frame.Visible = settings[key] == true
        end

        button.OnClick:Connect(function()
            settings[key] = not settings[key]
            Refresh()
            SaveSettings()
        end)

        Refresh()
        return frame
    end

    local espSection = Collapsible("ESPTypes", "ESP", 1, "TypesExpanded", true)

    local rows = {}

    for index, info in ipairs(TYPES) do
        rows[info.Id] = modules.CreateRow("ESP." .. info.Id, espSection, {
            Text = info.Name,
            LayoutOrder = index
        })
    end

    -- ESP settings (collapsible)

    local header = GUI.CreateWidget("Button", scroll, {
        Name = "SettingsHeader",
        Text = "",
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 100
    })

    local content = Instance.new("Frame")

    content.Name = "Settings"
    content.BackgroundTransparency = 1
    content.BorderSizePixel = 0
    content.Size = UDim2.new(1, 0, 0, 0)
    content.AutomaticSize = Enum.AutomaticSize.Y
    content.LayoutOrder = 101
    content.Parent = scroll

    local contentLayout = Instance.new("UIListLayout")

    contentLayout.Padding = UDim.new(0, 6)
    contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
    contentLayout.Parent = content

    local function UpdateHeader()
        header:SetText((settings.Expanded and "-  " or "+  ") .. "ESP settings")
        content.Visible = settings.Expanded
    end

    header.OnClick:Connect(function()
        settings.Expanded = not settings.Expanded
        UpdateHeader()
        SaveSettings()
    end)

    UpdateHeader()

    local order = 0

    local function NextOrder()
        order = order + 1
        return order
    end

    local function Heading(text)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.Size = UDim2.new(1, 0, 0, 26)
        label.LayoutOrder = NextOrder()
        label.Text = text
        label.TextSize = 15
        label.Font = Enum.Font.GothamBold
        label.TextColor3 = style.Text
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Bottom
        label.Parent = content

        return label
    end

    local function SettingSwitch(text, key)
        local switch = GUI.CreateWidget("Switch", content, {
            Name = key,
            Text = text,
            Value = settings[key] == true,
            Size = UDim2.new(1, 0, 0, 32),
            LayoutOrder = NextOrder()
        })

        switch.OnChanged:Connect(function(value)
            settings[key] = value == true
            SaveSettings()
        end)

        return switch
    end

    Heading("Who to show")

    SettingSwitch("Team check (skip teammates)", "TeamCheck")
    SettingSwitch("Include NPCs", "IncludeNPCs")
    SettingSwitch("Show yourself", "ShowSelf")

    Heading("Distance")

    local limitSwitch = SettingSwitch("Limit distance", "LimitDistance")

    local distanceSlider = GUI.CreateWidget("Slider", content, {
        Name = "MaxDistance",
        Text = "Max distance",
        Min = 50,
        Max = 5000,
        Step = 50,
        Value = settings.MaxDistance,
        Suffix = " studs",
        Size = UDim2.new(1, 0, 0, 48),
        LayoutOrder = NextOrder()
    })

    distanceSlider.OnChanged:Connect(function(value)
        settings.MaxDistance = value
        SaveSettings()
    end)

    local function UpdateDistance()
        distanceSlider:SetEnabled(settings.LimitDistance == true)
    end

    limitSwitch.OnChanged:Connect(UpdateDistance)
    UpdateDistance()

    -- Chams colors (this game)

    local methodDropdown = GUI.CreateWidget("Dropdown", content, {
        Name = "ChamsMethod",
        Options = {
            {Text = "Chams: Dawn (no limit, exact shapes)", Value = "Dawn"},
            {Text = "Chams: Roblox Highlight (max ~31)", Value = "Highlight"}
        },
        Value = settings.ChamsMethod,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = NextOrder()
    })

    methodDropdown.OnChanged:Connect(function(value)
        settings.ChamsMethod = value == "Highlight" and "Highlight" or "Dawn"
        SaveSettings()
        -- Rebuild every chams object with the new method.
        for _, target in pairs(targets) do
            DestroyObjects(target, "Chams")
        end
    end)

    Heading("Chams colors (saved for this game)")

    local modeDropdown = GUI.CreateWidget("Dropdown", content, {
        Name = "ChamsMode",
        Options = {
            {Text = "Team colors", Value = "Team"},
            {Text = "One color for everyone", Value = "Single"}
        },
        Value = gameSettings.ChamsMode,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = NextOrder()
    })

    local singlePicker = GUI.CreateWidget("ColorPicker", content, {
        Name = "SingleColor",
        Text = "Chams color",
        Value = FromHex(gameSettings.SingleColor, DEFAULT_COLORS.Chams),
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = NextOrder()
    })

    singlePicker.OnChanged:Connect(function(color)
        gameSettings.SingleColor = ToHex(color)
        SaveGameSettings()
    end)

    local teamBox = Instance.new("Frame")

    teamBox.Name = "TeamColors"
    teamBox.BackgroundTransparency = 1
    teamBox.Size = UDim2.new(1, 0, 0, 0)
    teamBox.AutomaticSize = Enum.AutomaticSize.Y
    teamBox.LayoutOrder = NextOrder()
    teamBox.Parent = content

    local teamLayout = Instance.new("UIListLayout")

    teamLayout.Padding = UDim.new(0, 6)
    teamLayout.SortOrder = Enum.SortOrder.LayoutOrder
    teamLayout.Parent = teamBox

    local teamWidgets = {}

    local function BuildTeamPickers()
        for _, widget in ipairs(teamWidgets) do
            pcall(function() widget:Destroy() end)
        end

        table.clear(teamWidgets)

        for _, child in ipairs(teamBox:GetChildren()) do
            if child:IsA("GuiObject") then
                child:Destroy()
            end
        end

        local teams = Teams:GetTeams()

        if #teams == 0 then
            local label = Instance.new("TextLabel")

            label.BackgroundTransparency = 1
            label.Size = UDim2.new(1, 0, 0, 24)
            label.Text = "This game has no teams, so chams use the one color."
            label.TextSize = 14
            label.Font = Enum.Font.GothamMedium
            label.TextColor3 = style.Text
            label.TextTransparency = 0.35
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = teamBox

            return
        end

        for index, team in ipairs(teams) do
            local teamName = team.Name
            local custom = gameSettings.TeamColors[teamName]

            local picker = GUI.CreateWidget("ColorPicker", teamBox, {
                Name = "Team_" .. teamName,
                Text = teamName,
                Value = custom and FromHex(custom, DEFAULT_COLORS.Chams) or team.TeamColor.Color,
                Size = UDim2.new(1, 0, 0, 34),
                LayoutOrder = index
            })

            picker.OnChanged:Connect(function(color)
                gameSettings.TeamColors[teamName] = ToHex(color)
                SaveGameSettings()
            end)

            table.insert(teamWidgets, picker)
        end

        local reset = GUI.CreateWidget("Button", teamBox, {
            Name = "ResetTeamColors",
            Text = "Reset to the game's team colors",
            Size = UDim2.fromOffset(250, 32),
            LayoutOrder = #teams + 1
        })

        reset.OnClick:Connect(function()
            table.clear(gameSettings.TeamColors)
            SaveGameSettings()
            task.defer(BuildTeamPickers)
        end)

        table.insert(teamWidgets, reset)
    end

    local function UpdateChamsMode()
        local single = gameSettings.ChamsMode == "Single"

        singlePicker:GetInstance().Visible = single
        teamBox.Visible = not single
    end

    modeDropdown.OnChanged:Connect(function(value)
        gameSettings.ChamsMode = value == "Single" and "Single" or "Team"
        SaveGameSettings()
        UpdateChamsMode()
    end)

    BuildTeamPickers()
    UpdateChamsMode()

    -- Rebuild the team list when the game adds or removes teams.
    local rebuildQueued = false

    local function QueueTeamRebuild()
        if rebuildQueued then
            return
        end

        rebuildQueued = true

        task.delay(0.5, function()
            rebuildQueued = false

            if teamBox.Parent then
                BuildTeamPickers()
            end
        end)
    end

    addCleanup(Teams.ChildAdded:Connect(QueueTeamRebuild))
    addCleanup(Teams.ChildRemoved:Connect(QueueTeamRebuild))

    -- Per-type colors

    Heading("Colors")

    for _, typeId in ipairs(COLORED) do
        local picker = GUI.CreateWidget("ColorPicker", content, {
            Name = "Color_" .. typeId,
            Text = typeId,
            Value = TypeColor(typeId),
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = NextOrder()
        })

        picker.OnChanged:Connect(function(color)
            settings.Colors[typeId] = ToHex(color)
            SaveSettings()
        end)
    end

    local healthNote = Heading("Health bars go from green to red.")

    healthNote.Font = Enum.Font.GothamMedium
    healthNote.TextSize = 13
    healthNote.TextTransparency = 0.35

    -- Part ESP
    local partSection = Collapsible("PartESP", "Part ESP", 200, "PartExpanded", true)
    local partRows = BuildPartESP(partSection)
    for id, row in pairs(partRows) do rows[id] = row end

    return {
        Rows = rows,
        Stop = Stop,
        IsRunning = function()
            return renderConnection ~= nil
        end
    }
end
