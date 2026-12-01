-- Dawn's Scriptbase
-- Games/Guts and Blackpowder/gui.lua
--
-- ESP built for this game:
--   Players  = Players:GetPlayers() -> player.Character (lives in Workspace.Players.<name>).
--              Never taken from workspace scans, so zombies can't be mistaken for players.
--   Zombies  = children of Workspace.Zombies (server "Agent" models: invisible hitboxes,
--              Humanoid named "Zombie", attribute Type, Grabbing, State value). The model
--              you actually see is Agent.ClientRef.Value (Workspace.Camera.m_Zombie), so
--              the outline goes on that; position/health come from the Agent.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

-- Roblox only draws 31 Highlights at once; leave room for players.
local MAX_ZOMBIE_CHAMS = 20

local PLAYER_COLOR = Color3.fromRGB(80, 170, 255)
local ZOMBIE_COLOR = Color3.fromRGB(255, 70, 60)
local SPECIAL_COLOR = Color3.fromRGB(255, 160, 40)
local GRAB_COLOR = Color3.fromRGB(255, 230, 50)

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("GutsAndBlackpowder")
    local function Save() Dawn.GameConfig.Save() end

    local defaults = {
        EspPlayers = true, EspZombies = true, Chams = true, Names = true,
        Distance = true, Health = true, MaxDistance = 1500
    }

    for key, value in pairs(defaults) do
        if settings[key] == nil then
            settings[key] = value
        end
    end

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "GutsAndBlackpowderMain")

    -- Drawing --------------------------------------------------------------------------

    local screen = nil
    local marks = {} -- [model] = mark

    local function Holder()
        if not screen or not screen.Parent then
            screen = Instance.new("ScreenGui")
            screen.Name = "DawnsGutsEsp"
            screen.ResetOnSpawn = false
            screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end

        return screen
    end

    local function NewMark(adornee)
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "GB_Label"
        billboard.AlwaysOnTop = true
        billboard.Size = UDim2.fromOffset(200, 34)
        billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
        billboard.LightInfluence = 0
        billboard.Adornee = adornee
        billboard.Parent = Holder()

        local text = Instance.new("TextLabel")
        text.BackgroundTransparency = 1
        text.Size = UDim2.fromScale(1, 1)
        text.Font = Enum.Font.GothamBold
        text.TextSize = 13
        text.TextStrokeTransparency = 0.35
        text.TextYAlignment = Enum.TextYAlignment.Bottom
        text.Parent = billboard

        return {Billboard = billboard, Text = text}
    end

    local function RemoveMark(model)
        local mark = marks[model]

        if mark then
            marks[model] = nil
            pcall(function() mark.Billboard:Destroy() end)
            pcall(function() if mark.Cham then mark.Cham:Destroy() end end)
        end
    end

    local function SetCham(mark, model, color, want)
        if want and model and (not mark.Cham or mark.Cham.Adornee ~= model) then
            if mark.Cham then
                mark.Cham:Destroy()
            end

            local cham = Instance.new("Highlight")
            cham.Name = "GB_Cham"
            cham.Adornee = model
            cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            cham.FillTransparency = 0.6
            cham.OutlineTransparency = 0
            cham.Parent = Holder()
            mark.Cham = cham
        elseif not want and mark.Cham then
            mark.Cham:Destroy()
            mark.Cham = nil
        end

        if mark.Cham then
            mark.Cham.FillColor = color
            mark.Cham.OutlineColor = color
        end
    end

    -- Collecting -----------------------------------------------------------------------

    local function MyRoot()
        local character = LocalPlayer.Character
        return character and character:FindFirstChild("HumanoidRootPart")
    end

    -- Every target this frame: {Key, Root, Visual, Color, Label, Dist}.
    local function Collect()
        local found = {}
        local myRoot = MyRoot()
        local origin = myRoot and myRoot.Position or Workspace.CurrentCamera.CFrame.Position

        if settings.EspPlayers then
            for _, player in ipairs(Players:GetPlayers()) do
                local character = player.Character

                if player ~= LocalPlayer and character then
                    local root = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
                    local humanoid = character:FindFirstChildOfClass("Humanoid")

                    if root and humanoid and humanoid.Health > 0 then
                        local distance = (root.Position - origin).Magnitude
                        local class = character:GetAttribute("CurrentClass") or player:GetAttribute("CurrentClass")
                        local label = player.DisplayName

                        if class and class ~= "" then
                            label = label .. " [" .. tostring(class) .. "]"
                        end

                        table.insert(found, {
                            Key = character, Root = root, Visual = character, Color = PLAYER_COLOR,
                            Label = label, Humanoid = humanoid, Dist = distance, Player = true
                        })
                    end
                end
            end
        end

        local folder = Workspace:FindFirstChild("Zombies")

        if settings.EspZombies and folder then
            for _, agent in ipairs(folder:GetChildren()) do
                if agent:IsA("Model") then
                    local root = agent:FindFirstChild("HumanoidRootPart") or agent:FindFirstChild("Head")
                    local humanoid = agent:FindFirstChild("Zombie") or agent:FindFirstChildOfClass("Humanoid")

                    if root and (not humanoid or humanoid.Health > 0) then
                        local ref = agent:FindFirstChild("ClientRef")
                        local visual = ref and ref.Value and ref.Value.Parent and ref.Value or agent
                        local kind = agent:GetAttribute("Type") or "Zombie"
                        local grabbing = agent:GetAttribute("Grabbing") == true
                        local color = grabbing and GRAB_COLOR or (kind ~= "Normal" and SPECIAL_COLOR or ZOMBIE_COLOR)
                        local label = kind == "Normal" and "Zombie" or tostring(kind)

                        if grabbing then
                            label = label .. " - GRABBING"
                        end

                        table.insert(found, {
                            Key = agent, Root = root, Visual = visual, Color = color, Label = label,
                            Humanoid = humanoid, Dist = (root.Position - origin).Magnitude, Zombie = true,
                            Priority = grabbing
                        })
                    end
                end
            end
        end

        return found
    end

    local function Step()
        local found = Collect()
        local current = {}

        -- Zombie chams go to the grabbing ones first, then the closest.
        table.sort(found, function(a, b)
            if (a.Priority or false) ~= (b.Priority or false) then
                return a.Priority == true
            end
            return a.Dist < b.Dist
        end)

        local zombieChams = 0

        for _, target in ipairs(found) do
            if target.Dist <= settings.MaxDistance then
                current[target.Key] = true

                local mark = marks[target.Key]

                if not mark then
                    mark = NewMark(target.Root)
                    marks[target.Key] = mark
                end

                if mark.Billboard.Adornee ~= target.Root then
                    mark.Billboard.Adornee = target.Root
                end

                local parts = {}

                if settings.Names then
                    table.insert(parts, target.Label)
                end

                local line2 = {}

                if settings.Health and target.Humanoid and target.Humanoid.MaxHealth > 0 then
                    table.insert(line2, ("%d HP"):format(math.ceil(target.Humanoid.Health)))
                end

                if settings.Distance then
                    table.insert(line2, ("%dm"):format(math.floor(target.Dist + 0.5)))
                end

                if #line2 > 0 then
                    table.insert(parts, table.concat(line2, " | "))
                end

                mark.Text.Text = table.concat(parts, "\n")
                mark.Text.TextColor3 = target.Color
                mark.Billboard.Enabled = #parts > 0

                local wantCham = settings.Chams

                if target.Zombie then
                    wantCham = wantCham and zombieChams < MAX_ZOMBIE_CHAMS
                    if wantCham then
                        zombieChams = zombieChams + 1
                    end
                end

                SetCham(mark, target.Visual, target.Color, wantCham)
            end
        end

        for model in pairs(marks) do
            if not current[model] or not model.Parent then
                RemoveMark(model)
            end
        end
    end

    local running = true
    local last = 0
    local connection = RunService.Heartbeat:Connect(function()
        if os.clock() - last < 0.1 then
            return
        end
        last = os.clock()

        local ok, err = pcall(Step)

        if not ok then
            Dawn.Log("Error", "Guts ESP: " .. tostring(err))
            task.wait(1)
        end
    end)

    tab:Add(function()
        running = false
        connection:Disconnect()
        for model in pairs(marks) do
            RemoveMark(model)
        end
        if screen then
            screen:Destroy()
        end
    end)

    -- Menu -----------------------------------------------------------------------------

    local section = ui.Section(list, "ESP", 1, "Guts.Esp", true)

    ui.Toggle(section, "Players (blue)", settings, "EspPlayers", 1, Save)
    ui.Toggle(section, "Zombies (red, orange = special, yellow = grabbing)", settings, "EspZombies", 2, Save)
    ui.Toggle(section, "Chams (outline through walls)", settings, "Chams", 3, Save)
    ui.Toggle(section, "Names / zombie type", settings, "Names", 4, Save)
    ui.Toggle(section, "Health", settings, "Health", 5, Save)
    ui.Toggle(section, "Distance", settings, "Distance", 6, Save)
    ui.Slider(section, "Max distance", settings, "MaxDistance", 7, {Min = 50, Max = 3000, TypeMax = 100000}, Save)
    ui.Label(section, "Players come from the player list only, zombies from Workspace.Zombies only, so they "
        .. "never mix. Roblox caps outlines at 31, so only the 20 closest zombies get one (grabbing ones first).",
        8, {Faded = true, Height = 48})

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "GutsAndBlackpowder",
            Keywords = {"Zombie", "Agent", "Round", "Objective", "Musket", "Reload", "Grab", "Gib"}
        }))
    end
end
