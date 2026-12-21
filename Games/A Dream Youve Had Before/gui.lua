-- Dawn's Scriptbase
-- Games/A Dream Youve Had Before/gui.lua
--
-- From the dumps (PlaceId 6209557373):
--   Floors stream in and out as Workspace.ActiveFloors.Floor<N> (Walls, Stairs, Notes, Doors,
--     Spawns, sometimes Clock / SpiderModel). Your floor: Player.CurrentFloor.
--   Notes: models named "<floor>_<id>" with StringValues Content (raw, uncensored),
--     CensoredContent, Signed and IntValue Date. Image notes keep an asset id in Content.
--   Opening a note shows PlayerGui.Fullscreen.Frame (ViewportFrame.Text / Sig / Date).
--   Console: PlayerGui.Console (\ key). "c<text>" = ConsoleChat, "s<noteId>" = highlight note,
--     anything else = Remotes.Command:InvokeServer(text) -> (close, output).
--   Placement: ReplicatedStorage.Shared.ValidPositions.IsValid(paddingPart, floorNum).
--   Doors: Remotes.Interact:FireServer(door.Part).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer

local NOTE_COLOR = Color3.fromRGB(255, 235, 140)
local IMAGE_COLOR = Color3.fromRGB(140, 220, 255)
local TARGET_COLOR = Color3.fromRGB(255, 120, 255)
local ENTITY_COLOR = Color3.fromRGB(255, 70, 70)
local ITEM_COLOR = Color3.fromRGB(120, 255, 140)
local SPOT_COLOR = Color3.fromRGB(80, 255, 120)

local ENTITY_WORDS = {"spider", "shadow", "girl", "figure", "monster", "ghost", "giant", "creature",
    "smile", "stalker", "watcher", "tentacle", "voice", "nightmare", "eyes", "cat", "spike", "vacuum"}
