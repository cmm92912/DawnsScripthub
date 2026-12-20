-- Dawn's Scriptbase
-- Games/A Dream Youve Had Before/gui.lua
--
-- From the dump (PlaceId 6209557373):
--   Floors stream in and out as Workspace.ActiveFloors.Floor<N>.
--   Notes are models (usually under Floor<N>.Notes) holding StringValues
--     Content (raw, uncensored), CensoredContent, Signed, and IntValue Date.
--     Image notes keep an asset id in Content and leave CensoredContent empty.
--   Placement checks live in ReplicatedStorage.Shared.ValidPositions (IsValid, IntersectsWall,
--     IntersectsNote, IsFloating, CheckHeight, LockToGrid, Rotation).
--   The in-game console is PlayerGui.Console (ConsoleLocal -> LocalCommands / CommandProcessor).
-- Nothing here fires remotes; everything is read-only on your side.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

local NOTE_COLOR = Color3.fromRGB(255, 235, 140)
local IMAGE_COLOR = Color3.fromRGB(140, 220, 255)
local ENTITY_COLOR = Color3.fromRGB(255, 70, 70)
local ITEM_COLOR = Color3.fromRGB(120, 255, 140)
local SPOT_COLOR = Color3.fromRGB(80, 255, 120)

-- Names (lowercase pieces) treated as entities / items when they show up in a floor.
local ENTITY_WORDS = {"spider", "shadow", "girl", "figure", "monster", "ghost", "giant", "creature",
    "smile", "stalker", "watcher", "thing", "entity", "nightmare", "eye", "hand", "cat"}
