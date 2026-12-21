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

    -- Top-surface waypoints through a piece, ordered from its Start to its End.
    local function Waypoints(m)
        local start, finish = m:FindFirstChild("Start"), m:FindFirstChild("End")
        local from = start and start.Position or m:GetPivot().Position
        local to = finish and finish.Position or from
        local dir = (to - from)
        local pts = {}
        for _, d in ipairs(m:GetChildren()) do
            if d:IsA("BasePart") and d.CanCollide and d.Transparency < 1 or d == start or d == finish then
                if d:IsA("BasePart") then
                    local top = d.Position + Vector3.new(0, d.Size.Y / 2 + 3, 0)
                    if d:IsA("TrussPart") then top = d.Position + Vector3.new(0, d.Size.Y / 2 + 3, 0) end
                    local along = dir.Magnitude > 0 and (d.Position - from):Dot(dir.Unit) or 0
                    table.insert(pts, {Pos = top, Along = along})
                end
            end
        end
        table.sort(pts, function(a, b) return a.Along < b.Along end)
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
        if not GroundBelow(c, root.Position + move.Unit * 1.6, 5) then
            debug.edge = "edge -> jump"
            Jump(hum)
        else
            debug.edge = "floor ahead"
        end
    end

    -- Autopilot -----------------------------------------------------------------------------
    -- Walks (real walking at your WalkSpeed) along the tops of the real pieces in order.
    --   Behind (2+ pieces left behind you that are about to despawn, or lots of path ahead):
    --     cuts corners by jumping straight to a farther block within jump reach.
    --   Ahead (on the newest piece, near its end): waits until the next piece spawns.

    local JUMP_REACH = 9 -- studs flat at 20 speed, 50 jump power
    local route, routeOwner, lastRouteBuild = {}, {}, 0
    local target, waitUntil = nil, 0
    local status = "idle"

    local function PieceUnder(c, root, pieces)
        local hit = GroundBelow(c, root.Position, 8)
        if not hit then return nil end
        for i, m in ipairs(pieces) do
            if hit.Instance:IsDescendantOf(m) then return i end
        end
    end

    local function BuildRoute()
        route, routeOwner = {}, {}
        local pieces = RealPieces()
        for i, m in ipairs(pieces) do
            for _, p in ipairs(Waypoints(m)) do
                table.insert(route, p.Pos)
                table.insert(routeOwner, i)
            end
        end
        return pieces
    end

    local function NextIndex(rootPos)
        -- The waypoint right after the closest one.
        local best, bi = math.huge, 1
        for i, p in ipairs(route) do
            local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(rootPos.X, 0, rootPos.Z)).Magnitude + math.abs(p.Y - rootPos.Y) * 0.5
            if d < best then best, bi = d, i end
        end
        if best < 2.5 then bi = bi + 1 end
        return math.min(bi, #route)
    end

    local walkDir = Vector3.zero

    local function AutopilotThink()
        local c, hum, root = Parts()
        if not (hum and root) or hum.Health <= 0 or not RunStarted() then
            walkDir, status = Vector3.zero, "waiting for run"
            return
        end
        local pieces = BuildRoute()
        if #route == 0 then walkDir = Vector3.zero return end

        local here = PieceUnder(c, root, pieces) or 1
        local ahead = #pieces - here
        local i = NextIndex(root.Position)
        local goal = route[i]

        -- Too far ahead: on the newest piece and close to its end -> wait for the next one.
        if ahead == 0 and (route[#route] - root.Position).Magnitude < 4 then
            walkDir, status = Vector3.zero, "waiting for the next piece"
            waitUntil = os.clock() + 0.5
            return
        end
        if os.clock() < waitUntil then walkDir = Vector3.zero return end

        -- Behind: jump straight to the farthest block in reach.
        local behind = here <= 1 and #pieces >= 3 or ahead >= 4
        if behind and OnGround(hum) then
            for j = math.min(i + 5, #route), i + 1, -1 do
                local p = route[j]
                local flat = Vector3.new(p.X - root.Position.X, 0, p.Z - root.Position.Z).Magnitude
                if flat <= JUMP_REACH and p.Y - root.Position.Y <= 5 then
                    goal, i = p, j
                    break
                end
            end
            status = "catching up"
        else
            status = "walking"
        end

        target = goal
        local d = goal - root.Position
        local flat = Vector3.new(d.X, 0, d.Z)
        walkDir = flat.Magnitude > 0.3 and flat.Unit or Vector3.zero

        -- Jump if there's a gap between here and the goal, or the goal is higher up.
        if OnGround(hum) then
            local mid = root.Position + flat * math.min(0.5, 3 / math.max(flat.Magnitude, 0.01))
            local gap = flat.Magnitude > 2 and not GroundBelow(c, mid, 6)
            if gap or d.Y > 1.2 or (behind and flat.Magnitude > 4) then Jump(hum) end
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
