-- Dawn's Scriptbase
-- Universal/chams.lua
--
-- Dawn chams: a 1:1 stand-in for Roblox Highlights with no limit on how many exist.
-- Roblox only draws ~31 Highlights at once. These are drawn with two full-screen
-- ViewportFrames looking through the same camera as the game:
--   * fill layer:    a copy of every part of the model, flat-coloured, see-through
--   * outline layer: the same copy, very slightly larger, solid colour, behind the fill
-- Because ViewportFrames are GUI, they always draw on top of the world (like AlwaysOnTop).
-- Copies keep the real meshes, so shapes match exactly; their CFrames follow the real
-- parts every frame.
--
-- Usage (same shape as a Highlight):
--   local Chams = Fetch("Universal/chams.lua")(screenParent)
--   local h = Chams.new(model)
--   h.FillColor = Color3...; h.OutlineColor = ...; h.FillTransparency = 0.5
--   h.OutlineTransparency = 0; h.Enabled = true; h:Destroy()

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OUTLINE_SCALE = 1.06 -- how much bigger the outline copy is
local OUTLINE_PAD = 0.12   -- plus a flat amount, so thin parts still get an edge

return function(screenParent)
    local Chams = {}

    local gui, fillView, outlineView, fillWorld, outlineWorld, conn
    local entries = {} -- [proxy] = entry
    local count = 0

    local function Viewport(name, order)
        local v = Instance.new("ViewportFrame")
        v.Name = name
        v.BackgroundTransparency = 1
        v.Size = UDim2.fromScale(1, 1)
        v.Ambient = Color3.new(1, 1, 1)
        v.LightColor = Color3.new(0, 0, 0)
        v.LightDirection = Vector3.new(0, -1, 0)
        v.ZIndex = order
        v.Parent = gui
        local world = Instance.new("WorldModel")
        world.Parent = v
        return v, world
    end

    local function Setup()
        if gui and gui.Parent then return end
        gui = Instance.new("ScreenGui")
        gui.Name = "DawnsChams"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = -2
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.Parent = screenParent
        outlineView, outlineWorld = Viewport("Outline", 1)
        fillView, fillWorld = Viewport("Fill", 2)
    end

    -- A visual-only copy of one part: same shape and mesh, nothing else.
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
            -- keep only what shapes the part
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
        return copy
    end

    local function Grow(copy, part)
        local s = part.Size
        local mesh = copy:FindFirstChildOfClass("SpecialMesh")
        if mesh then
            mesh.Scale = mesh.Scale * OUTLINE_SCALE + Vector3.new(OUTLINE_PAD, OUTLINE_PAD, OUTLINE_PAD) / math.max(s.Magnitude, 0.1)
        else
            copy.Size = s * OUTLINE_SCALE + Vector3.new(OUTLINE_PAD, OUTLINE_PAD, OUTLINE_PAD)
        end
    end

    local function Visible(part)
        -- Skip the things a Highlight wouldn't show: invisible parts and the root part.
        return part.Transparency < 0.99 and part.Name ~= "HumanoidRootPart"
    end

    local function Rebuild(entry)
        for _, pair in ipairs(entry.Parts) do
            pair.Fill:Destroy()
            pair.Outline:Destroy()
        end
        table.clear(entry.Parts)
        local adornee = entry.Adornee
        if not adornee or not adornee.Parent then return end
        local list = adornee:IsA("BasePart") and {adornee} or adornee:GetDescendants()
        for _, part in ipairs(list) do
            if part:IsA("BasePart") and Visible(part) then
                local fill = CopyPart(part)
                local outline = fill and CopyPart(part)
                if fill and outline then
                    Grow(outline, part)
                    fill.Color = entry.FillColor
                    outline.Color = entry.OutlineColor
                    fill.Transparency = 0
                    outline.Transparency = 0
                    fill.Parent = fillWorld
                    outline.Parent = outlineWorld
                    table.insert(entry.Parts, {Part = part, Fill = fill, Outline = outline})
                end
            end
        end
        entry.Dirty = false
    end

    -- Copies are solid; see-through-ness is applied to each whole layer (ViewportFrame
    -- ImageTransparency), so overlapping parts don't stack into darker patches.
    local function ApplyLook(entry)
        local on = entry.Enabled
        for _, pair in ipairs(entry.Parts) do
            pair.Fill.Color = entry.FillColor
            pair.Outline.Color = entry.OutlineColor
            pair.Fill.Transparency = on and 0 or 1
            pair.Outline.Transparency = on and 0 or 1
        end
        if fillView then
            fillView.ImageTransparency = entry.FillTransparency
            -- The outline layer sits under the fill; keep its middle from hiding the player
            -- as much as possible by matching the fill's see-through-ness when the fill is light.
            outlineView.ImageTransparency = math.max(entry.OutlineTransparency, entry.FillTransparency * 0.6)
        end
    end

    local function Step()
        local cam = Workspace.CurrentCamera
        if not cam then return end
        fillView.CurrentCamera = cam
        outlineView.CurrentCamera = cam
        for _, entry in pairs(entries) do
            if entry.Enabled then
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
                for _, pair in ipairs(entry.Parts) do
                    pair.Fill:Destroy()
                    pair.Outline:Destroy()
                end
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
        elseif key == "FillColor" or key == "OutlineColor" or key == "FillTransparency"
            or key == "OutlineTransparency" or key == "Enabled" then
            if entry[key] ~= value then
                entry[key] = value
                if key == "Enabled" and value and entry.Dirty then
                    -- built on the next frame
                else
                    ApplyLook(entry)
                end
            end
        else
            entry[key] = value
        end
    end

    -- Creates a Highlight-like object. Name/Parent/DepthMode are accepted and ignored.
    function Chams.new(adornee)
        Start()
        local entry = {
            Adornee = nil, Parts = {}, Conns = {}, Dirty = true,
            Enabled = true, FillColor = Color3.new(1, 0.35, 0.35), OutlineColor = Color3.new(1, 1, 1),
            FillTransparency = 0.5, OutlineTransparency = 0,
        }
        local proxy = setmetatable({_entry = entry}, META)
        entries[proxy] = entry
        count = count + 1
        if adornee then proxy.Adornee = adornee end
        return proxy
    end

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
