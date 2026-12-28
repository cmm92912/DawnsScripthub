-- Dawn's Scriptbase
-- Universal/chams.lua
--
-- Dawn chams: Highlight-like chams with no limit on how many exist.
-- Roblox only draws 31 Highlights at once, and nothing drawn from a script can copy a
-- Highlight exactly (Roblox draws its outline inside the 3D renderer). So:
--
--   Hybrid (default): the 31 closest chams ARE real Roblox Highlights, so they look exactly
--     like Roblox's. Everything past that is drawn by Dawn (below). As things move, the
--     closest 31 are re-picked twice a second.
--   Dawn: everything is drawn by Dawn.
--
-- How Dawn draws one: two full-screen ViewportFrames that look through the game's camera.
--   * fill layer: a copy of every visible part, flat colour (no lighting, no textures)
--   * outline layer: the same copy grown by a fixed number of PIXELS on screen (the grow
--     is worked out from the distance every frame), behind the fill
-- Copies keep the real meshes, so shapes match. ViewportFrames are GUI, so they're always
-- on top (like DepthMode AlwaysOnTop). One difference can't be avoided: inside the outline
-- you see the fill over the outline colour, not over the world.
-- Chams with different transparencies get their own pair of layers, so they don't share one.
--
-- Usage (same shape as a Highlight):
--   local Chams = Fetch("Universal/chams.lua")(screenParent)
--   local h = Chams.new(model)
--   h.FillColor = Color3...; h.OutlineColor = ...; h.FillTransparency = 0.5
--   h.OutlineTransparency = 0; h.Enabled = true; h:Destroy()
--   Chams.SetMode("Hybrid" | "Dawn")

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OUTLINE_PX = 2.5       -- outline width on screen, like a Highlight's
local REAL_LIMIT = 31        -- Roblox's Highlight limit
local REPICK_EVERY = 0.5     -- seconds between choosing which chams are real Highlights

