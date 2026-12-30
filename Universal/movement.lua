-- Dawn's Scriptbase
-- Universal/movement.lua
-- Universal > Movement. Every feature is a module (switch, keybind, Toggle/Hold),
-- grouped into collapsible sections:
--   Speed:     walk speed, sprint, jump, infinite jump, gravity, fall speed
--   Flight:    fly (velocity / CFrame / platform / noclip modes, lock height), vehicle fly,
--              hover (hold your height; optional Space / down key control)
--   Terrain:   noclip, Jesus (walk on water), spider (walk up walls)
--   Camera:    freecam, unlock zoom, shift lock (our own, LeftShift by default)
--   Character: anti-ragdoll, force ragdoll, anti-fling
--   Clips:     dance clip (/e dance2) and laugh clip (/e laugh) wall glitches, R6 only
--
-- Switching a feature off puts back exactly what it changed (the values from
-- before you turned it on, not Roblox's defaults).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local function GetCharacter()
    local character = LocalPlayer.Character

    if not character then
        return nil
    end

    return character,
        character:FindFirstChildOfClass("Humanoid"),
        character:FindFirstChild("HumanoidRootPart")
end

local function Flat(vector)
    return Vector3.new(vector.X, 0, vector.Z)
end

local function Unit(vector)
    if vector.Magnitude > 0 then
        return vector.Unit
    end

    return vector
end

return function(GUI, page, Options)
    local modules = Options.Modules
    local keybinds = Options.Keybinds
    local ui = Options.UI
    local addCleanup = Options.AddCleanup
    local config = Options.Config
    local log = Options.Log or function() end

    local s = ui.Defaults(config.Section("Movement"), {
        WalkSpeed = 32,
        SprintSpeed = 40,
        JumpPower = 75,
        JumpHeight = 15,
        Gravity = 100,
        FallSpeed = 30,
        FlySpeed = 60,
        FlyMode = "Velocity",
        LockHeight = false,
        ClimbSpeed = 20,
        FreecamSpeed = 50,
        MaxZoom = 400,
        HoverControl = true,
        HoverSpeed = 20,
        DanceTurnTime = 0.7,
        DanceHoldTime = 0.2,
        CheerTurnTime = 0.7,
        CheerHoldTime = 0.2,
        LaughTime = 0.35,
        LaughHoldTime = 0.2,
        ClipStopEmote = true,
        ClipStrictCheck = true,
        ZoomFOV = 15,
        ZoomSmooth = true,
        ZoomScroll = true,
        ZoomScaleEsp = false
    })

    local on = {}

    -- Up is Space; down has its own keybind (LeftControl by default).
    keybinds.Add("Movement.FlyDown", {
        Text = "Fly / freecam down",
        Default = Enum.KeyCode.LeftControl,
        AllowModifierOnly = true
    })

    local function KeyDown(key)
        return key ~= nil and UserInputService:IsKeyDown(key)
    end

    local function DownKey()
        local binding = keybinds.GetValue("Movement.FlyDown")

        return binding and binding.Key or nil
    end

    -- Direction from WASD relative to the camera, plus Space / down key.
    local function InputDirection(cameraCFrame, allowVertical)
        if UserInputService:GetFocusedTextBox() then
            return Vector3.new(0, 0, 0)
        end

        local look = cameraCFrame.LookVector
        local right = cameraCFrame.RightVector
        local move = Vector3.new(0, 0, 0)

        if KeyDown(Enum.KeyCode.W) then move = move + look end
        if KeyDown(Enum.KeyCode.S) then move = move - look end
        if KeyDown(Enum.KeyCode.D) then move = move + right end
        if KeyDown(Enum.KeyCode.A) then move = move - right end

        if not allowVertical then
            move = Flat(move)
        else
            if KeyDown(Enum.KeyCode.Space) then move = move + Vector3.new(0, 1, 0) end
            if KeyDown(DownKey()) then move = move - Vector3.new(0, 1, 0) end
        end

        return Unit(move)
    end

    -- Remembers a property's value the first time it's changed, so it can be put back.
    local function NewRestorer()
        local originals = setmetatable({}, {__mode = "k"})
        local restorer = {}

        function restorer.Set(object, property, value)
            local saved = originals[object]

            if not saved then
                saved = {}
                originals[object] = saved
            end

            if saved[property] == nil then
                saved[property] = {Value = object[property]}
            end

            if object[property] ~= value then
                object[property] = value
            end
        end

        function restorer.Restore(property)
            for object, saved in pairs(originals) do
                local entry = saved[property]

                if entry then
                    saved[property] = nil

                    pcall(function()
                        object[property] = entry.Value
                    end)
                end
            end
        end

        return restorer
    end

    local restore = NewRestorer()

    -- Features ----------------------------------------------------------------

    local features = {}

    -- name: module id suffix. definition: {Name, Section, Start, Stop, Step,
    -- RenderStep, Stepped, DefaultKey, Mode}
    local function Feature(id, definition)
        definition.Id = id
        table.insert(features, definition)

        modules.Add({
            Id = "Movement." .. id,
            Name = definition.Name,
            Group = "Universal",
            DefaultKey = definition.DefaultKey,
            Mode = definition.Mode,

            OnEnable = function()
                on[id] = true

                if definition.Start then
                    definition.Start()
                end
            end,

            OnDisable = function()
                on[id] = false

                if definition.Stop then
                    definition.Stop()
                end
            end
        })

        return definition
    end

    -- Speed

    local function ApplySpeed()
        local _, humanoid = GetCharacter()

        if not humanoid then
            return
        end

        if on.Sprint then
            restore.Set(humanoid, "WalkSpeed", s.SprintSpeed)
        elseif on.WalkSpeed then
            restore.Set(humanoid, "WalkSpeed", s.WalkSpeed)
        else
            restore.Restore("WalkSpeed")
        end
    end

    Feature("WalkSpeed", {
        Name = "Walk speed",
        Section = "Speed",
        Step = ApplySpeed,
        Stop = ApplySpeed
    })

    Feature("Sprint", {
        Name = "Sprint",
        Section = "Speed",
        Mode = "Hold",
        Step = ApplySpeed,
        Stop = ApplySpeed
    })

    Feature("Jump", {
        Name = "Jump power",
        Section = "Speed",

        Step = function()
            local _, humanoid = GetCharacter()

            if not humanoid then
                return
            end

            if humanoid.UseJumpPower then
                restore.Set(humanoid, "JumpPower", s.JumpPower)
            else
                restore.Set(humanoid, "JumpHeight", s.JumpHeight)
            end
        end,

        Stop = function()
            restore.Restore("JumpPower")
            restore.Restore("JumpHeight")
        end
    })

    Feature("InfiniteJump", {
        Name = "Infinite jump",
        Section = "Speed"
    })

    addCleanup(UserInputService.JumpRequest:Connect(function()
        if on.InfiniteJump then
            local _, humanoid = GetCharacter()

            if humanoid then
                humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end
    end))

    Feature("Gravity", {
        Name = "Gravity",
        Section = "Speed",

        Step = function()
            restore.Set(Workspace, "Gravity", s.Gravity)
        end,

        Stop = function()
            restore.Restore("Gravity")
        end
    })

    Feature("FallSpeed", {
        Name = "Fall speed limit",
        Section = "Speed",

        Step = function()
            local _, _, root = GetCharacter()

            if root then
                local velocity = root.AssemblyLinearVelocity

                if velocity.Y < -s.FallSpeed then
                    root.AssemblyLinearVelocity = Vector3.new(velocity.X, -s.FallSpeed, velocity.Z)
                end
            end
        end
    })

    -- Noclip (also used by the noclip fly mode)

    local noclipParts = setmetatable({}, {__mode = "k"})

    local function NoclipActive()
        return on.Noclip or (on.Fly and s.FlyMode == "Noclip")
    end

    local function RestoreCollisions()
        for part in pairs(noclipParts) do
            noclipParts[part] = nil

            pcall(function()
                part.CanCollide = true
            end)
        end
    end

    local function RestoreCollisionsIfIdle()
        if not NoclipActive() then
            RestoreCollisions()
        end
    end

    addCleanup(RunService.Stepped:Connect(function()
        if not NoclipActive() then
            return
        end

        local character = LocalPlayer.Character

        if not character then
            return
        end

        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide then
                noclipParts[part] = true
                part.CanCollide = false
            end
        end
    end))

    -- Flight

    local platform = nil
    local platformY = nil

    local function RemovePlatform()
        if platform then
            platform:Destroy()
            platform = nil
        end

        platformY = nil
    end

    local function FlyTarget(humanoid, root)
        if on.VehicleFly and humanoid and humanoid.SeatPart then
            return humanoid.SeatPart.AssemblyRootPart or humanoid.SeatPart, true
        end

        if on.Fly then
            return root, false
        end

        return nil
    end

    local function StepFly(dt)
        local _, humanoid, root = GetCharacter()

        if not humanoid or not root then
            return
        end

        local target, vehicle = FlyTarget(humanoid, root)

        if not target then
            return
        end

        local camera = Workspace.CurrentCamera
        local direction = InputDirection(camera.CFrame, not s.LockHeight)
        local velocity = direction * s.FlySpeed
        local mode = vehicle and "Velocity" or s.FlyMode

        if mode == "Velocity" then
            target.AssemblyLinearVelocity = velocity

        elseif mode == "CFrame" or mode == "Noclip" then
            restore.Set(humanoid, "PlatformStand", true)
            target.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            target.CFrame = target.CFrame + velocity * dt

        elseif mode == "Platform" then
            -- Walk on an invisible part; Space / down key move it.
            if not platform then
                platform = Instance.new("Part")
                platform.Name = "DawnPlatform"
                platform.Anchored = true
                platform.CanCollide = true
                platform.Transparency = 1
                platform.Size = Vector3.new(6, 1, 6)
                platform.Parent = Workspace
                platformY = root.Position.Y - 3.5
            end

            if not s.LockHeight then
                if KeyDown(Enum.KeyCode.Space) then platformY = platformY + s.FlySpeed * dt end
                if KeyDown(DownKey()) then platformY = platformY - s.FlySpeed * dt end
            end

            platform.CFrame = CFrame.new(root.Position.X, platformY, root.Position.Z)

            local flat = Flat(direction) * s.FlySpeed

            target.AssemblyLinearVelocity = Vector3.new(flat.X, target.AssemblyLinearVelocity.Y, flat.Z)
        end

        if mode ~= "Platform" then
            RemovePlatform()
        end
    end

    local function StopFly()
        if not on.Fly and not on.VehicleFly then
            RemovePlatform()
            restore.Restore("PlatformStand")

            local _, _, root = GetCharacter()

            if root then
                root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            end
        end

        RestoreCollisionsIfIdle()
    end

    Feature("Fly", {
        Name = "Fly",
        Section = "Flight",
        Step = StepFly,
        Stop = StopFly
    })

    Feature("VehicleFly", {
        Name = "Vehicle fly",
        Section = "Flight",
        Step = StepFly,
        Stop = StopFly
    })

    -- Hover: stay at one height while walking normally. Fly takes over while it's on.
    local hover = nil

    Feature("Hover", {
        Name = "Hover",
        Section = "Flight",

        Step = function(dt)
            local character, _, root = GetCharacter()

            if not root or on.Fly then
                hover = nil
                return
            end

            -- New character, or Fly just ended: hold the height we're at now.
            if not hover or hover.Character ~= character then
                hover = {Character = character, Y = root.Position.Y}
            end

            if s.HoverControl and not UserInputService:GetFocusedTextBox() then
                if KeyDown(Enum.KeyCode.Space) then hover.Y = hover.Y + s.HoverSpeed * dt end
                if KeyDown(DownKey()) then hover.Y = hover.Y - s.HoverSpeed * dt end
            end

            local velocity = root.AssemblyLinearVelocity

            root.AssemblyLinearVelocity = Vector3.new(velocity.X, 0, velocity.Z)
            root.CFrame = root.CFrame + Vector3.new(0, hover.Y - root.Position.Y, 0)
        end,

        Stop = function()
            hover = nil
        end
    })

    -- Terrain

    Feature("Noclip", {
        Name = "Noclip",
        Section = "Terrain",
        Stop = function()
            RestoreCollisionsIfIdle()
        end
    })

    local waterPlatform = nil

    local function RayParams(character)
        local params = RaycastParams.new()

        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {character, platform, waterPlatform}
        params.IgnoreWater = false

        return params
    end

    Feature("Jesus", {
        Name = "Walk on water",
        Section = "Terrain",

        Step = function()
            local character, _, root = GetCharacter()

            if not root then
                return
            end

            local result = Workspace:Raycast(root.Position, Vector3.new(0, -12, 0), RayParams(character))

            if result and result.Material == Enum.Material.Water then
                if not waterPlatform then
                    waterPlatform = Instance.new("Part")
                    waterPlatform.Name = "DawnWaterPlatform"
                    waterPlatform.Anchored = true
                    waterPlatform.CanCollide = true
                    waterPlatform.Transparency = 1
                    waterPlatform.Size = Vector3.new(10, 1, 10)
                    waterPlatform.Parent = Workspace
                end

                waterPlatform.CFrame = CFrame.new(root.Position.X, result.Position.Y - 0.5, root.Position.Z)

            elseif waterPlatform then
                waterPlatform.CFrame = CFrame.new(0, -10000, 0)
            end
        end,

        Stop = function()
            if waterPlatform then
                waterPlatform:Destroy()
                waterPlatform = nil
            end
        end
    })

    Feature("Spider", {
        Name = "Spider (walk up walls)",
        Section = "Terrain",

        Step = function()
            local character, humanoid, root = GetCharacter()

            if not humanoid or not root then
                return
            end

            local moving = humanoid.MoveDirection

            if moving.Magnitude < 0.1 then
                return
            end

            local result = Workspace:Raycast(root.Position, Unit(moving) * 2.5, RayParams(character))

            if result and result.Normal.Y < 0.5 then
                local velocity = root.AssemblyLinearVelocity

                root.AssemblyLinearVelocity = Vector3.new(velocity.X, s.ClimbSpeed, velocity.Z)
            end
        end
    })

    -- Camera

    local freecam = nil

    Feature("Freecam", {
        Name = "Freecam",
        Section = "Camera",

        Start = function()
            local camera = Workspace.CurrentCamera
            local _, _, root = GetCharacter()
            local look = camera.CFrame.LookVector

            freecam = {
                Position = camera.CFrame.Position,
                Yaw = math.atan2(-look.X, -look.Z),
                Pitch = math.asin(math.clamp(look.Y, -1, 1))
            }

            restore.Set(camera, "CameraType", Enum.CameraType.Scriptable)

            -- Keep the character still while the camera moves.
            if root then
                restore.Set(root, "Anchored", true)
            end
        end,

        RenderStep = function(dt)
            if not freecam then
                return
            end

            local camera = Workspace.CurrentCamera

            if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
                local delta = UserInputService:GetMouseDelta()

                UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
                freecam.Yaw = freecam.Yaw - math.rad(delta.X * 0.3)
                freecam.Pitch = math.clamp(freecam.Pitch - math.rad(delta.Y * 0.3), -1.4, 1.4)
            elseif not on.ShiftLock then
                UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            end

            local rotation = CFrame.Angles(0, freecam.Yaw, 0) * CFrame.Angles(freecam.Pitch, 0, 0)
            local direction = InputDirection(rotation, true)

            freecam.Position = freecam.Position + direction * s.FreecamSpeed * dt

            restore.Set(camera, "CameraType", Enum.CameraType.Scriptable)
            camera.CFrame = CFrame.new(freecam.Position) * rotation
        end,

        Stop = function()
            freecam = nil
            restore.Restore("CameraType")
            restore.Restore("Anchored")

            if not on.ShiftLock then
                UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            end
        end
    })

    Feature("UnlockZoom", {
        Name = "Unlock zoom",
        Section = "Camera",

        Step = function()
            restore.Set(LocalPlayer, "CameraMaxZoomDistance", s.MaxZoom)
            restore.Set(LocalPlayer, "CameraMinZoomDistance", 0.5)

            if LocalPlayer.CameraMode == Enum.CameraMode.LockFirstPerson then
                restore.Set(LocalPlayer, "CameraMode", Enum.CameraMode.Classic)
            end
        end,

        Stop = function()
            restore.Restore("CameraMaxZoomDistance")
            restore.Restore("CameraMinZoomDistance")
            restore.Restore("CameraMode")
        end
    })

    -- Our own shift lock. Roblox's is turned off while ours is on.
    -- Zoom: narrows the camera's field of view (like a scope). Dawn's ESP labels keep
    -- their on-screen size by default; "ESP follows zoom" makes them grow with it.
    local zoom = {Base = nil, Billboards = {}, LastScan = 0, Action = "DawnsZoomScroll"}
    local ContextActionService = game:GetService("ContextActionService")

    local function ZoomCamera()
        return Workspace.CurrentCamera
    end

    -- Dawn's own billboards (ESP dots, names...), with their original size remembered.
    local function ScanBillboards()
        local list = {}
        local holders = {}

        pcall(function() table.insert(holders, gethui()) end)
        pcall(function() table.insert(holders, game:GetService("CoreGui")) end)
        pcall(function() table.insert(holders, LocalPlayer:FindFirstChildOfClass("PlayerGui")) end)
        table.insert(holders, Workspace)

        local guis = {}
        for _, holder in ipairs(holders) do
            pcall(function()
                for _, gui in ipairs(holder:GetChildren()) do
                    if gui.Name:match("^Dawns") and not guis[gui] then
                        guis[gui] = true
                    end
                end
            end)
        end

        for gui in pairs(guis) do
            do
                for _, item in ipairs(gui:GetDescendants()) do
                    if item:IsA("BillboardGui") then
                        if not item:GetAttribute("DawnBaseSize") then
                            item:SetAttribute("DawnBaseSize", item.Size)
                        end

                        table.insert(list, item)
                    end
                end
            end
        end

        zoom.Billboards = list
    end

    local function ScaleBillboards(factor)
        for _, item in ipairs(zoom.Billboards) do
            local base = item.Parent and item:GetAttribute("DawnBaseSize")

            if base then
                item.Size = factor == 1 and base or UDim2.new(
                    base.X.Scale, base.X.Offset * factor, base.Y.Scale, base.Y.Offset * factor)
            end
        end
    end

    Feature("Zoom", {
        Name = "Zoom",
        Section = "Camera",
        Mode = "Hold",

        Start = function()
            local camera = ZoomCamera()

            zoom.Base = camera and camera.FieldOfView or 70

            if s.ZoomScroll then
                ContextActionService:BindActionAtPriority(zoom.Action, function(_, state, input)
                    if state == Enum.UserInputState.Change and input.Position.Z ~= 0 then
                        -- Scroll up = zoom in more.
                        s.ZoomFOV = math.clamp(s.ZoomFOV * (input.Position.Z > 0 and 0.85 or 1 / 0.85), 1, zoom.Base)
                        return Enum.ContextActionResult.Sink
                    end

                    return Enum.ContextActionResult.Pass
                end, false, Enum.ContextActionPriority.High.Value + 100, Enum.UserInputType.MouseWheel)
            end
        end,

        Step = function(dt)
            local camera = ZoomCamera()

            if not camera or not zoom.Base then
                return
            end

            local target = math.clamp(s.ZoomFOV, 1, 120)
            local current = camera.FieldOfView

            if s.ZoomSmooth then
                current = current + (target - current) * math.clamp((dt or 1 / 60) * 14, 0, 1)
            else
                current = target
            end

            camera.FieldOfView = current

            if os.clock() - zoom.LastScan > 0.25 then
                zoom.LastScan = os.clock()
                ScanBillboards()
            end

            if s.ZoomScaleEsp then
                local factor = math.tan(math.rad(zoom.Base) / 2) / math.tan(math.rad(current) / 2)

                ScaleBillboards(factor)
            else
                ScaleBillboards(1)
            end
        end,

        Stop = function()
            pcall(function()
                ContextActionService:UnbindAction(zoom.Action)
            end)

            local camera = ZoomCamera()

            if camera and zoom.Base then
                camera.FieldOfView = zoom.Base
            end

            ScaleBillboards(1)
            zoom.Base = nil
        end
    })

    Feature("ShiftLock", {
        Name = "Shift lock",
        Section = "Camera",
        DefaultKey = Enum.KeyCode.LeftShift,

        Start = function()
            restore.Set(LocalPlayer, "DevEnableMouseLock", false)
        end,

        RenderStep = function()
            local _, humanoid, root = GetCharacter()

            if freecam or not humanoid or not root then
                return
            end

            UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter

            restore.Set(humanoid, "AutoRotate", false)
            restore.Set(humanoid, "CameraOffset", Vector3.new(1.75, 0, 0))

            local look = Flat(Workspace.CurrentCamera.CFrame.LookVector)

            if look.Magnitude > 0 then
                local position = root.Position

                root.CFrame = CFrame.lookAt(position, position + look)
            end
        end,

        Stop = function()
            restore.Restore("DevEnableMouseLock")
            restore.Restore("AutoRotate")
            restore.Restore("CameraOffset")

            if not freecam then
                UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            end
        end
    })

    -- World

    -- Fullbright: lights the whole map. Many games keep driving Lighting every frame, so it's
    -- re-applied on RenderStep while on. Turning it off puts back the exact values we captured
    -- when it was turned on, so it's instantly normal again.
    local Lighting = game:GetService("Lighting")
    local fbProps = {
        Brightness = 2,
        ClockTime = 14,
        FogEnd = 1e9,
        FogStart = 0,
        GlobalShadows = false,
        Ambient = Color3.fromRGB(140, 140, 140),
        OutdoorAmbient = Color3.fromRGB(140, 140, 140),
        ExposureCompensation = 0.5,
    }
    local fbOrig = nil      -- captured Lighting values
    local fbAtmos = nil     -- {inst, Density, Haze} if an Atmosphere was dimmed

    Feature("Fullbright", {
        Name = "Fullbright",
        Section = "World",

        Start = function()
            if not fbOrig then
                fbOrig = {}
                for prop in pairs(fbProps) do
                    pcall(function() fbOrig[prop] = Lighting[prop] end)
                end
            end
        end,

        RenderStep = function()
            for prop, value in pairs(fbProps) do
                pcall(function()
                    if Lighting[prop] ~= value then Lighting[prop] = value end
                end)
            end
            -- A dark atmosphere (fog) hides the map even with full lighting; thin it out.
            local atmos = Lighting:FindFirstChildOfClass("Atmosphere")
            if atmos then
                if not fbAtmos then
                    fbAtmos = {Inst = atmos, Density = atmos.Density, Haze = atmos.Haze}
                end
                if atmos.Density > 0.3 then pcall(function() atmos.Density = 0.3 end) end
            end
        end,

        Stop = function()
            if fbOrig then
                for prop, value in pairs(fbOrig) do
                    pcall(function() Lighting[prop] = value end)
                end
                fbOrig = nil
            end
            if fbAtmos and fbAtmos.Inst and fbAtmos.Inst.Parent then
                pcall(function() fbAtmos.Inst.Density = fbAtmos.Density end)
            end
            fbAtmos = nil
        end
    })

    -- Character

    local RAGDOLL_STATES = {
        Enum.HumanoidStateType.FallingDown,
        Enum.HumanoidStateType.Ragdoll
    }

    local antiRagdollHumanoid = nil

    Feature("AntiRagdoll", {
        Name = "Anti-ragdoll / anti-stun",
        Section = "Character",

        Step = function()
            local _, humanoid = GetCharacter()

            if not humanoid or on.ForceRagdoll then
                return
            end

            if antiRagdollHumanoid ~= humanoid then
                antiRagdollHumanoid = humanoid

                for _, state in ipairs(RAGDOLL_STATES) do
                    humanoid:SetStateEnabled(state, false)
                end
            end

            local state = humanoid:GetState()

            if state == Enum.HumanoidStateType.FallingDown or state == Enum.HumanoidStateType.Ragdoll then
                humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
            end

            -- Stuns often freeze you with PlatformStand.
            if humanoid.PlatformStand and not on.Fly then
                humanoid.PlatformStand = false
            end
        end,

        Stop = function()
            if antiRagdollHumanoid then
                for _, state in ipairs(RAGDOLL_STATES) do
                    pcall(function()
                        antiRagdollHumanoid:SetStateEnabled(state, true)
                    end)
                end

                antiRagdollHumanoid = nil
            end
        end
    })

    -- Real ragdoll: joints become ball sockets until it's switched off.
    local ragdoll = nil

    local function Unragdoll()
        if not ragdoll then
            return
        end

        for _, motor in ipairs(ragdoll.Motors) do
            pcall(function()
                motor.Enabled = true
            end)
        end

        for _, object in ipairs(ragdoll.Created) do
            pcall(function()
                object:Destroy()
            end)
        end

        local humanoid = ragdoll.Humanoid

        ragdoll = nil

        pcall(function()
            humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end)
    end

    local function Ragdoll(character, humanoid)
        ragdoll = {Character = character, Humanoid = humanoid, Motors = {}, Created = {}}

        for _, motor in ipairs(character:GetDescendants()) do
            if motor:IsA("Motor6D") and motor.Part0 and motor.Part1
                and motor.Name ~= "RootJoint" and motor.Name ~= "Root" then

                local a0 = Instance.new("Attachment")
                a0.CFrame = motor.C0
                a0.Parent = motor.Part0

                local a1 = Instance.new("Attachment")
                a1.CFrame = motor.C1
                a1.Parent = motor.Part1

                local socket = Instance.new("BallSocketConstraint")
                socket.Attachment0 = a0
                socket.Attachment1 = a1
                socket.Parent = motor.Parent

                motor.Enabled = false

                table.insert(ragdoll.Motors, motor)
                table.insert(ragdoll.Created, a0)
                table.insert(ragdoll.Created, a1)
                table.insert(ragdoll.Created, socket)
            end
        end

        humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
        humanoid:ChangeState(Enum.HumanoidStateType.Physics)
    end

    Feature("ForceRagdoll", {
        Name = "Force ragdoll",
        Section = "Character",

        Step = function()
            local character, humanoid = GetCharacter()

            if not humanoid then
                return
            end

            if not ragdoll or ragdoll.Character ~= character then
                Unragdoll()
                Ragdoll(character, humanoid)
            end

            if humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
                humanoid:ChangeState(Enum.HumanoidStateType.Physics)
            end
        end,

        Stop = Unragdoll
    })

    local flingParts = setmetatable({}, {__mode = "k"})

    Feature("AntiFling", {
        Name = "Anti-fling",
        Section = "Character",

        Stepped = function()
            -- Other players can't push you if their parts don't collide with you.
            for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LocalPlayer and player.Character then
                    for _, part in ipairs(player.Character:GetDescendants()) do
                        if part:IsA("BasePart") and part.CanCollide then
                            flingParts[part] = true
                            part.CanCollide = false
                        end
                    end
                end
            end

            -- And if something spins you up anyway, stop it.
            local _, _, root = GetCharacter()

            if root and root.AssemblyAngularVelocity.Magnitude > 50 then
                root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
            end
        end,

        Stop = function()
            for part in pairs(flingParts) do
                flingParts[part] = nil

                pcall(function()
                    part.CanCollide = true
                end)
            end
        end
    })

    -- Clips ---------------------------------------------------------------------
    -- Macros for the R6 emote wall glitches. Each press (button or keybind) runs once.
    --   Dance clip: face the wall, press. Plays dance2; when the right foot lands,
    --               snaps 90 degrees left (like shift lock) and holds right.
    --   Laugh clip: face the wall, press. Plays laugh; when the head is all the way
    --               back, turns 180 to face away + walks backwards into the wall +
    --               jumps, all in the same frame.

    -- Roblox's default R6 emote animation ids. A game with a different emote under
    -- the same name is treated as "not identical" and the clip stops.
    local EMOTE_IDS = {
        dance2 = {["182436842"] = true, ["182491248"] = true, ["182491277"] = true},
        laugh = {["129423131"] = true},
        cheer = {["129423030"] = true}
    }

    local DEFAULT_EMOTE = {dance2 = "182436842", laugh = "129423131", cheer = "129423030"}

    local CLIP_NAMES = {dance2 = "Dance clip: ", laugh = "Laugh clip: ", cheer = "Ledge clip: "}

    local clipRun = nil

    local function AnimationNumber(id)
        return tostring(id or ""):match("(%d+)%s*$")
    end

    -- Finds the emote in the character's Animate script and checks it's the real one.
    local function FindEmote(character, humanoid, emote)
        if humanoid.RigType ~= Enum.HumanoidRigType.R6 then
            return nil, "you need an R6 avatar (this game gave you R15)"
        end

        local animate = character:FindFirstChild("Animate")
        local holder = animate and animate:FindFirstChild(emote)

        -- The normal R6 Animate script keeps the dance/laugh ids inside its code, not
        -- as children, so most games have no holder. Use Roblox's default animation.
        if not holder then
            if not animate then
                return nil, "your character has no Animate script, so emotes are off in this game"
            end

            local animation = Instance.new("Animation")

            animation.Name = emote
            animation.AnimationId = "rbxassetid://" .. DEFAULT_EMOTE[emote]

            return animation
        end

        local animations = {}

        for _, child in ipairs(holder:GetChildren()) do
            if child:IsA("Animation") then
                local number = AnimationNumber(child.AnimationId)

                if s.ClipStrictCheck and not EMOTE_IDS[emote][number or ""] then
                    return nil, "/e " .. emote .. " in this game isn't the normal one (animation "
                        .. tostring(number) .. ")"
                end

                table.insert(animations, child)
            end
        end

        if #animations == 0 then
            return nil, "/e " .. emote .. " has no animation in this game"
        end

        -- Roblox picks one of the variants at random too; they're the same motion.
        return animations[1]
    end

    local function StartEmote(humanoid, animation, emote)
        local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid

        -- Stop whatever else is playing, like the real emote command does.
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            track:Stop(0)
        end

        local track = animator:LoadAnimation(animation)

        track.Priority = Enum.AnimationPriority.Action
        track:Play(0)

        -- Make sure it's actually our emote playing.
        local waited = 0

        while waited < 1 do
            if track.IsPlaying and track.Length > 0 then
                break
            end

            waited = waited + task.wait()
        end

        if not track.IsPlaying or track.Length <= 0 then
            track:Stop(0)
            return nil, "the " .. emote .. " emote didn't play"
        end

        local wanted = AnimationNumber(animation.AnimationId)

        for _, other in ipairs(animator:GetPlayingAnimationTracks()) do
            if other ~= track and other.Animation and other.Priority == Enum.AnimationPriority.Action
                and AnimationNumber(other.Animation.AnimationId) ~= wanted then
                track:Stop(0)
                return nil, "a different animation took over"
            end
        end

        return track
    end

    -- Holds a direction (and facing) every frame until stopped.
    local function HoldMove(run, humanoid, root, facing, direction, duration)
        local elapsed = 0

        while elapsed < duration and not run.Cancelled do
            root.CFrame = CFrame.lookAt(root.Position, root.Position + facing)
            humanoid:Move(direction, false)

            elapsed = elapsed + RunService.RenderStepped:Wait()
        end

        humanoid:Move(Vector3.new(0, 0, 0), false)
    end

    local function RunClip(id, emote)
        if clipRun then
            return
        end

        local run = {Id = id}
        clipRun = run

        task.spawn(function()
            local character, humanoid, root = GetCharacter()
            local track = nil
            local startPosition = root and root.Position
            local autoRotate = humanoid and humanoid.AutoRotate

            local function Finish(ok, message)
                if humanoid then
                    pcall(function()
                        humanoid:Move(Vector3.new(0, 0, 0), false)
                        humanoid.AutoRotate = autoRotate
                    end)
                end

                if track and s.ClipStopEmote then
                    pcall(function()
                        track:Stop()
                    end)
                end

                log(ok and "Event" or "Warning", CLIP_NAMES[emote] .. message)

                if clipRun == run then
                    clipRun = nil
                end
            end

            if not humanoid or not root or humanoid.Health <= 0 then
                return Finish(false, "didn't work, no character")
            end

            local animation, problem = FindEmote(character, humanoid, emote)

            if not animation then
                return Finish(false, "didn't work, " .. problem)
            end

            local err
            track, err = StartEmote(humanoid, animation, emote)

            if not track then
                return Finish(false, "didn't work, " .. err)
            end

            humanoid.AutoRotate = false

            local startFacing = Flat(root.CFrame.LookVector)
            local triggerAt = (emote == "dance2" and s.DanceTurnTime)
                or (emote == "cheer" and s.CheerTurnTime)
                or s.LaughTime

            -- Keep still and keep facing the same way until the moment.
            while track.TimePosition < triggerAt and track.IsPlaying and not run.Cancelled do
                root.CFrame = CFrame.lookAt(root.Position, root.Position + startFacing)
                humanoid:Move(Vector3.new(0, 0, 0), false)
                RunService.RenderStepped:Wait()
            end

            if run.Cancelled then
                return Finish(false, "cancelled")
            end

            if not track.IsPlaying then
                return Finish(false, "didn't work, the emote stopped early (lower the timing)")
            end

            if emote == "dance2" or emote == "cheer" then
                -- Sharp 90 degree turn left, then hold right.
                local facing = Flat((CFrame.lookAt(Vector3.new(), startFacing) * CFrame.Angles(0, math.rad(90), 0)).LookVector)
                local right = Flat(CFrame.lookAt(Vector3.new(), facing).RightVector)

                root.CFrame = CFrame.lookAt(root.Position, root.Position + facing)
                HoldMove(run, humanoid, root, facing, Unit(right),
                    emote == "cheer" and s.CheerHoldTime or s.DanceHoldTime)
            else
                -- Instantly turn around (face away from the wall), then walk backwards
                -- into the wall and jump, all in the same frame.
                local facing = -startFacing

                root.CFrame = CFrame.lookAt(root.Position, root.Position + facing)
                humanoid.Jump = true
                humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
                HoldMove(run, humanoid, root, facing, Unit(startFacing), s.LaughHoldTime)
            end

            if run.Cancelled then
                return Finish(false, "cancelled")
            end

            -- Did we end up on the other side of something?
            local _, _, endRoot = GetCharacter()
            local moved = endRoot and (endRoot.Position - startPosition) or Vector3.new()
            local through = false

            if moved.Magnitude > 0.5 then
                local params = RaycastParams.new()

                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = {character}

                through = Workspace:Raycast(startPosition, moved, params) ~= nil
            end

            -- Ledge clip: success is ending up higher.
            if emote == "cheer" then
                if moved.Y > 1 then
                    Finish(true, ("got up! (+%.1f studs)"):format(moved.Y))
                else
                    Finish(false, "didn't get up, try adjusting the timing")
                end
            elseif through then
                Finish(true, "went through!")
            else
                Finish(false, "didn't go through, try adjusting the timing")
            end
        end)
    end

    -- Buttons with keybinds (they run once, so no switch). Pressing again while
    -- one is running cancels it.
    local function PressClip(id, emote)
        if clipRun then
            clipRun.Cancelled = true
            return
        end

        RunClip(id, emote)
    end

    keybinds.Add("Movement.DanceClip", {
        Text = "Dance clip (/e dance2)",
        AllowModifierOnly = true,
        OnPress = function()
            PressClip("DanceClip", "dance2")
        end
    })

    keybinds.Add("Movement.LedgeClip", {
        Text = "Ledge clip (/e cheer)",
        AllowModifierOnly = true,
        OnPress = function()
            PressClip("LedgeClip", "cheer")
        end
    })

    keybinds.Add("Movement.LaughClip", {
        Text = "Laugh clip (/e laugh)",
        AllowModifierOnly = true,
        OnPress = function()
            PressClip("LaughClip", "laugh")
        end
    })

    addCleanup(function()
        if clipRun then
            clipRun.Cancelled = true
        end
    end)

    -- Snap-back detector: logs when the server silently puts you back (speed / teleport
    -- anti-cheat). Each frame it predicts where you should be from your velocity; a big
    -- difference is a snap. It then finds how many seconds ago you were at the new spot,
    -- which shows how far back the server's check looks.
    local snap = {History = {}, Last = nil, LastSnap = nil, Count = 0}

    local function SnapRoot()
        local character = LocalPlayer.Character
        return character and character:FindFirstChild("HumanoidRootPart"),
            character and character:FindFirstChildOfClass("Humanoid")
    end

    Feature("SnapDetector", {
        Name = "Snap-back detector (logs anti-cheat)",
        Section = "Character",

        Start = function()
            snap.History = {}
            snap.Last = nil
            snap.Count = 0
            log("Event", "Snap-back detector on: walk / teleport and watch the log")
        end,

        Step = function(dt)
            local root, humanoid = SnapRoot()

            if not root then
                snap.Last = nil
                return
            end

            local now = os.clock()
            local position = root.Position
            local history = snap.History

            if snap.Last and dt and dt > 0 then
                local expected = snap.Last.Position + snap.Last.Velocity * dt
                local error = (position - expected).Magnitude

                -- Over 6 studs off in one frame (and not a respawn) = something moved us.
                if error > 6 and error < 5000 then
                    -- Speed over the last second before the snap (horizontal).
                    local speed = 0
                    for i = #history, 1, -1 do
                        local entry = history[i]
                        if now - entry.Time >= 1 then
                            local flat = (snap.Last.Position - entry.Position) * Vector3.new(1, 0, 1)
                            speed = flat.Magnitude / (snap.Last.Time - entry.Time)
                            break
                        end
                    end

                    -- When were we at the spot we got put back to?
                    local bestAgo, bestDistance = nil, math.huge
                    for _, entry in ipairs(history) do
                        local distance = (entry.Position - position).Magnitude
                        if distance < bestDistance then
                            bestDistance, bestAgo = distance, now - entry.Time
                        end
                    end

                    snap.Count = snap.Count + 1
                    local since = snap.LastSnap and ("%.1fs since last"):format(now - snap.LastSnap) or "first"
                    snap.LastSnap = now

                    log("Warning", ("Snap #%d: moved %.1f studs, you were going %.1f studs/s (WalkSpeed %s). "
                        .. "Put back to where you were %s ago (%.1f studs off). %s"):format(
                        snap.Count, error, speed, humanoid and tostring(humanoid.WalkSpeed) or "?",
                        bestAgo and ("%.2fs"):format(bestAgo) or "?", bestDistance, since))

                    -- Start fresh so one snap isn't logged twice.
                    table.clear(history)
                end
            end

            table.insert(history, {Time = now, Position = position})

            while history[1] and now - history[1].Time > 5 do
                table.remove(history, 1)
            end

            snap.Last = {Time = now, Position = position, Velocity = root.AssemblyLinearVelocity}
        end,

        Stop = function()
            log("Event", ("Snap-back detector off (%d snaps logged)"):format(snap.Count))
        end
    })

    -- One loop each for all features (only runs features that are on).

    local function RunAll(field, ...)
        for _, feature in ipairs(features) do
            if on[feature.Id] and feature[field] then
                local ok, err = pcall(feature[field], ...)

                if not ok and not feature.Warned then
                    feature.Warned = true
                    log("Warning", feature.Name .. ": " .. tostring(err))
                end
            end
        end
    end

    addCleanup(RunService.Heartbeat:Connect(function(dt)
        RunAll("Step", dt)
    end))

    addCleanup(RunService.RenderStepped:Connect(function(dt)
        RunAll("RenderStep", dt)
    end))

    addCleanup(RunService.Stepped:Connect(function(_, dt)
        RunAll("Stepped", dt)
    end))

    -- Page ----------------------------------------------------------------------

    local list = ui.ScrollPage(page, "MovementList")
    local rows = {}

    local SECTIONS = {"Speed", "Flight", "Terrain", "Camera", "World", "Character", "Clips"}
    local contents = {}

    for index, name in ipairs(SECTIONS) do
        contents[name] = ui.Section(list, name, index, "Movement." .. name, index == 1)
    end

    local orders = {}

    local function NextOrder(section)
        orders[section] = (orders[section] or 0) + 1
        return orders[section]
    end

    local function Row(id)
        for _, feature in ipairs(features) do
            if feature.Id == id then
                rows[id] = modules.CreateRow("Movement." .. id, contents[feature.Section], {
                    Text = feature.Name,
                    LayoutOrder = NextOrder(feature.Section)
                })

                return rows[id]
            end
        end
    end

    local function Slider(section, text, key, range)
        return ui.Slider(contents[section], text, s, key, NextOrder(section), range)
    end

    -- A button plus its keybind on one row.
    local function ClipRow(id, text, emote)
        local row = Instance.new("Frame")

        row.Name = "Clip_" .. id
        row.BackgroundTransparency = 1
        row.BorderSizePixel = 0
        row.Size = UDim2.new(1, 0, 0, 32)
        row.LayoutOrder = NextOrder("Clips")
        row.Parent = contents.Clips

        local button = GUI.CreateWidget("Button", row, {
            Name = "Run",
            Text = text,
            Size = UDim2.new(1, -96, 1, 0)
        })

        button.OnClick:Connect(function()
            PressClip(id, emote)
        end)

        rows[id] = {
            Frame = row,
            Button = button,
            Keybind = keybinds.CreateSelector("Movement." .. id, row, {
                Name = "Keybind",
                Text = "",
                BindingWidth = 90,
                Position = UDim2.new(1, -90, 0, 0),
                Size = UDim2.fromOffset(90, 32)
            })
        }

        return rows[id]
    end

    -- Speed
    Row("WalkSpeed")
    Slider("Speed", "Walk speed", "WalkSpeed", {Min = 0, Max = 200, TypeMax = 10000})
    Row("Sprint")
    Slider("Speed", "Sprint speed", "SprintSpeed", {Min = 0, Max = 200, TypeMax = 10000})
    Row("Jump")
    Slider("Speed", "Jump power", "JumpPower", {Min = 0, Max = 500, TypeMax = 10000})
    Slider("Speed", "Jump height (games that use height)", "JumpHeight", {Min = 0, Max = 200, Step = 0.5, TypeMax = 5000})
    Row("InfiniteJump")
    Row("Gravity")
    Slider("Speed", "Gravity (Roblox default 196.2)", "Gravity", {Min = 0, Max = 400, Step = 0.5, TypeMax = 10000})
    Row("FallSpeed")
    Slider("Speed", "Max fall speed", "FallSpeed", {Min = 0, Max = 200, TypeMax = 5000})

    -- Flight
    Row("Fly")
    ui.Choice(contents.Flight, "Fly mode", s, "FlyMode", NextOrder("Flight"), {
        {Text = "Velocity (smooth)", Value = "Velocity"},
        {Text = "CFrame (snappy)", Value = "CFrame"},
        {Text = "Platform", Value = "Platform"},
        {Text = "Noclip", Value = "Noclip"}
    }, function()
        RemovePlatform()
        restore.Restore("PlatformStand")
        RestoreCollisionsIfIdle()
    end)
    Slider("Flight", "Fly speed", "FlySpeed", {Min = 1, Max = 300, TypeMax = 10000})
    ui.Toggle(contents.Flight, "Lock height (no up/down)", s, "LockHeight", NextOrder("Flight"))
    Row("VehicleFly")
    Row("Hover")
    ui.Toggle(contents.Flight, "Hover height control (Space up, down key down)", s, "HoverControl", NextOrder("Flight"))
    Slider("Flight", "Hover height change speed", "HoverSpeed", {Min = 1, Max = 100, TypeMax = 1000})
    ui.Label(contents.Flight, "WASD to move, Space up, the \"Fly / freecam down\" keybind down (LeftControl).",
        NextOrder("Flight"), {Faded = true, Height = 34})

    -- Terrain
    Row("Noclip")
    Row("Jesus")
    Row("Spider")
    Slider("Terrain", "Climb speed", "ClimbSpeed", {Min = 1, Max = 100, TypeMax = 1000})

    -- Camera
    Row("Freecam")
    Slider("Camera", "Freecam speed", "FreecamSpeed", {Min = 1, Max = 300, TypeMax = 10000})
    ui.Label(contents.Camera, "Freecam: WASD + Space / down key to move, hold right mouse to look.",
        NextOrder("Camera"), {Faded = true, Height = 34})
    Row("UnlockZoom")
    Slider("Camera", "Max zoom distance", "MaxZoom", {Min = 20, Max = 1000, TypeMax = 100000})
    Row("Zoom")
    Slider("Camera", "Zoom (field of view, lower = closer)", "ZoomFOV", {Min = 1, Max = 70, Step = 0.5})
    ui.Toggle(contents.Camera, "Smooth zoom", s, "ZoomSmooth", NextOrder("Camera"))
    ui.Toggle(contents.Camera, "Scroll to change zoom while zoomed", s, "ZoomScroll", NextOrder("Camera"))
    ui.Toggle(contents.Camera, "ESP follows zoom (labels grow when zoomed in)", s, "ZoomScaleEsp", NextOrder("Camera"))
    Row("ShiftLock")

    -- World
    Row("Fullbright")
    ui.Label(contents.World, "Lights the whole map (ignores dark/night lighting and thins heavy fog). Off restores the game's lighting instantly.",
        NextOrder("World"), {Faded = true, Height = 34})

    -- Character
    Row("AntiRagdoll")
    Row("ForceRagdoll")
    Row("AntiFling")
    Row("SnapDetector")

    -- Clips
    ui.Label(contents.Clips, "R6 only. Walk up to the wall or ledge (facing it) and press. "
        .. "Tune the timing if you don't go through.", NextOrder("Clips"), {Faded = true, Height = 46})
    ClipRow("DanceClip", "Dance clip (/e dance2)", "dance2")
    Slider("Clips", "Dance turn time (right foot lands)", "DanceTurnTime", {Min = 0.1, Max = 2, Step = 0.05})
    Slider("Clips", "Dance hold-right time", "DanceHoldTime", {Min = 0.1, Max = 2, Step = 0.05})
    ClipRow("LedgeClip", "Ledge clip (/e cheer)", "cheer")
    Slider("Clips", "Cheer turn time", "CheerTurnTime", {Min = 0.1, Max = 2, Step = 0.05})
    Slider("Clips", "Cheer hold-right time", "CheerHoldTime", {Min = 0.1, Max = 2, Step = 0.05})
    ClipRow("LaughClip", "Laugh clip (/e laugh)", "laugh")
    Slider("Clips", "Laugh time (head all the way back)", "LaughTime", {Min = 0.1, Max = 3, Step = 0.05})
    Slider("Clips", "Laugh hold-back time", "LaughHoldTime", {Min = 0.1, Max = 2, Step = 0.05})
    ui.Toggle(contents.Clips, "Stop the emote afterwards", s, "ClipStopEmote", NextOrder("Clips"))
    ui.Toggle(contents.Clips, "Only use the normal Roblox emotes", s, "ClipStrictCheck", NextOrder("Clips"))

    return {
        Rows = rows,
        IsOn = function(id)
            return on[id] == true
        end
    }
end