local ITEM_WORDS = {"key", "lectern", "computer", "clock", "tv"}
local EFFECT_WORDS = {"snow", "rain", "fog", "water", "storm", "flood"}

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI
    local Style = Dawn.Style or {}
    local FILL = Style.Fill or Color3.fromRGB(22, 22, 28)
    local ACCENT = Style.Outline or Color3.fromRGB(140, 110, 255)
    local TEXT = Style.Text or Color3.new(1, 1, 1)

    local settings = Dawn.GameConfig.Section("ADreamYouveHadBefore")
    local function Save() Dawn.GameConfig.Save() end

    ui.Defaults(settings, {
        OpenPanel = true, NotePanel = false, PanelCount = 12, PanelRange = 80, ShowImages = true,
        NoteEsp = true, AllNotesEsp = false, NoteRange = 60, NoteTarget = "",
        EntityEsp = true, ItemEsp = false,
        SpotEsp = false, SpotRange = 30, SpotSize = "M", SpotMax = 120,
        Stats = true, GoFloor = 0, GoDelay = 0.35,
        NoVisuals = false, NoPhysical = false, BlockDamage = false,
        Autocomplete = true, ConsoleHistory = {}, FloorTypes = {},
        PanelPos = {}, ListPos = {}
    })

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "ADYHBMain")

    local function log(kind, msg)
        pcall(Dawn.Log, kind, "[Dream] " .. msg)
    end

    -- Shared helpers ----------------------------------------------------------------------

    local screen
    local function Holder()
        if not screen or not screen.Parent then
            screen = Instance.new("ScreenGui")
            screen.Name = "DawnsDreamEsp"
            screen.ResetOnSpawn = false
            screen.IgnoreGuiInset = true
            screen.DisplayOrder = 50
            screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end
        return screen
    end

    local function PlayerGui() return LocalPlayer:FindFirstChildOfClass("PlayerGui") end

    local function MyRoot()
        local c = LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart")
    end

    local function MyPos()
        local r = MyRoot()
        return r and r.Position or Workspace.CurrentCamera.CFrame.Position
    end

    local function MyFloor()
        local v = LocalPlayer:FindFirstChild("CurrentFloor")
        return v and v.Value
    end

    local function HasWord(name, words)
        name = string.lower(tostring(name))
        for _, w in ipairs(words) do
            if string.find(name, w, 1, true) then return true end
        end
        return false
    end

    local function FloorOf(inst)
        local f = inst
        while f and f.Parent and f.Parent.Name ~= "ActiveFloors" do f = f.Parent end
        return f and f.Name:match("^Floor(%-?%d+)$")
    end

    local function PartOf(model)
        if model:IsA("BasePart") then return model end
        local p = model.PrimaryPart or model:FindFirstChild("Part") or model:FindFirstChild("MeshPart")
        if p and p:IsA("BasePart") then return p end
        return model:FindFirstChildWhichIsA("BasePart", true)
    end

    local function Corner(obj, r)
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, r or 8)
        c.Parent = obj
    end

    local function Stroke(obj)
        local s = Instance.new("UIStroke")
        s.Color = ACCENT
        s.Transparency = Style.StrokeTransparency or 0.35
        s.Thickness = 1
        s.Parent = obj
    end

    local function Label(parent, size, font, textSize, color)
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = size
        t.Font = font or Enum.Font.Gotham
        t.TextSize = textSize or 13
        t.TextColor3 = color or TEXT
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.TextWrapped = true
        t.Parent = parent
        return t
    end

    -- A themed window with a draggable title bar. Position is remembered in settings[posKey].
    local function Window(name, title, size, posKey)
        local f = Instance.new("Frame")
        f.Name = name
        f.Size = size
        f.BackgroundColor3 = FILL
        f.BackgroundTransparency = 0.05
        f.BorderSizePixel = 0
        f.Active = true
        f.Parent = Holder()
        Corner(f)
        Stroke(f)

        local bar = Instance.new("Frame")
        bar.BackgroundTransparency = 1
        bar.Size = UDim2.new(1, 0, 0, 26)
        bar.Active = true
        bar.Parent = f

        local t = Label(bar, UDim2.new(1, -16, 1, 0), Enum.Font.GothamBold, 13, ACCENT)
        t.Position = UDim2.fromOffset(10, 0)
        t.Text = title

        local saved = settings[posKey]
        if saved and saved.X then
            f.Position = UDim2.fromOffset(saved.X, saved.Y)
        end

        local dragging, startMouse, startPos
        bar.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                startMouse = input.Position
                startPos = f.AbsolutePosition
            end
        end)
        local move = UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local d = input.Position - startMouse
                f.Position = UDim2.fromOffset(startPos.X + d.X, startPos.Y + d.Y)
            end
        end)
        local up = UserInputService.InputEnded:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
                settings[posKey] = {X = f.AbsolutePosition.X, Y = f.AbsolutePosition.Y}
                Save()
            end
        end)
        tab:Add(function() move:Disconnect() up:Disconnect() end)

        return f, t
    end

    -- Tracking notes and entities (event-driven; floors have ~200k objects) ---------------

    local notes = {}    -- [model] = true
    local entities = {} -- [model] = "entity" | "item"
    local connections = {}

    local function Classify(inst)
        if inst:IsA("StringValue") and inst.Name == "Content" and inst.Parent and inst.Parent:IsA("Model") then
            notes[inst.Parent] = true
            return
        end
        if inst:IsA("Model") then
            if inst:FindFirstChildOfClass("Humanoid") and not Players:GetPlayerFromCharacter(inst) then
                entities[inst] = "entity"
            elseif HasWord(inst.Name, ENTITY_WORDS) then
                entities[inst] = "entity"
            elseif HasWord(inst.Name, ITEM_WORDS) then
                entities[inst] = "item"
            end
        end
    end

    local active
    local function Hook()
        active = Workspace:FindFirstChild("ActiveFloors")
        if not active then return false end
        for _, d in ipairs(active:GetDescendants()) do Classify(d) end
        table.insert(connections, active.DescendantAdded:Connect(Classify))
        table.insert(connections, active.DescendantRemoving:Connect(function(d)
            notes[d] = nil
            entities[d] = nil
        end))
        return true
    end

    task.spawn(function()
        while not Hook() do task.wait(1) end
    end)

    tab:Add(function()
        for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
        if screen then screen:Destroy() end
    end)

    local function NoteInfo(model)
        local content = model:FindFirstChild("Content")
        local censored = model:FindFirstChild("CensoredContent")
        local signed = model:FindFirstChild("Signed")
        local date = model:FindFirstChild("Date")
        local text = content and content.Value or ""
        local isImage = text:match("^%d+$") ~= nil and (not censored or censored.Value == "")
        return {
            Text = text,
            Censored = censored and censored.Value or "",
            Signed = signed and signed.Value or "",
            Date = date and date.Value or 0,
            Image = isImage,
            Floor = FloorOf(model),
            Id = model.Name
        }
    end

    local function DateText(unix)
        if not unix or unix == 0 then return "?" end
        local ok, s = pcall(os.date, "%m/%d/%y", unix)
        return ok and s or tostring(unix)
    end

    local function ImageUrl(id)
        return "rbxthumb://type=Asset&id=" .. id .. "&w=420&h=420"
    end

    local function FindNoteById(id)
        for model in pairs(notes) do
            if model.Name == id and model.Parent then return model end
        end
        local floor = active and active:FindFirstChild("Floor" .. (id:split("_")[1] or ""))
        local m = floor and floor:FindFirstChild("Notes") and floor.Notes:FindFirstChild(id)
        return m
    end

    -- Note content card (used by the open-note panel and the nearby list) -----------------

    local function NoteCard(parent, order)
        local f = Instance.new("Frame")
        f.BackgroundColor3 = Color3.new(1, 1, 1)
        f.BackgroundTransparency = 0.94
        f.BorderSizePixel = 0
        f.Size = UDim2.new(1, 0, 0, 0)
        f.AutomaticSize = Enum.AutomaticSize.Y
        f.LayoutOrder = order or 0
        f.Parent = parent
        Corner(f, 6)
        local pad = Instance.new("UIPadding", f)
        pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
        pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
        local l = Instance.new("UIListLayout", f)
        l.Padding = UDim.new(0, 4)
        l.SortOrder = Enum.SortOrder.LayoutOrder

        local head = Label(f, UDim2.new(1, 0, 0, 14), Enum.Font.GothamBold, 11, Color3.fromRGB(175, 175, 195))
        head.LayoutOrder = 1

        local body = Label(f, UDim2.new(1, 0, 0, 0), Enum.Font.Gotham, 13)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.TextYAlignment = Enum.TextYAlignment.Top
        body.LayoutOrder = 2

        local img = Instance.new("ImageLabel")
        img.BackgroundTransparency = 1
        img.Size = UDim2.new(1, 0, 0, 200)
        img.ScaleType = Enum.ScaleType.Fit
        img.LayoutOrder = 3
        img.Visible = false
        img.Parent = f

        local card = {Frame = f}
        function card.Set(info, dist)
            local flag = (not info.Image and info.Censored ~= info.Text) and "  · censored in-game" or ""
            local where = dist and (" · " .. math.floor(dist) .. "m") or ""
            head.Text = string.format("F%s%s · %s · %s%s", info.Floor or "?", where,
                info.Signed ~= "" and info.Signed or "unsigned", DateText(info.Date), flag)
            if info.Image then
                body.Text = "image " .. info.Text
                img.Visible = settings.ShowImages
                if settings.ShowImages then img.Image = ImageUrl(info.Text) end
            else
                body.Text = info.Text ~= "" and info.Text or "(empty)"
                img.Visible = false
            end
        end
        return card
    end

    local lastOpened -- model of the note last opened in-game

    -- Open-note panel ---------------------------------------------------------------------
    -- Watches the game's Fullscreen note viewer and matches what it shows to a note model.

    local openPanel, openCard, openTitle

    local function FullscreenFrame()
        local pg = PlayerGui()
        local fs = pg and pg:FindFirstChild("Fullscreen")
        return fs and fs:FindFirstChild("Frame"), fs
    end

    local function GuiShown(obj)
        while obj and obj:IsA("GuiObject") do
            if not obj.Visible then return false end
            obj = obj.Parent
        end
        return not obj or not obj:IsA("ScreenGui") or obj.Enabled
    end

    local function MatchShownNote(frame)
        local vp = frame:FindFirstChild("ViewportFrame")
        local function txt(n)
            local o = vp and vp:FindFirstChild(n)
            return o and o.Text or ""
        end
        local shownText, shownSig, shownDate = txt("Text"), txt("Sig"), txt("Date")
        shownSig = shownSig:gsub("^%-%s*", "")

        -- A copy of the note model often sits inside the viewport: match by name first.
        if vp then
            for _, m in ipairs(vp:GetDescendants()) do
                if m:IsA("Model") and m:FindFirstChild("Content") then
                    local real = FindNoteById(m.Name)
                    return real or m
                end
            end
        end

        local best, bestScore, origin = nil, -1, MyPos()
        for model in pairs(notes) do
            local info = NoteInfo(model)
            local score = 0
            if shownText ~= "" and (info.Censored == shownText or info.Text == shownText) then score = score + 4 end
            if shownSig ~= "" and info.Signed == shownSig then score = score + 2 end
            if shownDate ~= "" and DateText(info.Date) == shownDate then score = score + 1 end
            if score > 0 then
                local p = PartOf(model)
                local d = p and (p.Position - origin).Magnitude or 1e9
                score = score - d / 1e6
                if score > bestScore then best, bestScore = model, score end
            end
        end
        return best
    end

    local function UpdateOpenPanel()
        local frame = FullscreenFrame()
        local shown = settings.OpenPanel and frame and GuiShown(frame)
        if not shown then
            if openPanel then openPanel.Visible = false end
            return
        end

        local model = MatchShownNote(frame)
        if model then lastOpened = model end

        if not openPanel or not openPanel.Parent then
            openPanel, openTitle = Window("DreamOpenNote", "Uncensored", UDim2.fromOffset(280, 0), "PanelPos")
            openPanel.AutomaticSize = Enum.AutomaticSize.Y
            local holder = Instance.new("Frame")
            holder.BackgroundTransparency = 1
            holder.Position = UDim2.fromOffset(8, 28)
            holder.Size = UDim2.new(1, -16, 0, 0)
            holder.AutomaticSize = Enum.AutomaticSize.Y
            holder.Parent = openPanel
            local pad = Instance.new("UIPadding", openPanel)
            pad.PaddingBottom = UDim.new(0, 8)
            openCard = NoteCard(holder, 1)
        end

        if not (settings.PanelPos and settings.PanelPos.X) then
            -- Default spot: just left of the game's note.
            local ap, as = frame.AbsolutePosition, frame.AbsoluteSize
            openPanel.Position = UDim2.fromOffset(math.max(8, ap.X - 290), ap.Y + 0 * as.Y)
        end

        openPanel.Visible = true
        if model then
            openTitle.Text = "Uncensored · " .. model.Name
            openCard.Set(NoteInfo(model))
        else
            openTitle.Text = "Uncensored"
            openCard.Set({Text = "Couldn't match this note to one on a loaded floor.", Censored = "", Signed = "",
                Date = 0, Image = false})
        end
    end

    -- Nearby notes list (optional) --------------------------------------------------------

    local listPanel, listScroller
    local listCards = {}
    local lastList = 0

    local function UpdateNearbyList()
        if not settings.NotePanel then
            if listPanel then listPanel.Visible = false end
            return
        end
        if not listPanel or not listPanel.Parent then
            listPanel = Window("DreamNearby", "Nearby notes (uncensored)", UDim2.new(0, 300, 0.6, 0), "ListPos")
            if not (settings.ListPos and settings.ListPos.X) then
                listPanel.AnchorPoint = Vector2.new(1, 0.5)
                listPanel.Position = UDim2.new(1, -12, 0.5, 0)
            end
            listScroller = Instance.new("ScrollingFrame")
            listScroller.BackgroundTransparency = 1
            listScroller.BorderSizePixel = 0
            listScroller.Position = UDim2.fromOffset(6, 28)
            listScroller.Size = UDim2.new(1, -12, 1, -34)
            listScroller.ScrollBarThickness = 4
            listScroller.ScrollBarImageColor3 = ACCENT
            listScroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
            listScroller.CanvasSize = UDim2.new()
            listScroller.Parent = listPanel
            local layout = Instance.new("UIListLayout", listScroller)
            layout.Padding = UDim.new(0, 6)
            layout.SortOrder = Enum.SortOrder.LayoutOrder
        end
        listPanel.Visible = true

        if os.clock() - lastList < 0.5 then return end
        lastList = os.clock()

        local origin, found = MyPos(), {}
        for model in pairs(notes) do
            local part = model.Parent and PartOf(model)
            if part then
                local d = (part.Position - origin).Magnitude
                if d <= settings.PanelRange then table.insert(found, {Model = model, Dist = d}) end
            end
        end
        table.sort(found, function(a, b) return a.Dist < b.Dist end)

        local count = math.min(#found, settings.PanelCount)
        for i = 1, count do
            listCards[i] = listCards[i] or NoteCard(listScroller, i)
            listCards[i].Frame.Visible = true
            listCards[i].Set(NoteInfo(found[i].Model), found[i].Dist)
        end
        for i = count + 1, #listCards do listCards[i].Frame.Visible = false end
    end

    -- Note ESP + entity ESP ---------------------------------------------------------------

    local noteTags, entTags = {}, {}

    local function Billboard(adornee, color, height)
        local b = Instance.new("BillboardGui")
        b.Name = "DawnsDreamTag"
        b.AlwaysOnTop = true
        b.LightInfluence = 0
        b.Size = UDim2.fromOffset(200, height or 30)
        b.Adornee = adornee
        b.Parent = Holder()
        local t = Label(b, UDim2.fromScale(1, 1), Enum.Font.GothamBold, 12, color)
        t.TextXAlignment = Enum.TextXAlignment.Center
        t.TextStrokeTransparency = 0.3
        return b, t
    end

    local function DropTag(tags, model)
        local tag = tags[model]
        if tag then
            tag.B:Destroy()
            if tag.H then tag.H:Destroy() end
            tags[model] = nil
        end
    end

    local function UpdateNoteEsp(origin)
        local keep = {}
        local target = settings.NoteTarget ~= "" and FindNoteById(settings.NoteTarget) or nil

        local function show(model, isTarget)
            local part = PartOf(model)
            if not part then return end
            keep[model] = true
            local info = NoteInfo(model)
            local tag = noteTags[model]
            if tag and tag.Target ~= isTarget then DropTag(noteTags, model) tag = nil end
            if not tag then
                local color = isTarget and TARGET_COLOR or (info.Image and IMAGE_COLOR or NOTE_COLOR)
                local b, t = Billboard(part, color, isTarget and 40 or 26)
                tag = {B = b, T = t, Target = isTarget}
                if isTarget then
                    local h = Instance.new("Highlight")
                    h.Adornee = model
                    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    h.FillColor, h.OutlineColor = TARGET_COLOR, TARGET_COLOR
                    h.FillTransparency = 0.5
                    h.Parent = Holder()
                    tag.H = h
                end
                noteTags[model] = tag
            end
            local preview = info.Image and "[image]" or info.Text:sub(1, 30)
            if not info.Image and #info.Text > 30 then preview = preview .. "…" end
            local dist = math.floor((part.Position - origin).Magnitude)
            if isTarget then
                tag.T.Text = "★ " .. preview .. "\n" .. (info.Signed ~= "" and info.Signed or "unsigned") .. " · " .. dist .. "m"
            else
                tag.T.Text = preview
            end
        end

        if settings.NoteEsp and target then show(target, true) end
        if settings.AllNotesEsp then
            for model in pairs(notes) do
                if model ~= target and model.Parent then
                    local part = PartOf(model)
                    if part and (part.Position - origin).Magnitude <= settings.NoteRange then show(model, false) end
                end
            end
        end
        for model in pairs(noteTags) do
            if not keep[model] then DropTag(noteTags, model) end
        end
    end

    local function UpdateEntityEsp(origin)
        local keep, chams = {}, 0
        for model, kind in pairs(entities) do
            local want = (kind == "entity" and settings.EntityEsp) or (kind == "item" and settings.ItemEsp)
            local part = want and model.Parent and PartOf(model)
            if part then
                keep[model] = true
                local color = kind == "entity" and ENTITY_COLOR or ITEM_COLOR
                local tag = entTags[model]
                if not tag then
                    local b, t = Billboard(part, color, 26)
                    b.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
                    tag = {B = b, T = t}
                    if chams < 24 then
                        local h = Instance.new("Highlight")
                        h.Adornee = model
                        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        h.FillColor, h.OutlineColor = color, color
                        h.FillTransparency = 0.65
                        h.Parent = Holder()
                        tag.H = h
                    end
                    entTags[model] = tag
                end
                if tag.H then chams = chams + 1 end
                tag.T.Text = string.format("%s  F%s  %dm", model.Name, FloorOf(model) or "?",
                    (part.Position - origin).Magnitude)
            end
        end
        for model in pairs(entTags) do
            if not keep[model] then DropTag(entTags, model) end
        end
    end


    -- Note placement spots ---------------------------------------------------------------
    -- Uses the game's own check: ReplicatedStorage.Shared.ValidPositions.IsValid(part, floor).
    -- A copy of the note template (Assets.Notes.M / L) is moved over every wall face of your
    -- floor on the game's 0.5-stud grid, and each spot the game would accept gets a green
    -- box the size of the note.

    local spotDots = {}
    local lastSpots = 0
    local probe -- {Model, Part, Size}
    local isValid

    local function ClearSpots()
        for _, d in ipairs(spotDots) do d:Destroy() end
        table.clear(spotDots)
    end

    local function GetIsValid()
        if isValid then return isValid end
        local ok, fn = pcall(function()
            return require(ReplicatedStorage.Shared.ValidPositions.IsValid)
        end)
        if ok and type(fn) == "function" then isValid = fn end
        return isValid
    end

    local function GetProbe()
        local size = settings.SpotSize or "M"
        if probe and probe.Size == size and probe.Model.Parent then return probe end
        if probe then probe.Model:Destroy() end
        probe = nil
        local assets = ReplicatedStorage:FindFirstChild("Assets")
        local template = assets and assets:FindFirstChild("Notes") and assets.Notes:FindFirstChild(size)
        if not template then return nil end
        local model = template:Clone()
        for _, d in ipairs(model:GetDescendants()) do
            if d:IsA("BasePart") then
                d.Anchored = true
                d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
                d.Transparency = 1
            elseif d:IsA("GuiBase") or d:IsA("Decal") then
                d:Destroy()
            end
        end
        model.Name = "DawnsDreamProbe"
        model.Parent = Workspace.CurrentCamera
        local part = model:FindFirstChild("Padding")
        if not part then model:Destroy() return nil end
        probe = {Model = model, Part = part, Size = size}
        return probe
    end
    tab:Add(function() if probe then probe.Model:Destroy() end end)

    local function MyFloor()
        local v = LocalPlayer:FindFirstChild("CurrentFloor")
        return v and v.Value
    end

    local function Place(part, cf)
        -- Move the whole probe model so welded/child parts follow the Padding.
        local model = part.Parent
        if model.PrimaryPart then
            model:PivotTo(cf * part.CFrame:ToObjectSpace(model:GetPivot()))
        else
            part.CFrame = cf
        end
    end

    local function UpdateSpots()
        if not settings.SpotEsp then
            if #spotDots > 0 then ClearSpots() end
            return
        end
        if os.clock() - lastSpots < 2 then return end
        lastSpots = os.clock()
        ClearSpots()

        local check, p = GetIsValid(), GetProbe()
        local floorNum = MyFloor()
        local floor = active and floorNum and active:FindFirstChild("Floor" .. floorNum)
        if not (check and p and floor and floor:FindFirstChild("Walls")) then return end

        local origin = MyPos()
        local size = p.Part.Size
        local step = math.max(0.5, math.floor(math.min(size.X, size.Y) / 0.5) * 0.5)
        local tried, budget = 0, 2500

        for _, wall in ipairs(floor.Walls:GetChildren()) do
            if wall:IsA("BasePart") and (wall.Position - origin).Magnitude <= settings.SpotRange + wall.Size.Magnitude / 2 then
                local wcf, ws = wall.CFrame, wall.Size
                -- The four side faces (normal, half-depth, face width axis).
                local faces = {
                    {wcf.LookVector, ws.Z / 2, wcf.RightVector, ws.X},
                    {-wcf.LookVector, ws.Z / 2, wcf.RightVector, ws.X},
                    {wcf.RightVector, ws.X / 2, wcf.LookVector, ws.Z},
                    {-wcf.RightVector, ws.X / 2, wcf.LookVector, ws.Z},
                }
                for _, face in ipairs(faces) do
                    local normal, depth, across, width = face[1], face[2], face[3], face[4]
                    if math.abs(normal.Y) < 0.1 and width >= size.X then
                        local center = wall.Position + normal * depth
                        for u = -width / 2 + size.X / 2, width / 2 - size.X / 2, step do
                            for v = -ws.Y / 2 + size.Y / 2, ws.Y / 2 - size.Y / 2, step do
                                tried = tried + 1
                                if tried > budget or #spotDots >= settings.SpotMax then break end
                                local pos = center + across * u + wcf.UpVector * v
                                if (pos - origin).Magnitude <= settings.SpotRange then
                                    local cf = CFrame.new(pos, pos + normal) + normal * (size.Z / 2)
                                    Place(p.Part, cf)
                                    local ok, good = pcall(check, p.Part, floorNum)
                                    if ok and good then
                                        local dot = Instance.new("Part")
                                        dot.Name = "DawnsDreamSpot"
                                        dot.Anchored, dot.CanCollide, dot.CanQuery, dot.CanTouch = true, false, false, false
                                        dot.Size = Vector3.new(size.X * 0.9, size.Y * 0.9, 0.05)
                                        dot.Material = Enum.Material.Neon
                                        dot.Color = SPOT_COLOR
                                        dot.Transparency = 0.55
                                        dot.CFrame = CFrame.new(pos, pos + normal) + normal * 0.05
                                        dot.Parent = Workspace.CurrentCamera
                                        table.insert(spotDots, dot)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        Place(p.Part, CFrame.new(0, -5000, 0))
    end
    tab:Add(ClearSpots)

    -- Console: proper toggle + autocomplete -----------------------------------------------

    local function ConsoleGui()
        local pg = PlayerGui()
        return pg and pg:FindFirstChild("Console")
    end

    local function ConsoleBox()
        local c = ConsoleGui()
        local f = c and c:FindFirstChild("Frame")
        return f and f:FindFirstChild("TextBox")
    end

    -- The game's console keeps its own "open" flag inside ConsoleLocal, so flipping Enabled
    -- from outside breaks Enter. Call the game's own \ key handler instead.
    local function ToggleConsole()
        local c = ConsoleGui()
        if not c then log("Warning", "No Console gui in PlayerGui") return end
        local script = c:FindFirstChild("ConsoleLocal")
        if type(getconnections) == "function" and script then
            for _, conn in ipairs(getconnections(UserInputService.InputEnded)) do
                local fn = conn.Function
                local ok, env = pcall(getfenv, fn)
                if fn and ok and type(env) == "table" and env.script == script then
                    pcall(fn, {UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.BackSlash})
                    return
                end
            end
        end
        log("Warning", "Couldn't reach the game's console toggle; press \\ instead")
    end

    -- Make sure the panels inside the console are visible (an older version of this tab hid them).
    task.spawn(function()
        local c = ConsoleGui() or (PlayerGui() and PlayerGui():WaitForChild("Console", 10))
        if c then
            for _, child in ipairs(c:GetChildren()) do
                if child:IsA("GuiObject") then child.Visible = true end
            end
        end
    end)

    local LOCAL_COMMANDS = {
        {"c", "c<text>  say in console chat"},
        {"s", "s<noteId>  highlight a note (s alone clears)"},
    }

    local suggestFrame, suggestLabels = nil, {}
    local currentSuggestions = {}

    local function Suggestions(text)
        local out, seen = {}, {}
        local function add(value, hint)
            if #out < 7 and not seen[value] and value:lower():sub(1, #text) == text:lower() and value ~= text then
                seen[value] = true
                table.insert(out, {value, hint or ""})
            end
        end
        if text:sub(1, 1) == "s" and #text >= 1 then
            local origin, near = MyPos(), {}
            for model in pairs(notes) do
                local p = model.Parent and PartOf(model)
                if p then table.insert(near, {model.Name, (p.Position - origin).Magnitude, model}) end
            end
            table.sort(near, function(a, b) return a[2] < b[2] end)
            for _, n in ipairs(near) do
                local info = NoteInfo(n[3])
                add("s" .. n[1], (info.Image and "[image]" or info.Text:sub(1, 28)) .. " · " .. math.floor(n[2]) .. "m")
            end
        end
        for i = #settings.ConsoleHistory, 1, -1 do add(settings.ConsoleHistory[i], "history") end
        for _, lc in ipairs(LOCAL_COMMANDS) do add(lc[1], lc[2]) end
        return out
    end

    local function UpdateSuggestions()
        local box = ConsoleBox()
        local open = settings.Autocomplete and box and box:IsFocused() and ConsoleGui().Enabled
        if not open then
            if suggestFrame then suggestFrame.Visible = false end
            currentSuggestions = {}
            return
        end
        if not suggestFrame or not suggestFrame.Parent then
            suggestFrame = Instance.new("Frame")
            suggestFrame.Name = "DreamConsoleSuggest"
            suggestFrame.BackgroundColor3 = FILL
            suggestFrame.BorderSizePixel = 0
            suggestFrame.AutomaticSize = Enum.AutomaticSize.Y
            suggestFrame.Parent = Holder()
            Corner(suggestFrame, 6)
            Stroke(suggestFrame)
            local l = Instance.new("UIListLayout", suggestFrame)
            l.SortOrder = Enum.SortOrder.LayoutOrder
            local pad = Instance.new("UIPadding", suggestFrame)
            pad.PaddingLeft, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 4), UDim.new(0, 4)
        end
        currentSuggestions = Suggestions(box.Text)
        local ap, as = box.AbsolutePosition, box.AbsoluteSize
        suggestFrame.Position = UDim2.fromOffset(ap.X, ap.Y + as.Y + 4)
        suggestFrame.Size = UDim2.fromOffset(math.max(as.X, 320), 0)
        suggestFrame.Visible = #currentSuggestions > 0
        for i, s in ipairs(currentSuggestions) do
            local lbl = suggestLabels[i]
            if not lbl then
                lbl = Label(suggestFrame, UDim2.new(1, -8, 0, 18), Enum.Font.Code, 13)
                lbl.RichText = true
                lbl.LayoutOrder = i
                suggestLabels[i] = lbl
            end
            lbl.Visible = true
            lbl.Text = (i == 1 and "<b>" or "") .. s[1] .. (i == 1 and "</b>  <font color=\"#888888\">[Tab]</font>" or "")
                .. "  <font color=\"#999999\">" .. s[2]:gsub("[<>&]", "") .. "</font>"
        end
        for i = #currentSuggestions + 1, #suggestLabels do suggestLabels[i].Visible = false end
    end

    local function Remember(text)
        if text == "" then return end
        for i = #settings.ConsoleHistory, 1, -1 do
            if settings.ConsoleHistory[i] == text then table.remove(settings.ConsoleHistory, i) end
        end
        table.insert(settings.ConsoleHistory, text)
        while #settings.ConsoleHistory > 40 do table.remove(settings.ConsoleHistory, 1) end
        Save()
    end

    local consoleInput = UserInputService.InputBegan:Connect(function(input)
        local box = ConsoleBox()
        if not (box and box:IsFocused()) then return end
        if input.KeyCode == Enum.KeyCode.Tab and settings.Autocomplete and currentSuggestions[1] then
            local pick = currentSuggestions[1][1]
            task.defer(function()
                box.Text = pick
                box.CursorPosition = #pick + 1
            end)
        elseif input.KeyCode == Enum.KeyCode.Return then
            local text = box.Text
            Remember(text)
            if text:sub(1, 1) == "s" then
                settings.NoteTarget = text:sub(2)
                Save()
            end
        end
    end)
    tab:Add(function() consoleInput:Disconnect() end)

    -- Go to floor -------------------------------------------------------------------------
    -- Walks the floors one at a time: teleport onto the next floor's spawn, let the game's
    -- own floor recorder report it, and only call EnterFloor ourselves if it didn't.

    local goRun = 0
    local goStatus = "idle"

    local function FloorModel(n)
        return active and active:FindFirstChild("Floor" .. n)
    end

    local function SpawnOf(floor)
        local spawns = floor:FindFirstChild("Spawns")
        local p = spawns and spawns:FindFirstChildWhichIsA("BasePart", true)
        return p or floor.PrimaryPart or floor:FindFirstChild("Stairs") and floor.Stairs:FindFirstChildWhichIsA("BasePart")
    end

    local function GoToFloor(target)
        goRun = goRun + 1
        local run = goRun
        local remote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("EnterFloor")
        task.spawn(function()
            log("Event", "Go to floor " .. target .. " from " .. tostring(MyFloor()))
            while run == goRun do
                local here = MyFloor()
                if not here then goStatus = "no CurrentFloor" break end
                if here == target then goStatus = "arrived at " .. target log("Event", goStatus) break end
                local nextN = here + (target > here and 1 or -1)
                goStatus = string.format("floor %d → %d (target %d)", here, nextN, target)

                local floor
                for _ = 1, 40 do
                    floor = FloorModel(nextN)
                    if floor or run ~= goRun then break end
                    task.wait(0.1)
                end
                if run ~= goRun then break end
                if not floor then goStatus = "floor " .. nextN .. " never loaded" log("Warning", goStatus) break end

                local spawn, root = SpawnOf(floor), MyRoot()
                if not (spawn and root) then goStatus = "no spawn on floor " .. nextN log("Warning", goStatus) break end
                root.AssemblyLinearVelocity = Vector3.zero
                root.CFrame = spawn.CFrame + Vector3.new(0, 3.5, 0)

                local t0 = os.clock()
                while MyFloor() ~= nextN and os.clock() - t0 < 1.5 and run == goRun do task.wait() end
                if MyFloor() ~= nextN and remote and run == goRun then
                    local ok, res = pcall(remote.InvokeServer, remote, nextN)
                    log("Event", "EnterFloor(" .. nextN .. ") -> " .. tostring(ok) .. " " .. tostring(res))
                    t0 = os.clock()
                    while MyFloor() ~= nextN and os.clock() - t0 < 2 and run == goRun do task.wait() end
                    if MyFloor() ~= nextN then
                        goStatus = "server didn't accept floor " .. nextN
                        log("Warning", goStatus)
                        break
                    end
                end
                task.wait(settings.GoDelay)
            end
        end)
    end

    tab:Add(function() goRun = goRun + 1 end)

    -- Remove effects ----------------------------------------------------------------------

    local savedLighting
    local hiddenParts = {} -- [part] = {CanCollide, Transparency}
    local mutedEmitters = {} -- [emitter] = true

    local function ApplyVisuals()
        if settings.NoVisuals then
            if not savedLighting then
                savedLighting = {FogStart = Lighting.FogStart, FogEnd = Lighting.FogEnd, effects = {}}
            end
            Lighting.FogStart, Lighting.FogEnd = 1e5, 1e5
            for _, e in ipairs(Lighting:GetChildren()) do
                if e:IsA("Atmosphere") then
                    if savedLighting.effects[e] == nil then savedLighting.effects[e] = e.Density end
                    e.Density = 0
                elseif e:IsA("PostEffect") then
                    if savedLighting.effects[e] == nil then savedLighting.effects[e] = e.Enabled end
                    e.Enabled = false
                end
            end
            for _, e in ipairs(Workspace.CurrentCamera:GetChildren()) do
                if e:IsA("PostEffect") then
                    if savedLighting.effects[e] == nil then savedLighting.effects[e] = e.Enabled end
                    e.Enabled = false
                end
            end
        elseif savedLighting then
            Lighting.FogStart, Lighting.FogEnd = savedLighting.FogStart, savedLighting.FogEnd
            for e, v in pairs(savedLighting.effects) do
                pcall(function()
                    if e:IsA("Atmosphere") then e.Density = v else e.Enabled = v end
                end)
            end
            savedLighting = nil
        end
    end

    local function IsEffectThing(d)
        return d:IsA("ParticleEmitter") or (d:IsA("BasePart") and HasWord(d.Name, EFFECT_WORDS))
            or (d:IsA("BasePart") and d.Parent and HasWord(d.Parent.Name, EFFECT_WORDS))
    end

    local function ApplyPhysical()
        if settings.NoPhysical then
            local roots = {Workspace.CurrentCamera}
            local here = MyFloor()
            for _, n in ipairs(here and {here - 1, here, here + 1} or {}) do
                local f = FloorModel(n)
                if f then table.insert(roots, f) end
            end
            for _, child in ipairs(Workspace:GetChildren()) do
                if HasWord(child.Name, EFFECT_WORDS) then table.insert(roots, child) end
            end
            for _, r in ipairs(roots) do
                for _, d in ipairs(r:GetDescendants()) do
                    if d:IsA("ParticleEmitter") then
                        if d.Enabled then mutedEmitters[d] = true d.Enabled = false end
                    elseif IsEffectThing(d) and not hiddenParts[d] then
                        hiddenParts[d] = {d.CanCollide, d.Transparency}
                        d.CanCollide = false
                        d.Transparency = 1
                    end
                end
            end
            -- Anything pushing your character that isn't the game's normal movement.
            local char = LocalPlayer.Character
            if char then
                for _, d in ipairs(char:GetDescendants()) do
                    if d:IsA("BodyVelocity") or d:IsA("BodyForce") or d:IsA("BodyPosition") or d:IsA("VectorForce")
                        or d:IsA("LinearVelocity") or d:IsA("BodyThrust") then
                        if not d.Name:find("Dawn") then d:Destroy() end
                    end
                end
            end
        else
            for d, old in pairs(hiddenParts) do
                pcall(function() d.CanCollide, d.Transparency = old[1], old[2] end)
            end
            for e in pairs(mutedEmitters) do pcall(function() e.Enabled = true end) end
            table.clear(hiddenParts)
            table.clear(mutedEmitters)
        end
    end

    tab:Add(function()
        settings.NoVisuals, settings.NoPhysical = false, false
        pcall(ApplyVisuals)
        pcall(ApplyPhysical)
    end)

    -- Block self-reported damage (experimental) --------------------------------------------
    -- If the client tells the server it got hurt (Remotes.Damage), this drops that message.

    local hookAlive = true
    tab:Add(function() hookAlive = false end)
    if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local damageRemote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Damage")
        local seen = 0
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            if hookAlive and self == damageRemote and getnamecallmethod() == "FireServer" then
                if seen < 20 then
                    seen = seen + 1
                    local args = {...}
                    local parts = {}
                    for i = 1, select("#", ...) do parts[i] = tostring(args[i]) end
                    task.defer(log, "Event", (settings.BlockDamage and "Blocked" or "Saw") .. " Damage:FireServer("
                        .. table.concat(parts, ", ") .. ")")
                end
                if settings.BlockDamage then return nil end
            end
            return old(self, ...)
        end)
    end

    -- Floor types -------------------------------------------------------------------------
    -- The game picks types in a module; until that's mapped, types are learned from what
    -- each floor looks like when you're on it, and saved per floor.

    local function SeenType()
        local cc, tint = nil, nil
        for _, e in ipairs(Lighting:GetChildren()) do
            if e:IsA("ColorCorrectionEffect") and e.Enabled then cc = e end
        end
        if cc then tint = cc.TintColor end
        local snow, rain = false, false
        for _, d in ipairs(Workspace.CurrentCamera:GetDescendants()) do
            if d:IsA("ParticleEmitter") and d.Enabled then
                local n = (d.Name .. " " .. (d.Parent and d.Parent.Name or "")):lower()
                if n:find("snow") then snow = true elseif n:find("rain") then rain = true end
            end
        end
        local red = tint and tint.R > 0.8 and tint.G < 0.6 and tint.B < 0.6
        local dark = Lighting.Brightness < 0.4 or (Lighting.ClockTime < 5 or Lighting.ClockTime > 19)
        if red and rain then return "Calamity" end
        if red and dark then return "Death" end
        if red then return "Nightmare" end
        if snow then return "Snow" end
        if rain then return "Rain" end
        if dark then return "Dark" end
        return "Normal"
    end

    local typeFn -- from the game's Config module if one can be found
    task.spawn(function()
        local ok, config = pcall(function() return require(ReplicatedStorage.Shared.Config) end)
        if ok and type(config) == "table" then
            for k, v in pairs(config) do
                if type(v) == "function" and tostring(k):lower():find("type") then
                    local okCall, res = pcall(v, 1)
                    if okCall and type(res) == "string" then
                        typeFn = v
                        log("Event", "Floor types from Config." .. tostring(k))
                        break
                    end
                end
            end
        end
    end)

    local function TypeOf(n)
        if not n then return "?" end
        if typeFn then
            local ok, res = pcall(typeFn, n)
            if ok and res then return tostring(res) end
        end
        local learned = settings.FloorTypes[tostring(n)]
        if learned then return learned end
        if n == 0 then return "Floor 0" end
        if n < 0 then return "Basement?" end
        return "? (not visited)"
    end

    local lastLearn = 0
    local function LearnType()
        local here = MyFloor()
        if not here or os.clock() - lastLearn < 2 then return end
        lastLearn = os.clock()
        if settings.NoVisuals then return end -- our own changes would confuse it
        local t = SeenType()
        if settings.FloorTypes[tostring(here)] ~= t then
            settings.FloorTypes[tostring(here)] = t
            Save()
        end
    end

    -- Stats panel -------------------------------------------------------------------------

    local statsPanel, statsText
    local function UpdateStats()
        if not settings.Stats then
            if statsPanel then statsPanel.Visible = false end
            return
        end
        if not statsPanel or not statsPanel.Parent then
            statsPanel = Window("DreamStats", "Dream", UDim2.fromOffset(210, 0), "StatsPos")
            statsPanel.AutomaticSize = Enum.AutomaticSize.Y
            if not (settings.StatsPos and settings.StatsPos.X) then
                statsPanel.AnchorPoint = Vector2.new(1, 0)
                statsPanel.Position = UDim2.new(1, -12, 0, 60)
            end
            local pad = Instance.new("UIPadding", statsPanel)
            pad.PaddingBottom = UDim.new(0, 8)
            statsText = Label(statsPanel, UDim2.new(1, -20, 0, 0), Enum.Font.Gotham, 13)
            statsText.Position = UDim2.fromOffset(10, 26)
            statsText.AutomaticSize = Enum.AutomaticSize.Y
            statsText.RichText = true
        end
        statsPanel.Visible = true
        local here = MyFloor()
        local floor = here and FloorModel(here)
        local nameValue = floor and floor:FindFirstChild("FloorName", true)
        local lines = {
            string.format("<b>Floor</b>  %s", tostring(here or "?")),
            string.format("<b>Type</b>  %s", TypeOf(here)),
            string.format("<b>Next</b>  %s", here and TypeOf(here + 1) or "?"),
        }
        if nameValue and nameValue.Value ~= "" then
            table.insert(lines, string.format("<b>Name</b>  %s", nameValue.Value:gsub("[<>&]", "")))
        end
        if goStatus ~= "idle" then table.insert(lines, "<font color=\"#aaaaaa\">" .. goStatus .. "</font>") end
        statsText.Text = table.concat(lines, "\n")
    end


    -- Main loop ---------------------------------------------------------------------------

    local acc, slow = 0, 0
    local loop = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        slow = slow + dt
        if acc < 0.15 then return end
        acc = 0
        local origin = MyPos()
        pcall(UpdateOpenPanel)
        pcall(UpdateNearbyList)
        pcall(UpdateNoteEsp, origin)
        pcall(UpdateEntityEsp, origin)
        pcall(UpdateSuggestions)
        pcall(UpdateStats)
        pcall(UpdateSpots)
        if slow >= 0.5 then
            slow = 0
            pcall(ApplyVisuals)
            pcall(ApplyPhysical)
            pcall(LearnType)
        end
    end)
    tab:Add(function() loop:Disconnect() end)

    -- UI -----------------------------------------------------------------------------------

    local notesSection = ui.Section(list, "Notes", 1, "Dream.Notes", true)
    ui.Toggle(notesSection, "Uncensored panel when you open a note", settings, "OpenPanel", 1, Save)
    ui.Toggle(notesSection, "Show image notes as pictures", settings, "ShowImages", 2, Save)
    ui.Toggle(notesSection, "Nearby notes list", settings, "NotePanel", 3, Save)
    ui.Slider(notesSection, "Notes in list", settings, "PanelCount", 4, {Min = 3, Max = 40}, Save)
    ui.Slider(notesSection, "List range (studs)", settings, "PanelRange", 5, {Min = 10, Max = 400}, Save)
    ui.Button(notesSection, "Reset panel positions", 6, function()
        settings.PanelPos, settings.ListPos, settings.StatsPos = {}, {}, {}
        Save()
        for _, p in ipairs({openPanel, listPanel, statsPanel}) do if p then p:Destroy() end end
    end)
    ui.Label(notesSection, "Drag panels by their title. Only notes on loaded floors exist on your side.",
        7, {Faded = true, Height = 30})

    local espSection = ui.Section(list, "Note ESP", 2, "Dream.NoteEsp", true)
    ui.Toggle(espSection, "Mark the targeted note (pink)", settings, "NoteEsp", 1, Save)
    ui.Button(espSection, "Target the note I last opened", 2, function()
        if lastOpened then
            settings.NoteTarget = lastOpened.Name
            Save()
            log("Event", "Targeting note " .. lastOpened.Name)
        else
            log("Warning", "Open a note first")
        end
    end)
    ui.Button(espSection, "Target the nearest note", 3, function()
        local origin, best, bestD = MyPos(), nil, math.huge
        for model in pairs(notes) do
            local p = model.Parent and PartOf(model)
            if p and (p.Position - origin).Magnitude < bestD then best, bestD = model, (p.Position - origin).Magnitude end
        end
        if best then settings.NoteTarget = best.Name Save() log("Event", "Targeting note " .. best.Name) end
    end)
    ui.Button(espSection, "Clear target", 4, function() settings.NoteTarget = "" Save() end)
    ui.Toggle(espSection, "Mark every note in range (the bright one)", settings, "AllNotesEsp", 5, Save)
    ui.Slider(espSection, "Every-note range", settings, "NoteRange", 6, {Min = 10, Max = 400}, Save)
    ui.Label(espSection, "Typing s<noteId> in the console also targets that note.", 7, {Faded = true, Height = 20})

    local worldSection = ui.Section(list, "ESP", 3, "Dream.Esp", true)
    ui.Toggle(worldSection, "Entities (red): spiders, cats, shadows, anything with a humanoid", settings, "EntityEsp", 1, Save)
    ui.Toggle(worldSection, "Items (green): keys, clocks, lecterns, computers", settings, "ItemEsp", 2, Save)
    ui.Toggle(worldSection, "Note placement spots (green = the game would accept a note)", settings, "SpotEsp", 3, Save)
    ui.Choice(worldSection, "Note size", settings, "SpotSize", 4, {"M", "L"}, Save)
    ui.Slider(worldSection, "Spot search range", settings, "SpotRange", 5, {Min = 5, Max = 80}, Save)
    ui.Slider(worldSection, "Max spots shown", settings, "SpotMax", 6, {Min = 10, Max = 400}, Save)

    local floorSection = ui.Section(list, "Floors", 4, "Dream.Floors", true)
    ui.Toggle(floorSection, "Stats panel (floor, type, next type)", settings, "Stats", 1, Save)
    ui.Slider(floorSection, "Go to floor", settings, "GoFloor", 2, {Min = -50, Max = 1000, TypeMin = -3623, TypeMax = 10000}, Save)
    ui.Slider(floorSection, "Seconds per floor", settings, "GoDelay", 3, {Min = 0.1, Max = 2, Step = 0.05}, Save)
    ui.Button(floorSection, "Go", 4, function() GoToFloor(math.floor(settings.GoFloor)) end)
    ui.Button(floorSection, "Stop", 5, function() goRun = goRun + 1 goStatus = "stopped" end)
    ui.Label(floorSection, "Steps one floor at a time (floors only exist near you). Types show once you've "
        .. "been on a floor; they're saved, so they fill in over time.", 6, {Faded = true, Height = 44})

    local fxSection = ui.Section(list, "Effects & safety", 5, "Dream.Effects", true)
    ui.Toggle(fxSection, "Remove visual effects (fog, tint, blur, darkness)", settings, "NoVisuals", 1, Save)
    ui.Toggle(fxSection, "Remove physical effects (snow, rain, particles, pushes)", settings, "NoPhysical", 2, Save)
    ui.Toggle(fxSection, "Block self-reported damage (experimental)", settings, "BlockDamage", 3, Save)
    ui.Label(fxSection, "Damage block only works if your client is the one telling the server you got hurt. "
        .. "Either way it logs what it sees, so get hit once and send me the log.", 4, {Faded = true, Height = 44})

    local toolsSection = ui.Section(list, "Console & research", 6, "Dream.Tools", true)
    ui.Button(toolsSection, "Open / close console", 1, ToggleConsole)
    ui.Toggle(toolsSection, "Console autocomplete (Tab to accept)", settings, "Autocomplete", 2, Save)
    ui.Button(toolsSection, "Clear console history", 3, function() settings.ConsoleHistory = {} Save() end)
    ui.Button(toolsSection, "Save game code (floor types, events, console)", 4, function()
        if type(decompile) ~= "function" then log("Error", "Executor has no decompile") return end
        local out = {}
        local function add(inst)
            if not inst then return end
            local all = inst:GetDescendants()
            table.insert(all, 1, inst)
            for _, s in ipairs(all) do
                if s:IsA("LuaSourceContainer") then
                    local ok, src = pcall(decompile, s)
                    table.insert(out, ("-- ==== %s ====\n%s\n"):format(s:GetFullName(), ok and src or ("-- failed: " .. tostring(src))))
                end
            end
        end
        local shared = ReplicatedStorage:FindFirstChild("Shared")
        local client = ReplicatedStorage:FindFirstChild("Client")
        add(shared and shared:FindFirstChild("Config"))
        add(client and client:FindFirstChild("LocalData"))
        add(client and client:FindFirstChild("Events"))
        add(LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("CurrentFloorRecorder"))
        add(LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("LocalScript"))
        local path = Dawn.Storage.WriteText("Dumps/Dream Code 2 " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt",
            table.concat(out, "\n"))
        log("Event", "Saved " .. #out .. " scripts to " .. tostring(path))
    end)
    ui.Label(toolsSection, "Typed lines go to the server, except c<text> (console chat) and s<noteId> "
        .. "(highlight a note).", 5, {Faded = true, Height = 30})

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "ADreamYouveHadBefore",
            Keywords = {"Note", "Floor", "Spider", "Shadow", "Clock", "Console", "Lectern", "Key", "Damage"}
        }))
    end
end