return function(screenParent)
    local Chams = {}
    local mode = "Hybrid"

    local gui, conn
    local layers = {} -- [key] = {Fill, Outline, FillWorld, OutlineWorld}
    local entries = {} -- [proxy] = entry
    local count = 0
    local lastPick = 0

    local function Setup()
        if gui and gui.Parent then return end
        gui = Instance.new("ScreenGui")
        gui.Name = "DawnsChams"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = -2
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.Parent = screenParent
        layers = {}
    end

    local function Viewport(name, order, transparency)
        local v = Instance.new("ViewportFrame")
        v.Name = name
        v.BackgroundTransparency = 1
        v.Size = UDim2.fromScale(1, 1)
        -- flat colour: full ambient, no directional light
        v.Ambient = Color3.new(1, 1, 1)
        v.LightColor = Color3.new(0, 0, 0)
        v.LightDirection = Vector3.new(0, -1, 0)
        v.ImageTransparency = transparency
        v.ZIndex = order
        v.CurrentCamera = Workspace.CurrentCamera
        v.Parent = gui
        local world = Instance.new("WorldModel")
        world.Parent = v
        return v, world
    end

    local layerOrder = 0
    local function Layer(fillT, outlineT)
        local key = ("%.3f|%.3f"):format(fillT, outlineT)
        local l = layers[key]
        if l and l.Fill.Parent then return l end
        layerOrder = layerOrder + 2
        local outline, outlineWorld = Viewport("Outline " .. key, layerOrder, outlineT)
        local fill, fillWorld = Viewport("Fill " .. key, layerOrder + 1, fillT)
        l = {Fill = fill, Outline = outline, FillWorld = fillWorld, OutlineWorld = outlineWorld}
        layers[key] = l
        return l
    end

    -- A visual-only copy of one part: same shape and mesh, nothing else.
    -- R6 bodies get their shape from CharacterMesh objects on the character, not on the part,
    -- so a plain copy of the limb is just a box. Rebuild that shape as a SpecialMesh.
    local BODY_PART = {
        Head = Enum.BodyPart.Head, Torso = Enum.BodyPart.Torso,
        ["Left Arm"] = Enum.BodyPart.LeftArm, ["Right Arm"] = Enum.BodyPart.RightArm,
        ["Left Leg"] = Enum.BodyPart.LeftLeg, ["Right Leg"] = Enum.BodyPart.RightLeg,
    }

    local function CharacterMeshFor(part)
        local bodyPart = BODY_PART[part.Name]
        local model = part.Parent
        if not bodyPart or not model then return nil end
        for _, c in ipairs(model:GetChildren()) do
            if c:IsA("CharacterMesh") and c.BodyPart == bodyPart and c.MeshId ~= 0 then return c end
        end
    end

    local function CopyPart(part)
        local ok, copy = pcall(function()
            local archivable = part.Archivable
            part.Archivable = true
            local c = part:Clone()
            part.Archivable = archivable
            return c
        end)
        if not ok or not copy then return nil end
        for _, d in ipairs(copy:GetChildren()) do
            if not (d:IsA("SpecialMesh") or d:IsA("BlockMesh") or d:IsA("CylinderMesh")) then
                d:Destroy()
            end
        end
        copy.Anchored = true
        copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
        copy.CastShadow = false
        copy.Material = Enum.Material.SmoothPlastic
        copy.Reflectance = 0
        copy.Transparency = 0
        if copy:IsA("MeshPart") then pcall(function() copy.TextureID = "" end) end
        local mesh = copy:FindFirstChildOfClass("SpecialMesh")
        if mesh then mesh.TextureId = "" end
        if not mesh and not copy:IsA("MeshPart") then
            local cm = CharacterMeshFor(part)
            if cm then
                local sm = Instance.new("SpecialMesh")
                sm.MeshType = Enum.MeshType.FileMesh
                sm.MeshId = "rbxassetid://" .. tostring(cm.MeshId)
                sm.Parent = copy
            end
        end
        return copy
    end

    -- Grow the outline copy by `pad` studs on every side, per axis, so it hugs the shape.
    local function Grow(pair, pad)
        local s = pair.Size
        local factor = Vector3.new(
            (s.X + pad * 2) / math.max(s.X, 0.01),
            (s.Y + pad * 2) / math.max(s.Y, 0.01),
            (s.Z + pad * 2) / math.max(s.Z, 0.01))
        if pair.Mesh then
            pair.Mesh.Scale = pair.MeshScale * factor
        else
            pair.Outline.Size = s * factor
        end
    end

    local function Visible(part)
        return part.Transparency < 0.99 and part.Name ~= "HumanoidRootPart"
    end

    local function ClearCopies(entry)
        for _, pair in ipairs(entry.Parts) do
            pair.Fill:Destroy()
            pair.Outline:Destroy()
        end
        table.clear(entry.Parts)
    end

    local function Rebuild(entry)
        ClearCopies(entry)
        local adornee = entry.Adornee
        if not adornee or not adornee.Parent then return end
        local layer = Layer(entry.FillTransparency, entry.OutlineTransparency)
        entry.Layer = layer
        local list = adornee:IsA("BasePart") and {adornee} or adornee:GetDescendants()
        for _, part in ipairs(list) do
            if part:IsA("BasePart") and Visible(part) then
                local fill = CopyPart(part)
                local outline = fill and CopyPart(part)
                if fill and outline then
                    fill.Color = entry.FillColor
                    outline.Color = entry.OutlineColor
                    fill.Parent = layer.FillWorld
                    outline.Parent = layer.OutlineWorld
                    local mesh = outline:FindFirstChildOfClass("SpecialMesh")
                    table.insert(entry.Parts, {
                        Part = part, Fill = fill, Outline = outline, Size = part.Size,
                        Mesh = mesh, MeshScale = mesh and mesh.Scale, Pad = -1,
                    })
                end
            end
        end
        entry.Dirty = false
    end

    -- Real Highlight, for the closest REAL_LIMIT chams in Hybrid mode.
    local function SetReal(entry, real)
        if real then
            ClearCopies(entry)
            entry.Dirty = true
            if not entry.Highlight then
                local h = Instance.new("Highlight")
                h.Name = "DawnCham"
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.Parent = gui
                entry.Highlight = h
            end
            local h = entry.Highlight
            h.Adornee = entry.Adornee
            h.FillColor = entry.FillColor
            h.OutlineColor = entry.OutlineColor
            h.FillTransparency = entry.FillTransparency
            h.OutlineTransparency = entry.OutlineTransparency
            h.Enabled = entry.Enabled
        elseif entry.Highlight then
            entry.Highlight:Destroy()
            entry.Highlight = nil
            entry.Dirty = true
        end
        entry.Real = real
    end

    local function ApplyLook(entry)
        if entry.Real and entry.Highlight then
            SetReal(entry, true)
            return
        end
        -- a new transparency means a different layer pair
        if entry.Layer and entry.LayerKey ~= ("%.3f|%.3f"):format(entry.FillTransparency, entry.OutlineTransparency) then
            entry.Dirty = true
        end
        entry.LayerKey = ("%.3f|%.3f"):format(entry.FillTransparency, entry.OutlineTransparency)
        local on = entry.Enabled
        for _, pair in ipairs(entry.Parts) do
            pair.Fill.Color = entry.FillColor
            pair.Outline.Color = entry.OutlineColor
            pair.Fill.Transparency = on and 0 or 1
            pair.Outline.Transparency = on and 0 or 1
        end
    end

    local function AdorneePosition(entry)
        local a = entry.Adornee
        if not a or not a.Parent then return nil end
        if a:IsA("BasePart") then return a.Position end
        local ok, pivot = pcall(a.GetPivot, a)
        return ok and pivot.Position or nil
    end

    local function Repick(cam)
        local list = {}
        for _, entry in pairs(entries) do
            if entry.Enabled and entry.Adornee then
                local pos = AdorneePosition(entry)
                if pos then
                    table.insert(list, {Entry = entry, D = (pos - cam.CFrame.Position).Magnitude})
                end
            end
        end
        table.sort(list, function(a, b) return a.D < b.D end)
        local want = {}
        if mode == "Hybrid" then
            for i = 1, math.min(REAL_LIMIT, #list) do want[list[i].Entry] = true end
        end
        for _, entry in pairs(entries) do
            local real = want[entry] == true
            if real ~= (entry.Real == true) then SetReal(entry, real) end
        end
    end

    local function Step()
        local cam = Workspace.CurrentCamera
        if not cam then return end
        for _, l in pairs(layers) do
            l.Fill.CurrentCamera = cam
            l.Outline.CurrentCamera = cam
        end

        if os.clock() - lastPick > REPICK_EVERY then
            lastPick = os.clock()
            Repick(cam)
        end

        -- studs per pixel at 1 stud away
        local viewHeight = math.max(cam.ViewportSize.Y, 1)
        local perStud = 2 * math.tan(math.rad(cam.FieldOfView) / 2) / viewHeight
        local camPos = cam.CFrame.Position

        for _, entry in pairs(entries) do
            if entry.Enabled and not entry.Real then
                if entry.Dirty then
                    Rebuild(entry)
                    ApplyLook(entry)
                end
                for _, pair in ipairs(entry.Parts) do
                    local part = pair.Part
                    if part.Parent then
                        local cf = part.CFrame
                        pair.Fill.CFrame = cf
                        pair.Outline.CFrame = cf
                        -- keep the outline OUTLINE_PX wide on screen
                        local pad = (cf.Position - camPos).Magnitude * perStud * OUTLINE_PX
                        if math.abs(pad - pair.Pad) > pair.Pad * 0.08 + 0.002 then
                            pair.Pad = pad
                            Grow(pair, pad)
                        end
                    else
                        entry.Dirty = true
                    end
                end
            end
        end
    end

    local function Start()
        Setup()
        if not conn then
            conn = RunService.RenderStepped:Connect(Step)
        end
    end

    local function StopIfEmpty()
        if count == 0 and conn then
            conn:Disconnect()
            conn = nil
        end
    end

    local META = {}

    function META.__index(proxy, key)
        if key == "Destroy" or key == "Remove" then
            return function()
                local entry = entries[proxy]
                if not entry then return end
                ClearCopies(entry)
                if entry.Highlight then entry.Highlight:Destroy() end
                for _, c in ipairs(entry.Conns) do c:Disconnect() end
                entries[proxy] = nil
                count = count - 1
                StopIfEmpty()
            end
        end
        local entry = rawget(proxy, "_entry")
        return entry and entry[key]
    end

    function META.__newindex(proxy, key, value)
        local entry = rawget(proxy, "_entry")
        if not entry or entries[proxy] == nil then return end
        if key == "Adornee" then
            entry.Adornee = value
            entry.Dirty = true
            if entry.Highlight then entry.Highlight.Adornee = value end
            for _, c in ipairs(entry.Conns) do c:Disconnect() end
            table.clear(entry.Conns)
            if value then
                table.insert(entry.Conns, value.DescendantAdded:Connect(function(d)
                    if d:IsA("BasePart") then entry.Dirty = true end
                end))
                table.insert(entry.Conns, value.DescendantRemoving:Connect(function(d)
                    if d:IsA("BasePart") then entry.Dirty = true end
                end))
            end
            lastPick = 0 -- re-pick soon
        elseif key == "FillColor" or key == "OutlineColor" or key == "FillTransparency"
            or key == "OutlineTransparency" or key == "Enabled" then
            if entry[key] ~= value then
                entry[key] = value
                if key == "Enabled" then lastPick = 0 end
                ApplyLook(entry)
            end
        else
            entry[key] = value
        end
    end

    -- Creates a Highlight-like object. Name/Parent/DepthMode are accepted and ignored.
    function Chams.new(adornee)
        Start()
        local entry = {
            Adornee = nil, Parts = {}, Conns = {}, Dirty = true, Real = false,
            Enabled = true, FillColor = Color3.new(1, 0.35, 0.35), OutlineColor = Color3.new(1, 1, 1),
            FillTransparency = 0.5, OutlineTransparency = 0,
        }
        local proxy = setmetatable({_entry = entry}, META)
        entries[proxy] = entry
        count = count + 1
        if adornee then proxy.Adornee = adornee end
        return proxy
    end

    function Chams.SetMode(newMode)
        mode = newMode == "Dawn" and "Dawn" or "Hybrid"
        lastPick = 0
    end

    function Chams.GetMode() return mode end
    function Chams.Count() return count end

    function Chams.Clear()
        for proxy in pairs(entries) do proxy:Destroy() end
    end

    function Chams.Destroy()
        Chams.Clear()
        if conn then conn:Disconnect() conn = nil end
        if gui then gui:Destroy() gui = nil end
    end

    return Chams
end
