-- Dawn's Scriptbase
-- Universal/teleport.lua
-- Universal > Teleport:
--   Settings:  tween (glide there instead of snapping) + tween speed
--   Click TP:  module; Ctrl + left click teleports where you point
--   Players:   teleport to / follow any player (follow is a module)
--   Waypoints: save spots with a name, go back later (saved per game)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local ROW_HEIGHT = 34
local BUTTON_WIDTH = 80

local function GetRoot()
    local character = LocalPlayer.Character

    return character and character:FindFirstChild("HumanoidRootPart") or nil
end

return function(GUI, page, Options)
    local modules = Options.Modules
    local ui = Options.UI
    local addCleanup = Options.AddCleanup
    local config = Options.Config
    local gameConfig = Options.GameConfig
    local style = Options.Style
    local log = Options.Log or function() end

    local s = ui.Defaults(config.Section("Teleport"), {
        Tween = false,
        TweenSpeed = 100,
        FollowDistance = 5
    })

    local waypoints = gameConfig.Section("Waypoints")

    -- Teleporting ---------------------------------------------------------------

    local activeTween = nil

    local function TeleportTo(position)
        local root = GetRoot()

        if not root then
            return false, "No character"
        end

        if activeTween then
            activeTween:Cancel()
            activeTween = nil
        end

        -- Keep facing the same way.
        local look = root.CFrame.LookVector
        local flatLook = Vector3.new(look.X, 0, look.Z)

        if flatLook.Magnitude < 0.01 then
            flatLook = Vector3.new(0, 0, -1)
        end

        local goal = CFrame.lookAt(position, position + flatLook)

        if not s.Tween then
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            root.CFrame = goal
            return true
        end

        local distance = (root.Position - position).Magnitude
        local duration = distance / math.max(s.TweenSpeed, 1)
        local wasAnchored = root.Anchored

        root.Anchored = true

        local tween = TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), {CFrame = goal})

        activeTween = tween

        tween.Completed:Connect(function()
            if activeTween == tween then
                activeTween = nil
            end

            pcall(function()
                root.Anchored = wasAnchored
                root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            end)
        end)

        tween:Play()

        return true
    end

    local function PlayerRoot(player)
        local character = player and player.Character

        return character and character:FindFirstChild("HumanoidRootPart") or nil
    end

    -- Click TP -------------------------------------------------------------------

    local clickOn = false

    modules.Add({
        Id = "Teleport.Click",
        Name = "Click teleport",
        Group = "Universal",
        OnEnable = function() clickOn = true end,
        OnDisable = function() clickOn = false end
    })

    addCleanup(UserInputService.InputBegan:Connect(function(input, processed)
        if not clickOn or processed then
            return
        end

        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
            return
        end

        if not (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
            or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
            return
        end

        local camera = Workspace.CurrentCamera
        local mouse = UserInputService:GetMouseLocation()
        local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)

        local params = RaycastParams.new()

        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {LocalPlayer.Character}

        local result = Workspace:Raycast(ray.Origin, ray.Direction * 5000, params)

        if result then
            TeleportTo(result.Position + Vector3.new(0, 3, 0))
        end
    end))

    -- Follow ---------------------------------------------------------------------

    local followTarget = nil
    local followOn = false
    local RefreshPlayers

    modules.Add({
        Id = "Teleport.Follow",
        Name = "Follow player",
        Group = "Universal",

        OnEnable = function()
            if not followTarget or not followTarget.Parent then
                error("pick a player to follow first (Follow button in the Players list)", 0)
            end

            followOn = true
            log("Event", "Following " .. followTarget.DisplayName)

            if RefreshPlayers then
                task.defer(RefreshPlayers)
            end
        end,

        OnDisable = function()
            followOn = false

            if RefreshPlayers then
                task.defer(RefreshPlayers)
            end
        end
    })

    addCleanup(RunService.Heartbeat:Connect(function()
        if not followOn then
            return
        end

        if not followTarget or not followTarget.Parent then
            modules.SetEnabled("Teleport.Follow", false)
            return
        end

        local root = GetRoot()
        local targetRoot = PlayerRoot(followTarget)

        if root and targetRoot then
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            root.CFrame = targetRoot.CFrame * CFrame.new(0, 0, s.FollowDistance)
        end
    end))

    -- Page -----------------------------------------------------------------------

    local list = ui.ScrollPage(page, "TeleportList")

    local settingsSection = ui.Section(list, "Settings", 1, "Teleport.Settings", true)
    local clickSection = ui.Section(list, "Click teleport", 2, "Teleport.Click", true)
    local playersSection = ui.Section(list, "Players", 3, "Teleport.Players", true)
    local waypointSection = ui.Section(list, "Waypoints (this game)", 4, "Teleport.Waypoints", true)

    ui.Toggle(settingsSection, "Tween (glide instead of snapping)", s, "Tween", 1)
    ui.Slider(settingsSection, "Tween speed", s, "TweenSpeed", 2, {Min = 10, Max = 500, TypeMin = 1, TypeMax = 10000, Suffix = " studs/s"})
    ui.Slider(settingsSection, "Follow distance", s, "FollowDistance", 3, {Min = 0, Max = 30, Step = 0.5, TypeMin = -100, TypeMax = 100, Suffix = " studs"})

    local clickRow = modules.CreateRow("Teleport.Click", clickSection, {Text = "Click teleport", LayoutOrder = 1})

    ui.Label(clickSection, "Hold Ctrl and left click to teleport where you point.", 2, {Faded = true})

    local followRow = modules.CreateRow("Teleport.Follow", playersSection, {Text = "Follow player", LayoutOrder = 1})

    local followStatus = ui.Label(playersSection, "Not following anyone.", 2, {Faded = true})

    local playerList = Instance.new("Frame")

    playerList.Name = "PlayerList"
    playerList.BackgroundTransparency = 1
    playerList.Size = UDim2.new(1, 0, 0, 0)
    playerList.AutomaticSize = Enum.AutomaticSize.Y
    playerList.LayoutOrder = 3
    playerList.Parent = playersSection

    local playerLayout = Instance.new("UIListLayout")

    playerLayout.Padding = UDim.new(0, 4)
    playerLayout.SortOrder = Enum.SortOrder.LayoutOrder
    playerLayout.Parent = playerList

    local function NewRow(parent, name, text, order)
        local row = Instance.new("Frame")

        row.Name = name
        row.BackgroundTransparency = 1
        row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
        row.LayoutOrder = order
        row.Parent = parent

        local label = ui.Label(row, text, 0)

        label.Size = UDim2.new(1, -(BUTTON_WIDTH * 2 + 12), 1, 0)
        label.TextTruncate = Enum.TextTruncate.AtEnd

        return row
    end

    local function RowButton(row, name, text, slot, onClick)
        local button = GUI.CreateWidget("Button", row, {
            Name = name,
            Text = text,
            TextSize = 13,
            Position = UDim2.new(1, -(BUTTON_WIDTH * slot + 6 * (slot - 1)), 0, 2),
            Size = UDim2.fromOffset(BUTTON_WIDTH, ROW_HEIGHT - 4)
        })

        button.OnClick:Connect(onClick)

        return button
    end

    local playerWidgets = {}

    local function ClearWidgets(widgets, container)
        for _, widget in ipairs(widgets) do
            pcall(function() widget:Destroy() end)
        end

        table.clear(widgets)

        for _, child in ipairs(container:GetChildren()) do
            if child:IsA("GuiObject") then
                child:Destroy()
            end
        end
    end

    RefreshPlayers = function()
        if playerList.Parent == nil then
            return
        end

        ClearWidgets(playerWidgets, playerList)

        local others = {}

        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer then
                table.insert(others, player)
            end
        end

        table.sort(others, function(a, b)
            return string.lower(a.DisplayName) < string.lower(b.DisplayName)
        end)

        if #others == 0 then
            ui.Label(playerList, "Nobody else is here.", 1, {Faded = true})
        end

        for index, player in ipairs(others) do
            local text = player.DisplayName

            if player.DisplayName ~= player.Name then
                text = text .. "  (@" .. player.Name .. ")"
            end

            local row = NewRow(playerList, "Player_" .. player.Name, text, index)
            local following = followOn and followTarget == player

            table.insert(playerWidgets, RowButton(row, "Teleport", "Teleport", 2, function()
                local targetRoot = PlayerRoot(player)

                if targetRoot then
                    TeleportTo(targetRoot.Position + targetRoot.CFrame.LookVector * -3)
                end
            end))

            table.insert(playerWidgets, RowButton(row, "Follow", following and "Unfollow" or "Follow", 1, function()
                if followOn and followTarget == player then
                    modules.SetEnabled("Teleport.Follow", false)
                else
                    followTarget = player
                    modules.SetEnabled("Teleport.Follow", false)
                    modules.SetEnabled("Teleport.Follow", true)
                end

                RefreshPlayers()
            end))
        end

        if followOn and followTarget then
            followStatus.Text = "Following " .. followTarget.DisplayName .. "."
        elseif followTarget then
            followStatus.Text = "Follow target: " .. followTarget.DisplayName .. " (switch on to follow)."
        else
            followStatus.Text = "Not following anyone. Press Follow on a player."
        end
    end

    local refreshQueued = false

    local function QueueRefresh()
        if refreshQueued then
            return
        end

        refreshQueued = true

        task.delay(0.3, function()
            refreshQueued = false
            RefreshPlayers()
        end)
    end

    addCleanup(Players.PlayerAdded:Connect(QueueRefresh))
    addCleanup(Players.PlayerRemoving:Connect(QueueRefresh))

    -- Waypoints

    local nameField = GUI.CreateWidget("TextField", waypointSection, {
        Name = "WaypointName",
        Placeholder = "Waypoint name",
        MaxLength = 40,
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 1
    })

    local saveButton = ui.Button(waypointSection, "Save current spot", 2, nil, 180)

    local waypointList = Instance.new("Frame")

    waypointList.Name = "WaypointList"
    waypointList.BackgroundTransparency = 1
    waypointList.Size = UDim2.new(1, 0, 0, 0)
    waypointList.AutomaticSize = Enum.AutomaticSize.Y
    waypointList.LayoutOrder = 3
    waypointList.Parent = waypointSection

    local waypointLayout = Instance.new("UIListLayout")

    waypointLayout.Padding = UDim.new(0, 4)
    waypointLayout.SortOrder = Enum.SortOrder.LayoutOrder
    waypointLayout.Parent = waypointList

    local waypointWidgets = {}
    local RefreshWaypoints

    RefreshWaypoints = function()
        ClearWidgets(waypointWidgets, waypointList)

        if #waypoints == 0 then
            ui.Label(waypointList, "No waypoints saved for this game yet.", 1, {Faded = true})
        end

        for index, point in ipairs(waypoints) do
            local row = NewRow(waypointList, "Waypoint_" .. index, tostring(point.Name), index)

            table.insert(waypointWidgets, RowButton(row, "Go", "Go", 2, function()
                TeleportTo(Vector3.new(point.X, point.Y, point.Z))
            end))

            table.insert(waypointWidgets, RowButton(row, "Delete", "Delete", 1, function()
                local position = table.find(waypoints, point)

                if position then
                    table.remove(waypoints, position)
                    gameConfig.Save()
                    task.defer(RefreshWaypoints)
                end
            end))
        end
    end

    saveButton.OnClick:Connect(function()
        local root = GetRoot()

        if not root then
            return
        end

        local name = nameField:GetText()

        if name == nil or name:gsub("%s", "") == "" then
            name = "Waypoint " .. (#waypoints + 1)
        end

        local position = root.Position

        table.insert(waypoints, {
            Name = name,
            X = math.floor(position.X * 100 + 0.5) / 100,
            Y = math.floor(position.Y * 100 + 0.5) / 100,
            Z = math.floor(position.Z * 100 + 0.5) / 100
        })

        gameConfig.Save()
        nameField:Clear()
        log("Event", "Waypoint saved: " .. name)
        RefreshWaypoints()
    end)

    RefreshPlayers()
    RefreshWaypoints()

    return {
        TeleportTo = TeleportTo,
        RefreshPlayers = RefreshPlayers,
        ClickRow = clickRow,
        FollowRow = followRow
    }
end