local ITEM_WORDS = {"key", "lectern", "computer", "clock", "tv"}

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("ADreamYouveHadBefore")
    local function Save() Dawn.GameConfig.Save() end

    ui.Defaults(settings, {
        NotePanel = false, PanelCount = 12, PanelRange = 80, ShowImages = true,
        NoteEsp = false, NoteRange = 60,
        EntityEsp = true, ItemEsp = false,
        SpotEsp = false, SpotRange = 25
    })

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "ADYHBMain")

    local function log(kind, msg)
        pcall(Dawn.Log, kind, "[Dream] " .. msg)
    end

    -- Shared drawing root ----------------------------------------------------------------

    local screen
    local function Holder()
        if not screen or not screen.Parent then
            screen = Instance.new("ScreenGui")
            screen.Name = "DawnsDreamEsp"
            screen.ResetOnSpawn = false
            screen.IgnoreGuiInset = true
            screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end
        return screen
    end

    local function Billboard(adornee, color, height)
        local b = Instance.new("BillboardGui")
        b.Name = "DawnsDreamTag"
        b.AlwaysOnTop = true
        b.LightInfluence = 0
        b.Size = UDim2.fromOffset(220, height or 30)
        b.Adornee = adornee
        b.Parent = Holder()

        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = UDim2.fromScale(1, 1)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 12
        t.TextWrapped = true
        t.TextColor3 = color
        t.TextStrokeTransparency = 0.3
        t.Parent = b
        return b, t
    end

    local function MyPos()
        local c = LocalPlayer.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        return r and r.Position or Workspace.CurrentCamera.CFrame.Position
    end

    local function Lower(s) return string.lower(tostring(s)) end

    local function HasWord(name, words)
        name = Lower(name)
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
        local p = model:FindFirstChild("Part") or model:FindFirstChild("MeshPart")
        if p and p:IsA("BasePart") then return p end
        return model:FindFirstChildWhichIsA("BasePart", true)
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
            Floor = FloorOf(model)
        }
    end

    local function DateText(unix)
        if not unix or unix == 0 then return "?" end
        local ok, s = pcall(os.date, "%m/%d/%y", unix)
        return ok and s or tostring(unix)
    end

    -- Note panel (side list, uncensored, images) ------------------------------------------

    local panel, scroller
    local rows = {}

    local function BuildPanel()
        panel = Instance.new("Frame")
        panel.Name = "DreamNotes"
        panel.AnchorPoint = Vector2.new(1, 0.5)
        panel.Position = UDim2.new(1, -12, 0.5, 0)
        panel.Size = UDim2.new(0, 300, 0.7, 0)
        panel.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
        panel.BackgroundTransparency = 0.15
        panel.BorderSizePixel = 0
        panel.Parent = Holder()
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)

        local title = Instance.new("TextLabel")
        title.BackgroundTransparency = 1
        title.Size = UDim2.new(1, -16, 0, 26)
        title.Position = UDim2.fromOffset(8, 4)
        title.Font = Enum.Font.GothamBold
        title.TextSize = 14
        title.TextColor3 = NOTE_COLOR
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.Text = "Nearby notes (uncensored)"
        title.Parent = panel

        scroller = Instance.new("ScrollingFrame")
        scroller.BackgroundTransparency = 1
        scroller.BorderSizePixel = 0
        scroller.Position = UDim2.fromOffset(6, 32)
        scroller.Size = UDim2.new(1, -12, 1, -38)
        scroller.ScrollBarThickness = 4
        scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
        scroller.CanvasSize = UDim2.new()
        scroller.Parent = panel

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 6)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = scroller
    end

    local function Row(i)
        local row = rows[i]
        if row then return row end

        local f = Instance.new("Frame")
        f.BackgroundColor3 = Color3.fromRGB(34, 34, 44)
        f.BorderSizePixel = 0
        f.Size = UDim2.new(1, -4, 0, 0)
        f.AutomaticSize = Enum.AutomaticSize.Y
        f.LayoutOrder = i
        f.Parent = scroller
        Instance.new("UICorner", f).CornerRadius = UDim.new(0, 6)
        local pad = Instance.new("UIPadding", f)
        pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 5), UDim.new(0, 5)
        pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
        local l = Instance.new("UIListLayout", f)
        l.Padding = UDim.new(0, 3)
        l.SortOrder = Enum.SortOrder.LayoutOrder

        local head = Instance.new("TextLabel")
        head.BackgroundTransparency = 1
        head.Size = UDim2.new(1, 0, 0, 14)
        head.Font = Enum.Font.GothamBold
        head.TextSize = 11
        head.TextColor3 = Color3.fromRGB(170, 170, 190)
        head.TextXAlignment = Enum.TextXAlignment.Left
        head.LayoutOrder = 1
        head.Parent = f

        local body = Instance.new("TextLabel")
        body.BackgroundTransparency = 1
        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.Font = Enum.Font.Gotham
        body.TextSize = 13
        body.TextWrapped = true
        body.TextColor3 = Color3.new(1, 1, 1)
        body.TextXAlignment = Enum.TextXAlignment.Left
        body.TextYAlignment = Enum.TextYAlignment.Top
        body.LayoutOrder = 2
        body.Parent = f

        local img = Instance.new("ImageLabel")
        img.BackgroundTransparency = 1
        img.Size = UDim2.new(1, 0, 0, 180)
        img.ScaleType = Enum.ScaleType.Fit
        img.LayoutOrder = 3
        img.Visible = false
        img.Parent = f

        row = {Frame = f, Head = head, Body = body, Image = img}
        rows[i] = row
        return row
    end

    local lastPanel = 0
    local function UpdatePanel()
        if not settings.NotePanel then
            if panel then panel.Visible = false end
            return
        end
        if not panel or not panel.Parent then BuildPanel() end
        panel.Visible = true

        if os.clock() - lastPanel < 0.5 then return end
        lastPanel = os.clock()

        local origin = MyPos()
        local found = {}
        for model in pairs(notes) do
            local part = model.Parent and PartOf(model)
            if part then
                local d = (part.Position - origin).Magnitude
                if d <= settings.PanelRange then
                    table.insert(found, {Model = model, Dist = d})
                end
            end
        end
        table.sort(found, function(a, b) return a.Dist < b.Dist end)

        local count = math.min(#found, settings.PanelCount)
        for i = 1, count do
            local entry = found[i]
            local info = NoteInfo(entry.Model)
            local row = Row(i)
            row.Frame.Visible = true
            local censoredFlag = (not info.Image and info.Censored ~= info.Text) and "  (censored in-game)" or ""
            row.Head.Text = string.format("F%s · %dm · %s · %s%s", info.Floor or "?", entry.Dist,
                info.Signed ~= "" and info.Signed or "unsigned", DateText(info.Date), censoredFlag)

            if info.Image then
                row.Body.Text = "[image " .. info.Text .. "]"
                row.Image.Visible = settings.ShowImages
                if settings.ShowImages then
                    row.Image.Image = "rbxthumb://type=Asset&id=" .. info.Text .. "&w=420&h=420"
                end
            else
                row.Body.Text = info.Text
                row.Image.Visible = false
            end
        end
        for i = count + 1, #rows do rows[i].Frame.Visible = false end
    end

    -- Note ESP + entity ESP ---------------------------------------------------------------

    local noteTags, entTags = {}, {}

    local function Sweep(tags, keep)
        for model, tag in pairs(tags) do
            if not keep[model] then
                tag.B:Destroy()
                if tag.H then tag.H:Destroy() end
                tags[model] = nil
            end
        end
    end

    local function UpdateNoteEsp(origin)
        local keep = {}
        if settings.NoteEsp then
            for model in pairs(notes) do
                local part = model.Parent and PartOf(model)
                if part and (part.Position - origin).Magnitude <= settings.NoteRange then
                    keep[model] = true
                    local tag = noteTags[model]
                    local info = NoteInfo(model)
                    if not tag then
                        local b, t = Billboard(part, info.Image and IMAGE_COLOR or NOTE_COLOR, 34)
                        tag = {B = b, T = t}
                        noteTags[model] = tag
                    end
                    local preview = info.Image and "[image]" or info.Text:sub(1, 40)
                    if not info.Image and #info.Text > 40 then preview = preview .. "…" end
                    tag.T.Text = preview .. "\n" .. (info.Signed ~= "" and info.Signed or "unsigned")
                end
            end
        end
        Sweep(noteTags, keep)
    end

    local function UpdateEntityEsp(origin)
        local keep = {}
        local chams = 0
        for model, kind in pairs(entities) do
            local want = (kind == "entity" and settings.EntityEsp) or (kind == "item" and settings.ItemEsp)
            local part = want and model.Parent and PartOf(model)
            if part then
                keep[model] = true
                local color = kind == "entity" and ENTITY_COLOR or ITEM_COLOR
                local tag = entTags[model]
                if not tag then
                    local b, t = Billboard(part, color, 28)
                    b.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
                    tag = {B = b, T = t}
                    if chams < 25 then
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
        Sweep(entTags, keep)
    end

    -- Note placement spots ---------------------------------------------------------------
    -- Rough check until the game's own ValidPositions code is read: cast rays out from you
    -- at chest height, and mark wall hits that are flat and not within 2.5 studs of a note.

    local spotDots = {}
    local lastSpots = 0
    local function ClearSpots()
        for _, d in ipairs(spotDots) do d:Destroy() end
        table.clear(spotDots)
    end

    local function NearNote(pos)
        for model in pairs(notes) do
            local p = model.Parent and PartOf(model)
            if p and (p.Position - pos).Magnitude < 2.5 then return true end
        end
        return false
    end

    local function UpdateSpots()
        if not settings.SpotEsp then
            if #spotDots > 0 then ClearSpots() end
            return
        end
        if os.clock() - lastSpots < 1 then return end
        lastSpots = os.clock()
        ClearSpots()

        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not root then return end

        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {char, Holder()}

        for _, height in ipairs({0.5, 2}) do
            for i = 0, 47 do
                local a = i / 48 * math.pi * 2
                local dir = Vector3.new(math.cos(a), 0, math.sin(a)) * settings.SpotRange
                local hit = Workspace:Raycast(root.Position + Vector3.new(0, height, 0), dir, params)
                if hit and math.abs(hit.Normal.Y) < 0.2 and not NearNote(hit.Position) then
                    local dot = Instance.new("Part")
                    dot.Name = "DawnsDreamSpot"
                    dot.Anchored, dot.CanCollide, dot.CanQuery, dot.CanTouch = true, false, false, false
                    dot.Size = Vector3.new(0.6, 0.6, 0.1)
                    dot.Material = Enum.Material.Neon
                    dot.Color = SPOT_COLOR
                    dot.Transparency = 0.25
                    dot.CFrame = CFrame.lookAt(hit.Position + hit.Normal * 0.06, hit.Position + hit.Normal)
                    dot.Parent = Workspace.CurrentCamera
                    table.insert(spotDots, dot)
                end
            end
        end
    end
    tab:Add(ClearSpots)

    -- Main loop ---------------------------------------------------------------------------

    local acc = 0
    local loop = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.2 then return end
        acc = 0
        local origin = MyPos()
        pcall(UpdatePanel)
        pcall(UpdateNoteEsp, origin)
        pcall(UpdateEntityEsp, origin)
        pcall(UpdateSpots)
    end)
    tab:Add(function() loop:Disconnect() end)

    -- UI -----------------------------------------------------------------------------------

    local notesSection = ui.Section(list, "Notes", 1, "Dream.Notes", true)
    ui.Toggle(notesSection, "Side panel: nearby notes, uncensored", settings, "NotePanel", 1, Save)
    ui.Toggle(notesSection, "Show image notes as pictures", settings, "ShowImages", 2, Save)
    ui.Slider(notesSection, "Notes in panel", settings, "PanelCount", 3, {Min = 3, Max = 40}, Save)
    ui.Slider(notesSection, "Panel range (studs)", settings, "PanelRange", 4, {Min = 10, Max = 400}, Save)
    ui.Toggle(notesSection, "Note ESP (preview + signer above each note)", settings, "NoteEsp", 5, Save)
    ui.Slider(notesSection, "Note ESP range", settings, "NoteRange", 6, {Min = 10, Max = 400}, Save)
    ui.Label(notesSection, "Only notes on loaded floors exist on your side, so the panel fills as you walk.",
        7, {Faded = true, Height = 30})

    local espSection = ui.Section(list, "ESP", 2, "Dream.Esp", true)
    ui.Toggle(espSection, "Entities (red): spiders, shadows, anything with a humanoid", settings, "EntityEsp", 1, Save)
    ui.Toggle(espSection, "Items (green): keys, clocks, lecterns, computers", settings, "ItemEsp", 2, Save)
    ui.Toggle(espSection, "Note placement spots (green dots on free wall)", settings, "SpotEsp", 3, Save)
    ui.Slider(espSection, "Spot search range", settings, "SpotRange", 4, {Min = 5, Max = 60}, Save)
    ui.Label(espSection, "Placement spots are a first guess (free wall, no note within 2.5 studs). Press "
        .. "'Save game code' below and send me the file so I can match the game's real rules.",
        5, {Faded = true, Height = 44})

    local toolsSection = ui.Section(list, "Console & research", 3, "Dream.Tools", true)

    local function ConsoleGui()
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        return pg and pg:FindFirstChild("Console")
    end

    ui.Button(toolsSection, "Toggle in-game console", 1, function()
        local c = ConsoleGui()
        if not c then log("Warning", "No Console gui found in PlayerGui") return end
        c.Enabled = not c.Enabled
        for _, f in ipairs(c:GetChildren()) do
            if f:IsA("GuiObject") then f.Visible = c.Enabled end
        end
        log("Event", "Console " .. (c.Enabled and "shown" or "hidden"))
    end)

    ui.Button(toolsSection, "Save game code (console, notes, placement)", 2, function()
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
        add(ConsoleGui())
        add(ReplicatedStorage:FindFirstChild("Shared") and ReplicatedStorage.Shared:FindFirstChild("ValidPositions"))
        local client = ReplicatedStorage:FindFirstChild("Client")
        add(client and client:FindFirstChild("Modules") and client.Modules:FindFirstChild("NoteEditor"))
        local path = Dawn.Storage.WriteText("Dumps/Dream Code " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt",
            table.concat(out, "\n"))
        log("Event", "Saved " .. #out .. " scripts to " .. tostring(path))
    end)

    ui.Label(toolsSection, "The game has its own console (one badge needs it). Use the button to show it, and "
        .. "'Save game code' so I can list every command.", 3, {Faded = true, Height = 44})

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "ADreamYouveHadBefore",
            Keywords = {"Note", "Floor", "Spider", "Shadow", "Clock", "Console", "Lectern", "Key"}
        }))
    end
end
