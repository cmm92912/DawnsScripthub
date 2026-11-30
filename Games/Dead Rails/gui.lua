-- Dawn's Scriptbase
-- Games/Dead Rails/gui.lua
--
-- Builds the Dead Rails tab (rebuilt on every Universal update; anything it starts
-- goes to tab:Add so it's stopped first).
--
--   Main   lobby or round, your bonds, and your challenges. Challenges are read off
--          the game's challenge board (PlayerGui.ChallengeGui) whenever it exists,
--          and remembered for this game, so they still show during a round.
--
--   ESP    (rounds) items by kind (valuables, weapons, ammo, healing, fuel, other)
--          from Workspace.RuntimeItems / ObjectModels, and enemies from
--          Workspace.RuntimeEnemies / NightEnemies. Names + distance, optional boxes.
--   HUD    (rounds) white text under the money counter: money, time, cycle (with the
--          night type, from which night enemies are out), finish timer (10 min from
--          joining), fuel (train gauge) and biome (closest baseplate).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local REFRESH_INTERVAL = 2

local function Trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Item kinds, by the model's name (lowercase, e.g. gold_bar, ammo_light).
local KINDS = {"Valuables", "Weapons", "Ammo", "Healing", "Fuel", "Other"}

local KIND_COLORS = {
    Valuables = Color3.fromRGB(255, 215, 70),
    Weapons = Color3.fromRGB(255, 120, 60),
    Ammo = Color3.fromRGB(200, 200, 200),
    Healing = Color3.fromRGB(110, 235, 120),
    Fuel = Color3.fromRGB(150, 110, 80),
    Other = Color3.fromRGB(150, 190, 255)
}

local VALUABLE = {"gold", "silver", "money", "bond", "jewel", "watch", "statue", "painting", "vase", "nugget"}
local WEAPON = {"revolver", "shotgun", "rifle", "crossbow", "bow", "gun", "cannon", "ballista", "molotov",
    "dynamite", "sword", "axe", "knife", "pickaxe", "tomahawk", "sabre", "saber", "musket", "carbine", "mauser"}
local HEALING = {"bandage", "snake_oil", "cure", "medkit", "health"}
local FUEL = {"coal", "fuel", "log", "wood"}

local function HasAny(name, list)
    for _, word in ipairs(list) do
        if name:find(word, 1, true) then
            return true
        end
    end

    return false
end

local function KindOf(name)
    name = name:lower()

    if name:find("ammo", 1, true) then return "Ammo" end
    if HasAny(name, VALUABLE) then return "Valuables" end
    if HasAny(name, HEALING) then return "Healing" end
    if HasAny(name, FUEL) then return "Fuel" end
    if HasAny(name, WEAPON) then return "Weapons" end

    return "Other"
end

-- "navy_revolver" -> "Navy Revolver"
local function Pretty(name)
    return (name:gsub("^Model_", ""):gsub("_", " "):gsub("(%a)([%w]*)", function(first, rest)
        return first:upper() .. rest
    end))
end

-- Reads every challenge card on the board: {Title, Goal, Percent, Bonds, Stars}.
-- A card is the frame whose own labels include "...% Completed".
local function ReadChallenges(board)
    local list = {}

    for _, holder in ipairs(board:GetDescendants()) do
        if holder:IsA("GuiObject") and not holder:IsA("TextLabel") then
            local texts = {}

            for _, child in ipairs(holder:GetChildren()) do
                if child:IsA("TextLabel") then
                    table.insert(texts, Trim(child.ContentText ~= "" and child.ContentText or child.Text))
                end
            end

            local percent = nil

            for _, text in ipairs(texts) do
                percent = percent or text:match("^(%d+)%%%s*[Cc]ompleted")
            end

            if percent and #texts >= 3 then
                local card = {Percent = tonumber(percent), Title = "", Goal = ""}
                local others = {}

                for _, text in ipairs(texts) do
                    if not text:match("[Cc]ompleted$") then
                        table.insert(others, text)
                    end
                end

                card.Title = others[1] or ""
                card.Goal = others[2] or ""

                -- Rewards: the numbers in the card's inner frames (bonds, then stars).
                local numbers = {}

                for _, inner in ipairs(holder:GetDescendants()) do
                    if inner:IsA("TextLabel") and inner.Parent ~= holder then
                        local number = tonumber(Trim(inner.Text))

                        if number then
                            table.insert(numbers, number)
                        end
                    end
                end

                card.Bonds = numbers[1]
                card.Stars = numbers[2]

                table.insert(list, card)
            end
        end
    end

    return list
end

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("DeadRails")

    if type(settings.Challenges) ~= "table" then settings.Challenges = {} end

    local function Save()
        Dawn.GameConfig.Save()
    end

    local function PlaceType()
        local value = ReplicatedStorage:FindFirstChild("PlaceType")

        return value and value:IsA("StringValue") and value.Value or "Round"
    end

    -- Page -----------------------------------------------------------------------

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "DeadRailsMain")

    local info = ui.Section(list, "Info", 1, "DeadRails.Info", true)
    local placeLabel = ui.Label(info, "", 1)
    local bondsLabel = ui.Label(info, "", 2)

    local challengeSection = ui.Section(list, "Challenges", 2, "DeadRails.Challenges", true)
    local statusLabel = ui.Label(challengeSection, "", 1, {Faded = true, Height = 34})
    local rows = {}

    local function ShowChallenges()
        for _, row in ipairs(rows) do
            row:Destroy()
        end

        table.clear(rows)

        for index, card in ipairs(settings.Challenges.List or {}) do
            local rewards = {}

            if card.Bonds then table.insert(rewards, card.Bonds .. " bonds") end
            if card.Stars then table.insert(rewards, card.Stars .. " stars") end

            local text = ("%s  ·  %d%%\n%s%s"):format(
                card.Title, card.Percent or 0, card.Goal,
                #rewards > 0 and ("  ·  " .. table.concat(rewards, ", ")) or "")

            local label = ui.Label(challengeSection, text, index + 1, {Height = 42})

            label.TextColor3 = (card.Percent or 0) >= 100
                and Color3.fromRGB(120, 230, 140) or label.TextColor3

            table.insert(rows, label)
        end

        if not settings.Challenges.List or #settings.Challenges.List == 0 then
            statusLabel.Text = "Open the challenge board in the lobby once and they'll show up here."
        else
            statusLabel.Text = "From the board, " .. os.date("%b %d %H:%M", settings.Challenges.Time or 0)
                .. (settings.Challenges.Reset and ("  ·  " .. settings.Challenges.Reset) or "")
        end
    end

    local lastSignature = nil

    local function Refresh()
        placeLabel.Text = "Place: " .. PlaceType()

        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local bondCount = playerGui and playerGui:FindFirstChild("BondDisplay", false)

        bondCount = bondCount and bondCount:FindFirstChild("BondCount", true)
        bondsLabel.Text = "Bonds: " .. (bondCount and Trim(bondCount.Text) or "?")

        local board = playerGui and playerGui:FindFirstChild("ChallengeGui")

        if board then
            local cards = ReadChallenges(board)

            if #cards > 0 then
                local reset = nil

                for _, label in ipairs(board:GetDescendants()) do
                    if label:IsA("TextLabel") and label.Text:match("^Resets in") then
                        reset = Trim(label.Text)
                    end
                end

                local parts = {}

                for _, card in ipairs(cards) do
                    table.insert(parts, card.Title .. card.Percent)
                end

                local signature = table.concat(parts, "|")

                if signature ~= lastSignature then
                    lastSignature = signature
                    settings.Challenges = {List = cards, Time = os.time(), Reset = reset}
                    Save()
                    ShowChallenges()
                end
            end
        end
    end

    ui.Button(challengeSection, "Refresh", 100, function()
        lastSignature = nil
        pcall(Refresh)
    end)

    ShowChallenges()

    local running = true

    tab:Add(function()
        running = false
    end)

    task.spawn(function()
        while running do
            local ok, err = pcall(Refresh)

            if not ok then
                Dawn.Log("Warning", "Dead Rails: " .. tostring(err))
                task.wait(10)
            end

            task.wait(REFRESH_INTERVAL)
        end
    end)

    -- Round HUD -----------------------------------------------------------------------
    -- White text under the game's money counter (mid-left): money, time, cycle,
    -- finish timer, fuel, biome. Only during rounds.

    local FINISH_SECONDS = 600

    if settings.HUD == nil then settings.HUD = true end

    local LightingService = game:GetService("Lighting")

    local function FindTrain()
        for _, child in ipairs(Workspace:GetChildren()) do
            if child:IsA("Model") and child:GetAttribute("Stopped") ~= nil
                and child:FindFirstChild("RequiredComponents") then
                return child
            end
        end

        return nil
    end

    local function FuelPercent(train)
        local fuel = train:FindFirstChild("Fuel", true)
        local gauge = fuel and fuel:FindFirstChild("Gauge", true)

        if not gauge then
            return nil
        end

        local bar = gauge:FindFirstChildWhichIsA("GuiObject") or gauge
        local scale = math.max(bar.Size.Y.Scale, bar.Size.X.Scale)

        return math.floor(math.clamp(scale, 0, 1) * 100 + 0.5)
    end

    local function Clock()
        local time = LightingService.ClockTime
        local hours = math.floor(time)
        local minutes = math.floor((time - hours) * 60)
        local suffix = hours >= 12 and "PM" or "AM"
        local shown = hours % 12

        if shown == 0 then shown = 12 end

        return ("%d:%02d %s"):format(shown, minutes, suffix), time
    end

    -- Night type from the night enemies that are out (Vampire, Werewolf...).
    local function NightType()
        local folder = Workspace:FindFirstChild("NightEnemies")
        local counts = {}

        for _, enemy in ipairs(folder and folder:GetChildren() or {}) do
            local name = tostring(enemy:GetAttribute("EntityName") or enemy.Name):gsub("^Model_", "")
            local kind = name:match("Vampire") and "Vampire" or name:match("Werewolf") and "Werewolf"
                or name:match("Zombie") and "Zombie" or nil

            if kind then
                counts[kind] = (counts[kind] or 0) + 1
            end
        end

        local best, most = nil, 0

        for kind, count in pairs(counts) do
            if count > most then
                best, most = kind, count
            end
        end

        return best and (best .. " night") or "Normal night"
    end

    -- Biome of the closest baseplate (each has a Biome attribute, e.g. BloodDesert).
    local function Biome()
        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local folder = Workspace:FindFirstChild("Baseplates")

        if not root or not folder then
            return nil
        end

        local best, bestDistance = nil, math.huge

        for _, plate in ipairs(folder:GetChildren()) do
            local biome = plate:GetAttribute("Biome")

            if biome then
                local ok, position = pcall(function() return plate:GetPivot().Position end)

                if ok then
                    local offset = position - root.Position
                    local distance = Vector2.new(offset.X, offset.Z).Magnitude

                    if distance < bestDistance then
                        best, bestDistance = biome, distance
                    end
                end
            end
        end

        return best and tostring(best):gsub("(%l)(%u)", "%1 %2") or nil
    end

    local hud = nil
    local hudWarned = false
    local hudLines = {}
    local HUD_ORDER = {"Money", "Time", "Cycle", "Finish", "Fuel", "Distance", "Biome"}

    local function BuildHud()
        hud = Instance.new("ScreenGui")
        hud.Name = "DawnsDeadRailsHud"
        hud.ResetOnSpawn = false
        hud.IgnoreGuiInset = true
        hud.DisplayOrder = 5
        hud.Parent = Dawn.GuiData.Screen:GetInstance().Parent

        local frame = Instance.new("Frame")
        frame.BackgroundTransparency = 1
        frame.AnchorPoint = Vector2.new(0, 0.5)
        frame.Position = UDim2.new(0, 22, 0.5, 0)
        frame.Size = UDim2.fromOffset(320, 7 * 24)
        frame.Parent = hud

        local layout = Instance.new("UIListLayout")
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding = UDim.new(0, 2)
        layout.Parent = frame

        for index, key in ipairs(HUD_ORDER) do
            local label = Instance.new("TextLabel")
            label.Name = key
            label.BackgroundTransparency = 1
            label.Size = UDim2.new(1, 0, 0, 22)
            label.LayoutOrder = index
            label.Font = Enum.Font.GothamBold
            label.TextSize = 18
            label.TextColor3 = Color3.new(1, 1, 1)
            label.TextStrokeTransparency = 0.4
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Text = ""
            label.Parent = frame

            hudLines[key] = label
        end
    end

    -- The game's own money counter is hidden while ours is up.
    local hiddenMoney = nil

    local function HideGameMoney(hide)
        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local moneyGui = playerGui and playerGui:FindFirstChild("MoneyGui")

        if hide and moneyGui and moneyGui:IsA("LayerCollector") and moneyGui.Enabled then
            moneyGui.Enabled = false
            hiddenMoney = moneyGui
        elseif not hide and hiddenMoney then
            pcall(function() hiddenMoney.Enabled = true end)
            hiddenMoney = nil
        end
    end

    local function DialText(train, name)
        local dial = train:FindFirstChild(name, true)
        local label = dial and dial:FindFirstChildWhichIsA("TextLabel", true)

        return label and Trim(label.Text) or nil
    end

    local function RefreshHud()
        local show = settings.HUD and PlaceType() ~= "Lobby"

        if not show then
            if hud then
                hud.Enabled = false
            end

            HideGameMoney(false)
            return
        end

        HideGameMoney(true)

        if not hud or not hud.Parent then
            BuildHud()
        end

        hud.Enabled = true

        local stats = LocalPlayer:FindFirstChild("leaderstats")
        local money = stats and stats:FindFirstChild("Money")
        local clockText, clock = Clock()
        local isNight = clock < 6 or clock >= 18
        local left = FINISH_SECONDS - Workspace.DistributedGameTime
        local train = FindTrain()
        local fuel = train and FuelPercent(train)

        hudLines.Money.Text = "Money: $" .. (money and tostring(money.Value) or "?")
        hudLines.Time.Text = "Time: " .. clockText
        hudLines.Cycle.Text = "Cycle: " .. (isNight and NightType() or "Day")
        hudLines.Finish.Text = left > 0
            and ("Finish timer: %d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
            or "Finish timer: ready"
        hudLines.Fuel.Text = "Fuel: " .. (fuel and (fuel .. "%") or "?")

        local distance = train and DialText(train, "DistanceDial")

        hudLines.Distance.Text = "Distance: " .. ((distance and distance ~= "") and distance or "?")
        hudLines.Biome.Text = "Biome: " .. (Biome() or "?")
    end

    task.spawn(function()
        while running do
            local ok, err = pcall(RefreshHud)

            if not ok and not hudWarned then
                hudWarned = true
                Dawn.Log("Warning", "Dead Rails HUD: " .. tostring(err))
            end

            task.wait(0.25)
        end
    end)

    tab:Add(function()
        HideGameMoney(false)

        if hud then
            hud:Destroy()
            hud = nil
        end
    end)

    local hudSection = ui.Section(list, "Round HUD", 3, "DeadRails.Hud", true)

    ui.Toggle(hudSection, "Show the round HUD (replaces the money counter)", settings, "HUD", 1, Save)
    ui.Label(hudSection, "Money, time, cycle (day / night type), finish timer (10 min from joining "
        .. "the round), fuel, train distance and biome.", 2, {Faded = true, Height = 34})

    -- ESP --------------------------------------------------------------------------

    if type(settings.ESP) ~= "table" then settings.ESP = {} end

    local esp = settings.ESP

    if type(esp.MaxDistance) ~= "number" then esp.MaxDistance = 1500 end
    if esp.Boxes == nil then esp.Boxes = false end
    if esp.ShowDistance == nil then esp.ShowDistance = true end

    for _, kind in ipairs(KINDS) do
        if esp[kind] == nil then esp[kind] = kind ~= "Other" end
    end

    local screen = nil
    local marks = {}

    local function Holder()
        if not screen or not screen.Parent then
            screen = Instance.new("ScreenGui")
            screen.Name = "DawnsDeadRails"
            screen.ResetOnSpawn = false
            screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end

        return screen
    end

    local function Unmark(model)
        local mark = marks[model]

        if mark then
            marks[model] = nil
            pcall(function() mark.Label:Destroy() end)
            pcall(function() if mark.Box then mark.Box:Destroy() end end)
        end
    end

    local function ClearGroup(group)
        for model, mark in pairs(marks) do
            if mark.Group == group then
                Unmark(model)
            end
        end
    end

    local function Mark(model, group, text, color)
        local mark = marks[model]

        if not mark then
            local label = Instance.new("BillboardGui")
            label.Name = "DR_" .. group
            label.Adornee = model
            label.AlwaysOnTop = true
            label.Size = UDim2.fromOffset(160, 32)
            label.StudsOffset = Vector3.new(0, 2.5, 0)
            label.Parent = Holder()

            local textLabel = Instance.new("TextLabel")
            textLabel.BackgroundTransparency = 1
            textLabel.Size = UDim2.fromScale(1, 1)
            textLabel.TextSize = 14
            textLabel.Font = Enum.Font.GothamBold
            textLabel.TextStrokeTransparency = 0.3
            textLabel.Parent = label

            mark = {Label = label, Text = textLabel, Group = group}
            marks[model] = mark
        end

        if esp.Boxes and not mark.Box then
            local box = Instance.new("SelectionBox")
            box.Adornee = model
            box.LineThickness = 0.05
            box.SurfaceTransparency = 0.85
            box.Parent = Holder()
            mark.Box = box
        elseif not esp.Boxes and mark.Box then
            mark.Box:Destroy()
            mark.Box = nil
        end

        mark.Text.Text = text
        mark.Text.TextColor3 = color

        if mark.Box then
            mark.Box.Color3 = color
            mark.Box.SurfaceColor3 = color
        end
    end

    local function Distance(model)
        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local ok, pivot = pcall(function() return model:GetPivot().Position end)

        if not root or not ok then
            return nil
        end

        return (root.Position - pivot).Magnitude
    end

    local function Label(name, distance)
        if esp.ShowDistance and distance then
            return ("%s  %dm"):format(name, math.floor(distance + 0.5))
        end

        return name
    end

    local function Scan(group, folders, describe)
        local seen = {}

        for _, folderName in ipairs(folders) do
            local folder = Workspace:FindFirstChild(folderName)

            for _, model in ipairs(folder and folder:GetChildren() or {}) do
                if model:IsA("Model") or model:IsA("BasePart") then
                    local distance = Distance(model)

                    -- No distance (no character yet): still show it, without the number.
                    if not distance or distance <= esp.MaxDistance then
                        local text, color = describe(model, distance)

                        if text then
                            Mark(model, group, text, color)
                            seen[model] = true
                        end
                    end
                end
            end
        end

        for model, mark in pairs(marks) do
            if mark.Group == group and (not seen[model] or not model.Parent) then
                Unmark(model)
            end
        end
    end

    local on = {}

    local function Loop(group, folders, describe)
        task.spawn(function()
            while on[group] and running do
                local ok, err = pcall(Scan, group, folders, describe)

                if not ok then
                    Dawn.Log("Warning", "Dead Rails ESP: " .. tostring(err))
                    task.wait(5)
                end

                task.wait(0.4)
            end

            ClearGroup(group)
        end)
    end

    local ITEM_FOLDERS = {"RuntimeItems", "ObjectModels"}
    local ENEMY_FOLDERS = {"RuntimeEnemies", "NightEnemies"}

    local function DescribeItem(model, distance)
        local kind = KindOf(model.Name)

        if not esp[kind] then
            return nil
        end

        return Label(Pretty(model.Name), distance), KIND_COLORS[kind]
    end

    local function DescribeEnemy(model, distance)
        local humanoid = model:FindFirstChildOfClass("Humanoid")

        if humanoid and humanoid.Health <= 0 then
            return nil
        end

        local name = model:GetAttribute("EntityName") or model.Name
        local text = Label(Pretty(tostring(name)), distance)

        if humanoid then
            text = text .. ("  %d hp"):format(math.floor(humanoid.Health + 0.5))
        end

        return text, Color3.fromRGB(255, 70, 70)
    end

    local function AddEspModule(id, name, group, folders, describe)
        tab:AddModule({
            Id = id,
            Name = name,

            OnEnable = function()
                on[group] = true
                Loop(group, folders, describe)
            end,

            OnDisable = function()
                on[group] = false
                ClearGroup(group)
            end
        })
    end

    AddEspModule("ESP.Items", "ESP: Items", "Items", ITEM_FOLDERS, DescribeItem)
    AddEspModule("ESP.Enemies", "ESP: Enemies", "Enemies", ENEMY_FOLDERS, DescribeEnemy)

    tab:Add(function()
        on.Items = false
        on.Enemies = false

        for model in pairs(marks) do
            Unmark(model)
        end

        if screen then
            screen:Destroy()
            screen = nil
        end
    end)

    local espPage = tab:AddTop("ESP", "ESP")
    local espList = ui.ScrollPage(espPage, "DeadRailsESP")
    local espSection = ui.Section(espList, "ESP", 1, "DeadRails.ESP", true)
    local order = 0

    local function Next()
        order = order + 1
        return order
    end

    tab:CreateModuleRow("ESP.Items", espSection, {Text = "Items", LayoutOrder = Next()})

    for _, kind in ipairs(KINDS) do
        ui.Toggle(espSection, "   " .. kind, esp, kind, Next(), Save)
    end

    tab:CreateModuleRow("ESP.Enemies", espSection, {Text = "Enemies", LayoutOrder = Next()})
    ui.Slider(espSection, "Max distance", esp, "MaxDistance", Next(), {Min = 50, Max = 5000, TypeMax = 100000}, Save)
    ui.Toggle(espSection, "Show distance", esp, "ShowDistance", Next(), Save)
    ui.Toggle(espSection, "Boxes", esp, "Boxes", Next(), Save)
    ui.Label(espSection, "Gold = valuables, orange = weapons, grey = ammo, green = healing, "
        .. "brown = fuel, blue = other, red = enemies.", Next(), {Faded = true, Height = 34})

    -- Extras for Other > Tools (dumps + recordings)

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "DeadRails",
            Keywords = {"Bond", "Vampire", "Outlaw", "Zombie", "Soup", "Gold", "Silver", "Fuel",
                "Coal", "Train", "Firebox", "Challenge", "Objective", "Corpse", "Ammo"},
            NeverCollapse = {"Bond"}
        }))
    end
end
