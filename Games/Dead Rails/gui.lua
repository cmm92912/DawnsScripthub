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
    -- Everything gets chams (Highlight), a dot and its name under the dot, all in its
    -- color. Classes: Hostile (red), Neutral (grey, animals that don't attack),
    -- Items (white), Train, Players. Each type (e.g. "Runner Zombie", "Coal") can have
    -- its own color; otherwise it uses its class color.
    -- Roblox only draws 31 chams at once, so by default only hostiles, the train and
    -- players get them (closest first); items and neutrals get the dot + name only.

    local CLASSES = {"Hostile", "Neutral", "Items", "Train", "Players"}

    local CLASS_DEFAULTS = {
        Hostile = "FF3B3B",
        Neutral = "A0A0A0",
        Items = "FFFFFF",
        Train = "FFA531",
        Players = "4FC3FF"
    }

    local CHAM_PRIORITY = {Train = 1, Players = 2, Hostile = 3, Neutral = 4, Items = 5}

    -- Animals and other things that don't attack you.
    local NEUTRAL_WORDS = {"horse", "unicorn", "cow", "deer", "chicken", "sheep", "goat", "pig",
        "rabbit", "bunny", "mule", "donkey", "ox", "buffalo", "bison", "elk", "moose", "fox", "squirrel"}

    if type(settings.Esp2) ~= "table" then settings.Esp2 = {} end

    local esp = settings.Esp2

    if type(esp.ClassColors) ~= "table" then esp.ClassColors = {} end
    if type(esp.TypeColors) ~= "table" then esp.TypeColors = {} end
    if type(esp.MaxDistance) ~= "number" then esp.MaxDistance = 2000 end
    if type(esp.MaxChams) ~= "number" then esp.MaxChams = 31 end
    if esp.ShowDistance == nil then esp.ShowDistance = true end

    -- Which classes get chams (Roblox only draws 31): hostiles and players.
    if type(esp.Chams) ~= "table" then
        esp.Chams = {Hostile = true, Neutral = false, Items = false, Train = false, Players = true}
    end

    for class, hex in pairs(CLASS_DEFAULTS) do
        if type(esp.ClassColors[class]) ~= "string" then esp.ClassColors[class] = hex end
    end

    local function Hex(hex, fallback)
        local ok, color = pcall(Color3.fromHex, hex)

        return ok and color or Color3.fromHex(fallback or "FFFFFF")
    end

    local function ColorFor(class, typeName)
        local custom = esp.TypeColors[class .. "/" .. typeName]

        return Hex(custom or esp.ClassColors[class], CLASS_DEFAULTS[class])
    end

    local function IsNeutralName(name)
        name = name:lower()

        for _, word in ipairs(NEUTRAL_WORDS) do
            if name:find(word, 1, true) then
                return true
            end
        end

        return false
    end

    local function TypeName(model)
        return Pretty(tostring(model:GetAttribute("EntityName") or model.Name))
    end

    -- Finding things -------------------------------------------------------------------

    local function Distance(model)
        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local ok, pivot = pcall(function() return model:GetPivot().Position end)

        if not root or not ok then
            return nil
        end

        return (root.Position - pivot).Magnitude
    end

    local ENTITY_FOLDERS = {"RuntimeEnemies", "NightEnemies", "RuntimeEntities"}
    local ITEM_FOLDERS = {"RuntimeItems", "ObjectModels"}

    local enabled = {}

    -- Returns {Model, Class, Type} for everything ESP should show right now.
    local function Collect()
        local found = {}
        local seen = {}

        local function Add(model, class, typeName)
            if not seen[model] and enabled[class] then
                seen[model] = true
                table.insert(found, {Model = model, Class = class, Type = typeName})
            end
        end

        local playerCharacters = {}

        for _, player in ipairs(Players:GetPlayers()) do
            if player.Character then
                playerCharacters[player.Character] = player
            end
        end

        local function AddEntity(model)
            if not model:IsA("Model") or playerCharacters[model] then
                return
            end

            local humanoid = model:FindFirstChildOfClass("Humanoid")

            if humanoid and humanoid.Health <= 0 then
                return
            end

            local typeName = TypeName(model)
            local class = IsNeutralName(typeName) and "Neutral" or "Hostile"

            Add(model, class, typeName)
        end

        for _, folderName in ipairs(ENTITY_FOLDERS) do
            local folder = Workspace:FindFirstChild(folderName)

            for _, model in ipairs(folder and folder:GetChildren() or {}) do
                AddEntity(model)
            end
        end

        -- Loose creatures (animals etc.) sitting straight in Workspace.
        for _, child in ipairs(Workspace:GetChildren()) do
            if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") and not playerCharacters[child] then
                AddEntity(child)
            end
        end

        for _, folderName in ipairs(ITEM_FOLDERS) do
            local folder = Workspace:FindFirstChild(folderName)

            for _, model in ipairs(folder and folder:GetChildren() or {}) do
                if model:IsA("Model") or model:IsA("BasePart") then
                    Add(model, "Items", Pretty(model.Name))
                end
            end
        end

        local train = FindTrain()

        if train then
            Add(train, "Train", "Train")
        end

        for character, player in pairs(playerCharacters) do
            if player ~= LocalPlayer then
                Add(character, "Players", player.DisplayName)
            end
        end

        return found
    end

    -- Drawing --------------------------------------------------------------------------

    local espScreen = nil
    local espMarks = {}
    local onTypeSeen = nil

    local function EspHolder()
        if not espScreen or not espScreen.Parent then
            espScreen = Instance.new("ScreenGui")
            espScreen.Name = "DawnsDeadRails"
            espScreen.ResetOnSpawn = false
            espScreen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
        end

        return espScreen
    end

    local function RemoveMark(model)
        local mark = espMarks[model]

        if mark then
            espMarks[model] = nil
            pcall(function() mark.Billboard:Destroy() end)
            pcall(function() if mark.Cham then mark.Cham:Destroy() end end)
        end
    end

    local function ClearEsp()
        for model in pairs(espMarks) do
            RemoveMark(model)
        end
    end

    local function NewMark(model)
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "DR_Mark"
        billboard.Adornee = model
        billboard.AlwaysOnTop = true
        billboard.Size = UDim2.fromOffset(180, 40)
        billboard.Parent = EspHolder()

        local dot = Instance.new("Frame")
        dot.Name = "Dot"
        dot.AnchorPoint = Vector2.new(0.5, 0)
        dot.Position = UDim2.fromScale(0.5, 0)
        dot.Size = UDim2.fromOffset(8, 8)
        dot.BorderSizePixel = 0
        dot.Parent = billboard

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = dot

        local stroke = Instance.new("UIStroke")
        stroke.Thickness = 1
        stroke.Transparency = 0.3
        stroke.Parent = dot

        local name = Instance.new("TextLabel")
        name.Name = "Name"
        name.BackgroundTransparency = 1
        name.Position = UDim2.fromOffset(0, 10)
        name.Size = UDim2.new(1, 0, 0, 16)
        name.Font = Enum.Font.GothamBold
        name.TextSize = 13
        name.TextStrokeTransparency = 0.3
        name.Parent = billboard

        return {Billboard = billboard, Dot = dot, Name = name}
    end

    local function SetCham(mark, model, color, want)
        if want and not mark.Cham then
            local cham = Instance.new("Highlight")
            cham.Name = "DR_Cham"
            cham.Adornee = model
            cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            cham.FillTransparency = 0.55
            cham.OutlineTransparency = 0
            cham.Parent = EspHolder()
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

    local knownTypes = {}

    local function EspStep()
        local found = Collect()
        local current = {}
        local list = {}

        for _, entry in ipairs(found) do
            entry.Distance = Distance(entry.Model)

            if not entry.Distance or entry.Distance <= esp.MaxDistance or entry.Class == "Train" then
                table.insert(list, entry)
                current[entry.Model] = true
            end

            local key = entry.Class .. "/" .. entry.Type

            if not knownTypes[key] then
                knownTypes[key] = true

                if onTypeSeen then
                    pcall(onTypeSeen, entry.Class, entry.Type)
                end
            end
        end

        -- Closest (by class priority first) get chams.
        table.sort(list, function(a, b)
            local pa, pb = CHAM_PRIORITY[a.Class], CHAM_PRIORITY[b.Class]

            if pa ~= pb then
                return pa < pb
            end

            return (a.Distance or 0) < (b.Distance or 0)
        end)

        local chamCount = 0
        local chamLimit = math.min(esp.MaxChams, 31)

        for _, entry in ipairs(list) do
            local mark = espMarks[entry.Model] or NewMark(entry.Model)

            espMarks[entry.Model] = mark

            local color = ColorFor(entry.Class, entry.Type)
            local text = entry.Type

            if esp.ShowDistance and entry.Distance then
                text = ("%s  %dm"):format(text, math.floor(entry.Distance + 0.5))
            end

            mark.Dot.BackgroundColor3 = color
            mark.Name.TextColor3 = color
            mark.Name.Text = text

            local wantCham = esp.Chams[entry.Class] == true and chamCount < chamLimit

            if wantCham then
                chamCount = chamCount + 1
            end

            SetCham(mark, entry.Model, color, wantCham)
        end

        for model in pairs(espMarks) do
            if not current[model] or not model.Parent then
                RemoveMark(model)
            end
        end
    end

    local espRunning = false

    local function UpdateEspLoop()
        local any = false

        for _, class in ipairs(CLASSES) do
            any = any or enabled[class] == true
        end

        if any and not espRunning then
            espRunning = true

            task.spawn(function()
                while espRunning and running do
                    local ok, err = pcall(EspStep)

                    if not ok then
                        Dawn.Log("Warning", "Dead Rails ESP: " .. tostring(err))
                        task.wait(5)
                    end

                    task.wait(0.3)
                end

                ClearEsp()
            end)
        elseif not any then
            espRunning = false
            ClearEsp()
        end
    end

    for _, class in ipairs(CLASSES) do
        tab:AddModule({
            Id = "ESP." .. class,
            Name = "ESP: " .. class,

            OnEnable = function()
                enabled[class] = true
                UpdateEspLoop()
            end,

            OnDisable = function()
                enabled[class] = false

                for model, mark in pairs(espMarks) do
                    if mark and model then
                        RemoveMark(model)
                    end
                end

                UpdateEspLoop()
            end
        })
    end

    tab:Add(function()
        espRunning = false
        table.clear(enabled)
        ClearEsp()

        if espScreen then
            espScreen:Destroy()
            espScreen = nil
        end
    end)

    -- ESP page ---------------------------------------------------------------------------

    local GUI = tab.GUI
    local espPage = tab:AddTop("ESP", "ESP")
    local espList = ui.ScrollPage(espPage, "DeadRailsESP")

    local CLASS_TEXT = {
        Hostile = "Hostile entities (zombies, outlaws, gunners...)",
        Neutral = "Neutral entities (horses, unicorns...)",
        Items = "Items",
        Train = "Train",
        Players = "Players"
    }

    local typeSections = {}
    local typeOrders = {}

    for index, class in ipairs(CLASSES) do
        local section = ui.Section(espList, class, index, "DeadRails.ESP." .. class, index <= 3)

        tab:CreateModuleRow("ESP." .. class, section, {Text = CLASS_TEXT[class], LayoutOrder = 1})

        local picker = GUI.CreateWidget("ColorPicker", section, {
            Name = class .. "Color",
            Text = "Class color (everything below uses it unless changed)",
            Value = Hex(esp.ClassColors[class], CLASS_DEFAULTS[class]),
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = 2
        })

        picker.OnChanged:Connect(function(color)
            esp.ClassColors[class] = color:ToHex()
            Save()
        end)

        ui.Toggle(section, "Chams", esp.Chams, class, 3, Save)

        if class ~= "Train" and class ~= "Players" then
            ui.Label(section, "Types show up here once they've been seen:", 4, {Faded = true})
        end

        typeSections[class] = section
        typeOrders[class] = 10
    end

    -- A color row per type, added the first time that type is seen.
    onTypeSeen = function(class, typeName)
        if class == "Train" or class == "Players" then
            return
        end

        local section = typeSections[class]
        local key = class .. "/" .. typeName

        typeOrders[class] = typeOrders[class] + 1

        local row = Instance.new("Frame")
        row.Name = "Type_" .. typeName
        row.BackgroundTransparency = 1
        row.Size = UDim2.new(1, 0, 0, 34)
        row.LayoutOrder = typeOrders[class]
        row.Parent = section

        local picker = GUI.CreateWidget("ColorPicker", row, {
            Name = "Color",
            Text = typeName,
            Value = ColorFor(class, typeName),
            Size = UDim2.new(1, -96, 1, 0)
        })

        local reset = GUI.CreateWidget("Button", row, {
            Name = "UseClass",
            Text = "Class color",
            Position = UDim2.new(1, -90, 0, 2),
            Size = UDim2.fromOffset(90, 30),
            TextSize = 12
        })

        picker.OnChanged:Connect(function(color)
            esp.TypeColors[key] = color:ToHex()
            Save()
        end)

        reset.OnClick:Connect(function()
            esp.TypeColors[key] = nil
            picker:SetValue(ColorFor(class, typeName), true)
            Save()
        end)
    end

    -- Types with a saved custom color show up right away.
    for key in pairs(esp.TypeColors) do
        local class, typeName = key:match("^(%a+)/(.+)$")

        if class and typeSections[class] and not knownTypes[key] then
            knownTypes[key] = true
            pcall(onTypeSeen, class, typeName)
        end
    end

    local settingsSection = ui.Section(espList, "Settings", 10, "DeadRails.ESP.Settings", false)

    ui.Slider(settingsSection, "Max distance", esp, "MaxDistance", 1, {Min = 50, Max = 5000, TypeMax = 100000}, Save)
    ui.Slider(settingsSection, "Max chams (Roblox draws 31 at most)", esp, "MaxChams", 2, {Min = 0, Max = 31}, Save)
    ui.Toggle(settingsSection, "Show distance", esp, "ShowDistance", 3, Save)
    ui.Label(settingsSection, "Defaults: items white, hostiles red, neutrals grey. Chams are on for hostiles "
        .. "and players (closest first).", 4, {Faded = true, Height = 34})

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
