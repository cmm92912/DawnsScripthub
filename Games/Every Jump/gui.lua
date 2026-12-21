-- Dawn's Scriptbase
-- Games/Every Jump/gui.lua
--
-- How the game works (from Workspace.Players.<you>.ObbyGenerator, a LocalScript):
--   Every beat (0.8s) it spawns the next piece of path on YOUR side, from
--   ReplicatedStorage.Queue (or QueueHardMode): a list of entries {beats, List = {segments}, Decor, ...}.
--   Which segment: FakeRandom.GetRandomNumber(seed, beat, #fitting) where seed is your
--   character's RandomNumber attribute, "fitting" = segments with SectionLengthInBeats <= beatsLeft + 1,
--   but the index is used on the full list. Same name as the last piece -> step forward.
--   Placement: model:PivotTo(lastEndCF + lastEndCF.LookVector * (start.Size.Z + lastEndSize.Z) / 2).
--   A segment N beats long skips the next N-1 spawns. Old pieces despawn after MaxAge beats.
-- Since it's all deterministic, the whole run can be simulated from beat 1 to show what's coming.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("EveryJump")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {
        Preview = true, PreviewCount = 4, PreviewTransparency = 0.7,
        EdgeJump = false, Autopilot = false
    })

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "EveryJumpMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Every Jump] " .. msg) end
    log("Event", "Every Jump tab v3 loaded (walking autopilot)")

    -- Runs fn, and logs its error once per distinct message instead of hiding it.
    local seenErrors = {}
    local function Try(name, fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then
            local key = name .. tostring(err)
            if not seenErrors[key] then
                seenErrors[key] = true
                log("Error", name .. ": " .. tostring(err))
            end
        end
        return ok
    end
    local debug = {edge = "off", auto = "off"}

    -- Game state ---------------------------------------------------------------------------

    local function Char() return LocalPlayer.Character end

    local function CurrentBeat()
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local label = pg and pg:FindFirstChild("DebugGui") and pg.DebugGui:FindFirstChild("BeatText")
        local n = label and tonumber(label.Text:match("(%d+)"))
        return n
    end

    local function RunStarted()
        local c = Char()
        return c and c:GetAttribute("StartTick") ~= nil
    end

    local function GetRandomNumber(seed, beat, count)
        local v = seed + beat * math.acos(beat / 10 % 1)
        return math.clamp(math.round(math.abs(math.cos(v)) * count), 1, count)
    end

    local function Len(seg) return seg:GetAttribute("SectionLengthInBeats") or 1 end

    -- Simulates the generator from the start of the run. Returns pieces by beat:
    -- { [beat] = {Template, CFrame} } for the path (not decor), up to maxBeat.
    local simCache = {key = nil, pieces = nil}
    local function Simulate(maxBeat)
        local c = Char()
        local seed = c and c:GetAttribute("RandomNumber")
        if not seed then return nil, "no RandomNumber" end
        local hard = c:GetAttribute("Hardmode") == true
        local key = tostring(seed) .. (hard and "H" or "N") .. ":" .. maxBeat
        if simCache.key == key then return simCache.pieces end

        local okQ, queueMod = pcall(function()
            return require(ReplicatedStorage:FindFirstChild(hard and "QueueHardMode" or "Queue"))
        end)
        if not okQ or type(queueMod) ~= "table" or not queueMod.Queue then return nil, "can't read Queue" end

        -- The run starts from the lobby Spawn piece (a copy of the lobby is kept in ReplicatedStorage.Backup).
        local backup = ReplicatedStorage:FindFirstChild("Backup")
        local spawn = (backup and backup:FindFirstChild("Spawn")) or (Workspace:FindFirstChild("Obby") and Workspace.Obby:FindFirstChild("Spawn"))
        if not spawn then return nil, "no Spawn piece" end
        local lastName, lastEndCF, lastEndSize = spawn.Name, spawn:GetAttribute("EndCF"), spawn:GetAttribute("EndSize")
        if not lastEndCF then return nil, "Spawn has no EndCF" end

        local pieces, beat, skip = {}, 0, 0

        local function pick(listT, beatsLeft)
            local fitting = 0
            for _, s in ipairs(listT) do
                if not beatsLeft or Len(s) <= beatsLeft + 1 then fitting = fitting + 1 end
            end
            local idx = GetRandomNumber(seed, beat, math.max(fitting, 1))
            local seg = listT[idx]
            if #listT > 2 and seg and seg.Name == lastName then
                repeat
                    idx = idx + 1
                    seg = listT[idx % (#listT - 1) + 1]
                until seg.Name ~= lastName
            end
            return seg
        end

        for _, entry in ipairs(queueMod.Queue) do
            local beatsLeft = entry.beats
            repeat
                beatsLeft = beatsLeft - 1
                beat = beat + 1
                if skip <= 0 then
                    local seg = pick(entry.List, beatsLeft)
                    if seg then
                        local start = seg:FindFirstChild("Start") or seg.PrimaryPart
                        local cf = lastEndCF + lastEndCF.LookVector * ((start and start.Size.Z or 0) + lastEndSize.Z) / 2
                        pieces[beat] = {Template = seg, CFrame = cf}
                        skip = skip + math.max(Len(seg) - 1, 0)
                        if not seg:HasTag("Decor") and seg:FindFirstChild("End") then
                            local rel = seg:GetPivot():ToObjectSpace(seg.End.CFrame)
                            lastEndCF, lastEndSize, lastName = cf * rel, seg.End.Size, seg.Name
                        end
                    end
                else
                    skip = skip - 1
                end
                if entry.Decor then
                    for _ = 1, entry.DecorCount or 1 do
                        local d = pick(entry.Decor, nil)
                        if d then skip = skip + math.max(Len(d) - 1, 0) end
                    end
                end
            until beatsLeft <= 0 or beat >= maxBeat
            if beat >= maxBeat then break end
        end

        simCache.key, simCache.pieces = key, pieces
        return pieces
    end

    -- Path preview ---------------------------------------------------------------------------

    local ghosts = {} -- [beat] = model
    local ghostFolder

    local function ClearGhosts()
        for b, m in pairs(ghosts) do m:Destroy() ghosts[b] = nil end
    end
    tab:Add(function() ClearGhosts() if ghostFolder then ghostFolder:Destroy() end end)

    local function MakeGhost(piece)
        local m = piece.Template:Clone()
        for _, d in ipairs(m:GetDescendants()) do
            if d:IsA("BasePart") then
                d.Anchored = true
                d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
                if d.Transparency < 1 then
                    d.Transparency = settings.PreviewTransparency
                    d.Material = Enum.Material.SmoothPlastic
                end
            elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("ParticleEmitter") then
                d:Destroy()
            end
        end
        m.Name = "DawnsGhost"
        m:PivotTo(piece.CFrame)
        if not ghostFolder or not ghostFolder.Parent then
            ghostFolder = Instance.new("Folder")
            ghostFolder.Name = "DawnsEveryJumpPreview"
            ghostFolder.Parent = Workspace.CurrentCamera
        end
        m.Parent = ghostFolder
        return m
    end

    local lastStatus = ""
    local function UpdatePreview()
        if not settings.Preview or not RunStarted() then
            ClearGhosts()
            return
        end
        local now = CurrentBeat()
        if not now then return end
        local pieces, err = Simulate(now + settings.PreviewCount + 8)
        if not pieces then
            if err ~= lastStatus then log("Warning", "Preview: " .. tostring(err)) lastStatus = err end
            ClearGhosts()
            return
        end
        local want, shown = {}, 0
        for b = now + 1, now + settings.PreviewCount + 8 do
            if shown >= settings.PreviewCount then break end
            local p = pieces[b]
            if p then
                want[b] = true
                shown = shown + 1
                if not ghosts[b] then ghosts[b] = MakeGhost(p) end
            end
        end
        for b, m in pairs(ghosts) do
            if not want[b] then m:Destroy() ghosts[b] = nil end
        end
    end

    -- Real pieces in order -------------------------------------------------------------------

    local function RealPieces()
        local obby = Workspace:FindFirstChild("Obby")
        local out = {}
        for _, m in ipairs(obby and obby:GetChildren() or {}) do
            if m:IsA("Model") and m:GetAttribute("EndCF") and not m:HasTag("Despawning") and not m:HasTag("Decor")
                and m.Name ~= "PathCustomizer" and m.Name ~= "PracticePath" then
                table.insert(out, m)
            end
        end
        -- Older pieces have a higher SectionAge.
        table.sort(out, function(a, b) return (a:GetAttribute("SectionAge") or 0) > (b:GetAttribute("SectionAge") or 0) end)
        return out
    end

    -- Standable blocks of a piece, in walking order: start at Start, then keep stepping to the
    -- nearest block not visited yet, finishing on End. That follows wrap-arounds and bends
    -- instead of cutting a straight line through walls. Tall parts (walls) are skipped.
    local waypointCache = setmetatable({}, {__mode = "k"})
    local function Waypoints(m)
        if waypointCache[m] then return waypointCache[m] end
        local start, finish = m:FindFirstChild("Start"), m:FindFirstChild("End")
        local blocks = {}
        for _, d in ipairs(m:GetDescendants()) do
            if d:IsA("BasePart") and d ~= start and d ~= finish and d.CanCollide
                and (d.Size.Y <= 6 or d:IsA("TrussPart")) then
                table.insert(blocks, d)
            end
        end
        local ordered = {}
        if start then table.insert(ordered, start) end
        local cur = start and start.Position or m:GetPivot().Position
        while #blocks > 0 do
            local bi, bd = 1, math.huge
            for i, b in ipairs(blocks) do
                local d = (b.Position - cur).Magnitude
                if d < bd then bi, bd = i, d end
            end
            local b = table.remove(blocks, bi)
            table.insert(ordered, b)
            cur = b.Position
        end
        if finish then table.insert(ordered, finish) end
        local pts = {}
        for _, part in ipairs(ordered) do
            local top = part.Position + Vector3.new(0, part.Size.Y / 2, 0)
            table.insert(pts, {Pos = top, Part = part, Truss = part:IsA("TrussPart")})
        end
        waypointCache[m] = pts
        return pts
    end
    -- Movement helpers ----------------------------------------------------------------------
    -- The game's ControlModule rewrites Humanoid.Jump and Humanoid:Move every frame, so jumps
    -- go through ChangeState and walking is re-applied right after the character step.

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude

    local function Parts()
        local c = Char()
        return c, c and c:FindFirstChildOfClass("Humanoid"), c and c:FindFirstChild("HumanoidRootPart")
    end

    local function OnGround(hum)
        return hum.FloorMaterial ~= Enum.Material.Air
    end

    local function Jump(hum)
        if OnGround(hum) then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end

    local function GroundBelow(c, pos, depth)
        rayParams.FilterDescendantsInstances = {c, Workspace.CurrentCamera}
        return Workspace:Raycast(pos, Vector3.new(0, -(depth or 6), 0), rayParams)
    end

    -- Edge jump: jumps when the floor in front of you ends, while you steer.
    local function EdgeJump()
        local c, hum, root = Parts()
        if not (hum and root) then debug.edge = "no character" return end
        if not OnGround(hum) then debug.edge = "in the air" return end
        local move = hum.MoveDirection
        if move.Magnitude < 0.1 then debug.edge = "standing still" return end
        if not GroundBelow(c, root.Position + move.Unit * 0.9, 4.5) then
            debug.edge = "edge -> jump"
            Jump(hum)
        else
            debug.edge = "floor ahead"
        end
    end

    -- Autopilot -----------------------------------------------------------------------------
    -- Walks the blocks in order at your normal WalkSpeed. Progress only ever moves forward.
    --   Normal: block to block; jumps at the edge of a gap, or when the next block is higher.
    --   Behind (the piece you're on is about to despawn): jumps straight to the farthest
    --     block in reach to skip ahead.
    --   Ahead (standing on the newest piece's last block): waits until the next one spawns.

    local JUMP_REACH = 9 -- studs flat at 20 speed, 50 jump power
    local BEHIND_AGE = 3 -- pieces despawn after ~3-5 beats
    local route = {}
    local progress -- {Piece = model, K = waypoint index}
    local walkDir = Vector3.zero
    local status = "idle"
    local waitUntil = 0

    local function Rebuild()
        route = {}
        for _, m in ipairs(RealPieces()) do
            for k, p in ipairs(Waypoints(m)) do
                table.insert(route, {Pos = p.Pos, Piece = m, K = k, Truss = p.Truss, Part = p.Part})
            end
        end
    end

    local function IndexOfProgress(rootPos)
        if progress then
            for i, w in ipairs(route) do
                if w.Piece == progress.Piece and w.K == progress.K then return i end
            end
        end
        -- Lost track (start, or that piece despawned): nearest block that's not behind us.
        local bi, bd = 1, math.huge
        for i, w in ipairs(route) do
            local d = (w.Pos - rootPos).Magnitude
            if d < bd then bi, bd = i, d end
        end
        return bi
    end

    local function Flat(v) return Vector3.new(v.X, 0, v.Z) end

    local function AutopilotThink()
        local c, hum, root = Parts()
        if not (hum and root) or hum.Health <= 0 or not RunStarted() then
            walkDir, status, progress = Vector3.zero, "waiting for run", nil
            return
        end
        Rebuild()
        if #route == 0 then walkDir, status = Vector3.zero, "no path" return end

        local i = IndexOfProgress(root.Position)
        local feet = root.Position - Vector3.new(0, 3, 0)

        -- Reached this block? Move on.
        local w = route[i]
        if Flat(w.Pos - feet).Magnitude < 1.3 and math.abs(w.Pos.Y - feet.Y) < 2.5 and OnGround(hum) then
            if i < #route then i = i + 1 end
            w = route[i]
        end

        -- Which piece we're standing on, and how old it is.
        local hit = GroundBelow(c, root.Position, 8)
        local onPiece
        if hit then
            for _, r in ipairs(route) do
                if hit.Instance:IsDescendantOf(r.Piece) then onPiece = r.Piece break end
            end
        end
        local age = onPiece and onPiece:GetAttribute("SectionAge") or 0
        local newest = route[#route].Piece

        -- Ahead: at the very last block -> wait for the next piece.
        if i == #route and Flat(route[#route].Pos - feet).Magnitude < 2 then
            walkDir, status = Vector3.zero, "ahead: waiting for next piece"
            progress = {Piece = w.Piece, K = w.K}
            return
        end

        -- Behind: the piece under us is about to despawn -> skip to the farthest block in reach.
        local behind = onPiece and onPiece ~= newest and age >= BEHIND_AGE
        if behind and OnGround(hum) then
            for j = math.min(i + 6, #route), i + 1, -1 do
                local p = route[j].Pos
                if Flat(p - feet).Magnitude <= JUMP_REACH and p.Y - feet.Y <= 4 and not route[j].Truss then
                    i, w = j, route[j]
                    break
                end
            end
            status = "behind: skipping ahead (piece age " .. age .. ")"
        else
            status = "walking (piece age " .. age .. ")"
        end

        progress = {Piece = w.Piece, K = w.K}
        local d = w.Pos - feet
        local flat = Flat(d)
        walkDir = flat.Magnitude > 0.4 and flat.Unit or Vector3.zero
        -- Trusses: keep pushing into it so the character climbs, even when right underneath.
        if w.Truss and d.Y > 0.5 then
            local toTruss = Flat(w.Part.Position - root.Position)
            walkDir = toTruss.Magnitude > 0.05 and toTruss.Unit or Flat(root.CFrame.LookVector).Unit
        end

        -- Jumping: right at the edge of a gap, or when the block ahead is higher and close.
        if OnGround(hum) and not w.Truss then
            local edge = walkDir.Magnitude > 0 and not GroundBelow(c, root.Position + walkDir * 1.0, 4.5)
            local step = d.Y > 1.2 and flat.Magnitude < 7
            local skipJump = behind and flat.Magnitude > 3
            if edge or step or skipJump then Jump(hum) end
        end
    end
    local thinkAcc = 0
    RunService:BindToRenderStep("DawnsEveryJumpAutopilot", Enum.RenderPriority.Character.Value + 1, function(dt)
        if not settings.Autopilot then return end
        thinkAcc = thinkAcc + dt
        if thinkAcc >= 0.05 then
            thinkAcc = 0
            Try("Autopilot", AutopilotThink)
        end
        local _, hum = Parts()
        if hum then hum:Move(walkDir, false) end
        debug.auto = string.format("%s · route %d pts · move (%.1f, %.1f)", status, #route, walkDir.X, walkDir.Z)
    end)
    tab:Add(function() pcall(RunService.UnbindFromRenderStep, RunService, "DawnsEveryJumpAutopilot") end)
    -- Loop ------------------------------------------------------------------------------------

    local acc = 0
    local conn = RunService.Heartbeat:Connect(function(dt)
        if settings.EdgeJump and not settings.Autopilot then Try("Edge jump", EdgeJump) end
        acc = acc + dt
        if acc >= 0.1 then
            acc = 0
            Try("Preview", UpdatePreview)
        end
    end)
    tab:Add(function() conn:Disconnect() end)

    -- UI ----------------------------------------------------------------------------------------

    local prev = ui.Section(list, "Path preview", 1, "EveryJump.Preview", true)
    ui.Toggle(prev, "Show upcoming pieces (see-through until they spawn)", settings, "Preview", 1, Save)
    ui.Slider(prev, "Pieces ahead", settings, "PreviewCount", 2, {Min = 1, Max = 20}, Save)
    ui.Slider(prev, "Transparency", settings, "PreviewTransparency", 3, {Min = 0.2, Max = 0.95, Step = 0.05}, function()
        Save()
        ClearGhosts()
    end)
    ui.Label(prev, "Works it out the same way the game does (your run's seed + beat count), so it's exact "
        .. "unless the game changes its queue.", 4, {Faded = true, Height = 30})

    local jump = ui.Section(list, "Auto-jump", 2, "EveryJump.Jump", true)
    ui.Toggle(jump, "Edge jump (jumps when the floor ends; you steer)", settings, "EdgeJump", 1, Save)
    ui.Toggle(jump, "Autopilot (walks the path and jumps for you)", settings, "Autopilot", 2, Save)
    ui.Label(jump, "Walks at your normal speed. Falling behind: it jumps straight to farther blocks to "
        .. "catch up. Too far ahead: it waits on the newest piece until the next one spawns. "
        .. "Starts once your run has.", 3, {Faded = true, Height = 58})
    local debugLabel = ui.Label(jump, "", 4, {Faded = true, Height = 60})
    task.spawn(function()
        while debugLabel and debugLabel.Parent do
            local c = Char()
            debugLabel.Text = string.format("Edge: %s\nAuto: %s\nRun started: %s · beat %s",
                settings.EdgeJump and debug.edge or "off", settings.Autopilot and debug.auto or "off",
                tostring(RunStarted()), tostring(CurrentBeat()))
            task.wait(0.3)
        end
    end)
end
