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
    name = tostring(name):gsub("^Model_", ""):gsub("_", " "):gsub("(%l)(%u)", "%1 %2")

    return (name:gsub("(%a)([%w']*)", function(first, rest)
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

    -- Cursor: Dead Rails locks and hides the mouse through its own MouseController
    -- (ReplicatedStorage.Client.Game.Controllers.MouseController). While the Dawn menu is open we
    -- ask it to unlock, the same way the game does for its photo capture.
    do
        local controller
        local function Find()
            if controller then return controller end
            if type(getgc) ~= "function" then return nil end
            for _, t in ipairs(getgc(true)) do
                if type(t) == "table" and rawget(t, "requestUnlock") and rawget(t, "releaseUnlock") and rawget(t, "_unlockRequests") then
                    controller = t
                    break
                end
            end
            return controller
        end

        local unlocked = false
        local function Set(open)
            local mc = Find()
            if not mc then return end
            if open and not unlocked then
                unlocked = true
                pcall(mc.requestUnlock, "DawnMenu")
                pcall(mc.setMouseIconVisible, true)
            elseif not open and unlocked then
                unlocked = false
                pcall(mc.releaseUnlock, "DawnMenu")
            end
        end

        if Dawn.OnMenuToggle then
            local disconnect = Dawn.OnMenuToggle(Set)
            tab:Add(function()
                disconnect()
                Set(false)
            end)
        end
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

    -- Raw readings off the fuel gauge, to work out which one moves with fuel.
    local function FuelRaw(train)
        local fuel = train:FindFirstChild("Fuel", true)
        local parts = {}

        for _, child in ipairs(fuel and fuel:GetDescendants() or {}) do
            if child:IsA("GuiObject") then
                local text = child:IsA("TextLabel") and (" text=\"" .. Trim(child.Text) .. "\"") or ""

                table.insert(parts, ("%s rot=%.1f size=%.2f,%.2f pos=%.2f,%.2f%s"):format(
                    child.Name, child.Rotation, child.Size.X.Scale, child.Size.Y.Scale,
                    child.Position.X.Scale, child.Position.Y.Scale, text))
            end
        end

        return table.concat(parts, " | ")
    end

    -- The fuel gauge is a needle (Gauge.Rotation). Rotation 0 points right and goes
    -- clockwise; "Empty" is bottom-left (135) and "Full" bottom-right (405 = 45),
    -- a 270 degree sweep over the top.
    local GAUGE_EMPTY = 135
    local GAUGE_SWEEP = 270

    local function FuelPercent(train)
        local fuel = train:FindFirstChild("Fuel", true)
        local gauge = fuel and fuel:FindFirstChild("Gauge", true)

        if not gauge then
            return nil
        end

        local angle = gauge.Rotation % 360

        if angle < GAUGE_EMPTY - 20 then
            angle = angle + 360
        end

        local percent = (angle - GAUGE_EMPTY) / GAUGE_SWEEP * 100

        return math.floor(math.clamp(percent, 0, 100) + 0.5)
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

    -- Weather / night type: the lighting preset (ReplicatedStorage.Assets.
    -- LightingPresets.<Name>.Day/Night) closest to the current lighting.
    local PRESET_KEYS = {"Ambient", "OutdoorAmbient", "ColorShift_Top"}

    -- Friendlier names for some presets.
    local PRESET_NAMES = {
        BloodMoon = "Blood Moon - Vampires"
    }

    local function ColorDistance(a, b)
        if typeof(a) ~= "Color3" or typeof(b) ~= "Color3" then
            return 0
        end

        return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
    end

    local function CurrentPreset(isNight)
        local assets = ReplicatedStorage:FindFirstChild("Assets")
        local presets = assets and assets:FindFirstChild("LightingPresets")

        if not presets then
            return nil
        end

        local best, bestScore = nil, math.huge

        for _, folder in ipairs(presets:GetChildren()) do
            local config = folder:IsA("Folder") and folder:FindFirstChild(isNight and "Night" or "Day")

            if config then
                local score = math.abs((config:GetAttribute("Brightness") or 0) - LightingService.Brightness) * 0.3

                for _, key in ipairs(PRESET_KEYS) do
                    local ok, value = pcall(function() return LightingService[key] end)

                    if ok then
                        score = score + ColorDistance(config:GetAttribute(key), value)
                    end
                end

                if score < bestScore then
                    best, bestScore = folder.Name, score
                end
            end
        end

        return best and (PRESET_NAMES[best] or Pretty(best)) or nil
    end

    -- Fallback: which night enemies are out.
    local function EnemyNightType()
        local folder = Workspace:FindFirstChild("NightEnemies")
        local counts = {}

        for _, enemy in ipairs(folder and folder:GetChildren() or {}) do
            local name = tostring(enemy:GetAttribute("EntityName") or enemy.Name)
            local kind = name:match("Vampire") and "Vampire" or name:match("Werewolf") and "Werewolf" or nil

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

        return best
    end

    local function CycleText(isNight)
        local preset = CurrentPreset(isNight)

        if isNight then
            return "Night (" .. (preset or EnemyNightType() or "Normal") .. ")"
        end

        return preset and ("Day (" .. preset .. ")") or "Day"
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
        local train = FindTrain()

        -- The game's own clock is the train's time dial ("12:00 PM"); the lighting
        -- time is only how the sky looks. Use the dial when there is one.
        local dial = train and DialText(train, "TimeDial")
        local hour, minute, half = (dial or ""):match("(%d+):(%d+)%s*([AaPp])")

        if hour then
            hour = tonumber(hour) % 12 + ((half == "P" or half == "p") and 12 or 0)
            clock = hour + tonumber(minute) / 60
            clockText = dial
        end

        local isNight = clock < 6 or clock >= 18
        local left = FINISH_SECONDS - Workspace.DistributedGameTime
        local fuel = train and FuelPercent(train)

        hudLines.Money.Text = "Money: $" .. (money and tostring(money.Value) or "?")
        hudLines.Time.Text = "Time: " .. clockText
        hudLines.Cycle.Text = "Cycle: " .. CycleText(isNight)
        hudLines.Finish.Text = left > 0
            and ("Finish timer: %d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
            or "Finish timer: ready"
        local maxFuel = (type(settings.MaxFuel) == "number" and settings.MaxFuel) or 240

        hudLines.Fuel.Text = "Fuel: " .. (fuel and ("%d%% (%d/%d)"):format(fuel,
            math.floor(fuel / 100 * maxFuel + 0.5), maxFuel) or "?")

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

    local gaugeLabel = ui.Label(hudSection, "", 10, {Faded = true, Height = 60})

    ui.Button(hudSection, "Read train gauges (for fixing the HUD)", 11, function()
        local train = FindTrain()
        local text = "no train found"

        if train then
            local dials = {}

            for _, part in ipairs(train:GetDescendants()) do
                if part.Name:match("Dial") or part.Name:match("Clock") or part.Name:match("Time") then
                    for _, label in ipairs(part:GetDescendants()) do
                        if label:IsA("TextLabel") then
                            table.insert(dials, part.Name .. "." .. label.Name .. "=\"" .. Trim(label.Text) .. "\"")
                        end
                    end
                end
            end

            text = FuelRaw(train) .. "  ||  DIALS: " .. table.concat(dials, " | ")
        end

        gaugeLabel.Text = text
        Dawn.Log("Event", "Fuel gauge: " .. text)

        if type(setclipboard) == "function" then
            pcall(setclipboard, text)
        end
    end)
    ui.Label(hudSection, "Money, time, cycle (day / night type), finish timer (10 min from joining "
        .. "the round), fuel, train distance and biome.", 2, {Faded = true, Height = 34})

    -- ESP --------------------------------------------------------------------------
    -- Every thing gets a dot with its name under it (and chams for the classes that
    -- have them on), all in its color.
    --   Classes: Hostile (red), Neutral (grey), Dead (pink), Items (white), Train,
    --   Players. Each type ("Runner", "Coal"...) can be unchecked or given its own
    --   color; the lists come from the game's own libraries (Assets.NPCs and
    --   Assets.ObjectModels), so everything is there before it spawns.
    --   A class's switch hides the whole class but keeps its checks.
    -- Roblox draws 31 chams at most, so they go to the closest things first.

    local CLASSES = {"Hostile", "Neutral", "Dead", "Items", "Train", "Players"}
    local LISTED = {Hostile = true, Neutral = true, Dead = true, Items = true}

    local CLASS_DEFAULTS = {
        Hostile = "FF3B3B",
        Neutral = "A0A0A0",
        Dead = "FF6EC7",
        Items = "FFFFFF",
        Train = "FFA531",
        Players = "4FC3FF"
    }

    local CHAM_PRIORITY = {Players = 1, Hostile = 2, Neutral = 3, Dead = 4, Items = 5, Train = 6}

    -- Things that don't attack you.
    local NEUTRAL_WORDS = {"horse", "unicorn", "cow", "deer", "chicken", "sheep", "goat", "pig",
        "rabbit", "bunny", "mule", "donkey", "buffalo", "bison", "elk", "moose", "fox", "squirrel",
        "turret soldier", "soldier", "newspaper", "merchant", "trader", "banker", "shopkeeper"}

    if type(settings.Esp3) ~= "table" then settings.Esp3 = {} end

    local esp = settings.Esp3

    if type(esp.ClassColors) ~= "table" then esp.ClassColors = {} end
    if type(esp.TypeColors) ~= "table" then esp.TypeColors = {} end
    if type(esp.Unchecked) ~= "table" then esp.Unchecked = {} end
    if type(esp.Seen) ~= "table" then esp.Seen = {} end
    if type(esp.MaxDistance) ~= "number" then esp.MaxDistance = 2000 end
    if type(esp.MaxChams) ~= "number" or (esp.MaxChams == 31 and not esp.MaxChamsDawn) then
        esp.MaxChams = 200 -- Dawn chams have no 31 limit
        esp.MaxChamsDawn = true
    end
    if esp.ShowDistance == nil then esp.ShowDistance = true end

    if type(esp.Chams) ~= "table" then
        esp.Chams = {Hostile = true, Neutral = false, Dead = false, Items = false, Train = false, Players = true}
    end

    for class, hex in pairs(CLASS_DEFAULTS) do
        if type(esp.ClassColors[class]) ~= "string" then esp.ClassColors[class] = hex end
    end

    local function Hex(hex, fallback)
        local ok, color = pcall(Color3.fromHex, hex)

        return ok and color or Color3.fromHex(fallback or "FFFFFF")
    end

    local function Key(class, typeName)
        return class .. "/" .. typeName
    end

    local function ColorFor(class, typeName)
        return Hex(esp.TypeColors[Key(class, typeName)] or esp.ClassColors[class], CLASS_DEFAULTS[class])
    end

    local function IsChecked(class, typeName)
        return not esp.Unchecked[Key(class, typeName)]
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
        return Pretty(model:GetAttribute("EntityName") or model.Name)
    end

    local function IsDead(model)
        local humanoid = model:FindFirstChildOfClass("Humanoid")

        if humanoid then
            return humanoid.Health <= 0 or humanoid:GetState() == Enum.HumanoidStateType.Dead
        end

        -- No humanoid left: a ragdolled body.
        return model:FindFirstChild("RagdollConstraint", true) ~= nil
    end

    -- Every type the game has, from its own libraries -------------------------------

    local typeLists = {Hostile = {}, Neutral = {}, Dead = {}, Items = {}}
    local typeSet = {}
    local onNewType = nil

    local function AddType(class, typeName)
        local key = Key(class, typeName)

        if typeSet[key] or not typeLists[class] then
            return
        end

        typeSet[key] = true
        table.insert(typeLists[class], typeName)
        table.sort(typeLists[class])

        if onNewType then
            pcall(onNewType, class)
        end
    end

    local function AddEntityType(typeName)
        AddType(IsNeutralName(typeName) and "Neutral" or "Hostile", typeName)
        AddType("Dead", typeName)
    end

    local function LoadLibraries()
        local assets = ReplicatedStorage:FindFirstChild("Assets")

        -- Items: every model in ObjectModels that isn't inside another model.
        local objects = assets and assets:FindFirstChild("ObjectModels")

        for _, model in ipairs(objects and objects:GetDescendants() or {}) do
            if model:IsA("Model") and not model.Parent:IsA("Model") then
                AddType("Items", Pretty(model.Name))
            end
        end

        -- Entities: the round's creatures aren't stored on the client, so the list
        -- comes from (1) their animation folders, (2) the game's entity enums, and
        -- (3) every type you've ever seen (remembered between rounds).
        local animations = assets and assets:FindFirstChild("EntityAnimations")

        for _, folder in ipairs(animations and animations:GetChildren() or {}) do
            AddEntityType(Pretty(folder.Name))
        end

        local shared = ReplicatedStorage:FindFirstChild("Shared")
        local enums = shared and shared:FindFirstChild("EntityEnums", true)

        if enums and enums:IsA("ModuleScript") then
            local ok, result = pcall(require, enums)

            -- Enum style tables: Name = "Name".
            local function Walk(value, depth)
                if type(value) ~= "table" or depth > 3 then
                    return
                end

                for key, inner in pairs(value) do
                    if type(key) == "string" and inner == key and key:match("^%u%a+$") then
                        AddEntityType(Pretty(key))
                    else
                        Walk(inner, depth + 1)
                    end
                end
            end

            if ok then
                pcall(Walk, result, 0)
            end
        end

        for _, typeName in ipairs({"Runner", "Rifle Soldier", "Turret Soldier"}) do
            AddEntityType(typeName)
        end

        for key in pairs(esp.Seen) do
            local class, typeName = key:match("^(%a+)/(.+)$")

            if class and typeLists[class] then
                AddType(class, typeName)
            end
        end
    end

    pcall(LoadLibraries)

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

    -- Zombies that wait inside buildings live in <Building>.StandaloneZombiePart.Zombies (and
    -- other "Zombies" folders), not the enemy folders. Tracked as they appear.
    local buildingZombies = {}
    local function TrackZombieFolder(folder)
        for _, m in ipairs(folder:GetChildren()) do
            if m:IsA("Model") then buildingZombies[m] = true end
        end
        local c = folder.ChildAdded:Connect(function(m)
            if m:IsA("Model") then buildingZombies[m] = true end
        end)
        tab:Add(function() c:Disconnect() end)
    end
    task.spawn(function()
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("Folder") and d.Name == "Zombies" then TrackZombieFolder(d) end
        end
    end)
    do
        local c = Workspace.DescendantAdded:Connect(function(d)
            if d:IsA("Folder") and d.Name == "Zombies" then TrackZombieFolder(d) end
        end)
        tab:Add(function() c:Disconnect() end)
    end
    Dawn.DeadRailsBuildingZombies = buildingZombies

    local enabled = {}

    local function Collect()
        local found = {}
        local seen = {}

        local function Add(model, class, typeName)
            if seen[model] then
                return
            end

            seen[model] = true

            if LISTED[class] then
                AddType(class, typeName)

                if not esp.Seen[Key(class, typeName)] then
                    esp.Seen[Key(class, typeName)] = true
                    Save()
                end
            end

            if enabled[class] and (not LISTED[class] or IsChecked(class, typeName)) then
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

            local typeName = TypeName(model)

            if IsDead(model) then
                Add(model, "Dead", typeName)
            else
                if not typeSet[Key("Hostile", typeName)] and not typeSet[Key("Neutral", typeName)] then
                    AddEntityType(typeName)
                end

                Add(model, typeSet[Key("Neutral", typeName)] and "Neutral" or "Hostile", typeName)
            end
        end

        for _, folderName in ipairs(ENTITY_FOLDERS) do
            local folder = Workspace:FindFirstChild(folderName)

            for _, model in ipairs(folder and folder:GetChildren() or {}) do
                AddEntity(model)
            end
        end

        for model in pairs(buildingZombies) do
            if model.Parent then
                AddEntity(model)
            else
                buildingZombies[model] = nil
            end
        end

        -- Loose creatures (animals etc.) straight in Workspace or a baseplate's Animals.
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
            -- Dawn chams (Universal/chams.lua): the 31 closest are real Highlights, the rest
            -- are drawn by Dawn, so there's no 31 limit. Falls back to a Highlight.
            local cham = Dawn.Chams and Dawn.Chams.new() or Instance.new("Highlight")
            cham.Name = "DR_Cham"
            cham.Adornee = model
            cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            cham.FillTransparency = 0.55
            cham.OutlineTransparency = 0
            if not Dawn.Chams then cham.Parent = EspHolder() end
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
        end

        table.sort(list, function(a, b)
            local pa, pb = CHAM_PRIORITY[a.Class], CHAM_PRIORITY[b.Class]

            if pa ~= pb then
                return pa < pb
            end

            return (a.Distance or 0) < (b.Distance or 0)
        end)

        local chamCount = 0
        local chamLimit = Dawn.Chams and esp.MaxChams or math.min(esp.MaxChams, 31)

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
    local style = Dawn.Style
    local espPage = tab:AddTop("ESP", "ESP")
    local espList = ui.ScrollPage(espPage, "DeadRailsESP")

    local CLASS_TEXT = {
        Hostile = "Hostile (zombies, outlaws, vampires...)",
        Neutral = "Neutral (horses, unicorns, turret soldiers...)",
        Dead = "Dead (bodies)",
        Items = "Items",
        Train = "Train",
        Players = "Players"
    }

    local refreshers = {}

    local function NewButton(parent, text, order, onClick)
        return ui.Button(parent, text, order, onClick)
    end

    -- The checklist dropdown for one class.
    local function BuildChecklist(class, section)
        local open = false
        local filter = ""
        local selected = nil

        local header = NewButton(section, "", 5, nil)
        local body = Instance.new("Frame")
        body.Name = "Checklist"
        body.BackgroundTransparency = 1
        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.LayoutOrder = 6
        body.Visible = false
        body.Parent = section

        local bodyLayout = Instance.new("UIListLayout")
        bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
        bodyLayout.Padding = UDim.new(0, 2)
        bodyLayout.Parent = body

        -- Details for the right-clicked type.
        local detail = Instance.new("Frame")
        detail.Name = "Detail"
        detail.BackgroundTransparency = 1
        detail.Size = UDim2.new(1, 0, 0, 0)
        detail.AutomaticSize = Enum.AutomaticSize.Y
        detail.LayoutOrder = 4
        detail.Visible = false
        detail.Parent = section

        local detailLayout = Instance.new("UIListLayout")
        detailLayout.SortOrder = Enum.SortOrder.LayoutOrder
        detailLayout.Padding = UDim.new(0, 4)
        detailLayout.Parent = detail

        local detailTitle = ui.Label(detail, "", 1, {Bold = true})
        local detailPicker = GUI.CreateWidget("ColorPicker", detail, {
            Name = "TypeColor",
            Text = "Color",
            Value = Color3.new(1, 1, 1),
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = 2
        })
        local detailCheck = NewButton(detail, "", 3, nil)
        local detailRow = Instance.new("Frame")
        detailRow.BackgroundTransparency = 1
        detailRow.Size = UDim2.new(1, 0, 0, 32)
        detailRow.LayoutOrder = 4
        detailRow.Parent = detail

        local detailReset = GUI.CreateWidget("Button", detailRow, {
            Name = "UseClass",
            Text = "Use class color",
            Size = UDim2.new(0.5, -3, 1, 0)
        })
        local detailClose = GUI.CreateWidget("Button", detailRow, {
            Name = "Close",
            Text = "Close",
            Position = UDim2.new(0.5, 3, 0, 0),
            Size = UDim2.new(0.5, -3, 1, 0)
        })

        local search = Instance.new("TextBox")
        search.Name = "Search"
        search.Size = UDim2.new(1, 0, 0, 28)
        search.LayoutOrder = 0
        search.BackgroundColor3 = style.Fill
        search.BackgroundTransparency = 0.2
        search.BorderSizePixel = 0
        search.Font = Enum.Font.GothamMedium
        search.TextSize = 13
        search.TextColor3 = style.Text
        search.PlaceholderText = "Search..."
        search.Text = ""
        search.ClearTextOnFocus = false
        search.Parent = body

        local searchCorner = Instance.new("UICorner")
        searchCorner.CornerRadius = UDim.new(0, 6)
        searchCorner.Parent = search

        local rowFrames = {}

        local function CheckedCount()
            local count = 0

            for _, typeName in ipairs(typeLists[class]) do
                if IsChecked(class, typeName) then
                    count = count + 1
                end
            end

            return count
        end

        local function RefreshHeader()
            header:SetText(("%s  Types: %d / %d checked"):format(open and "-" or "+",
                CheckedCount(), #typeLists[class]))
        end

        local function RefreshDetail()
            if not selected then
                detail.Visible = false
                return
            end

            detail.Visible = true
            detailTitle.Text = selected
            detailPicker:SetValue(ColorFor(class, selected), true)
            detailCheck:SetText(IsChecked(class, selected) and "[x] Shown in ESP (click to hide)"
                or "[  ] Hidden from ESP (click to show)")
        end

        local function RowText(typeName)
            return (IsChecked(class, typeName) and "[x]  " or "[  ]  ") .. typeName
        end

        local function Rebuild()
            for _, row in pairs(rowFrames) do
                row:Destroy()
            end

            table.clear(rowFrames)

            if not open then
                return
            end

            local lowered = filter:lower()

            for index, typeName in ipairs(typeLists[class]) do
                if lowered == "" or typeName:lower():find(lowered, 1, true) then
                    local row = Instance.new("TextButton")
                    row.Name = "Type_" .. typeName
                    row.Size = UDim2.new(1, 0, 0, 24)
                    row.LayoutOrder = index
                    row.BackgroundColor3 = style.Fill
                    row.BackgroundTransparency = 0.5
                    row.BorderSizePixel = 0
                    row.AutoButtonColor = true
                    row.Font = Enum.Font.GothamMedium
                    row.TextSize = 13
                    row.TextXAlignment = Enum.TextXAlignment.Left
                    row.TextColor3 = ColorFor(class, typeName)
                    row.Text = "  " .. RowText(typeName)
                    row.Parent = body

                    row.MouseButton1Click:Connect(function()
                        local key = Key(class, typeName)

                        esp.Unchecked[key] = IsChecked(class, typeName) and true or nil
                        row.Text = "  " .. RowText(typeName)
                        Save()
                        RefreshHeader()

                        if selected == typeName then
                            RefreshDetail()
                        end
                    end)

                    row.MouseButton2Click:Connect(function()
                        selected = typeName
                        RefreshDetail()
                    end)

                    rowFrames[typeName] = row
                end
            end
        end

        header.OnClick:Connect(function()
            open = not open
            body.Visible = open
            RefreshHeader()
            Rebuild()
        end)

        search:GetPropertyChangedSignal("Text"):Connect(function()
            filter = search.Text
            Rebuild()
        end)

        detailPicker.OnChanged:Connect(function(color)
            if selected then
                esp.TypeColors[Key(class, selected)] = color:ToHex()
                Save()

                if rowFrames[selected] then
                    rowFrames[selected].TextColor3 = color
                end
            end
        end)

        detailCheck.OnClick:Connect(function()
            if selected then
                local key = Key(class, selected)

                esp.Unchecked[key] = IsChecked(class, selected) and true or nil
                Save()
                RefreshDetail()
                RefreshHeader()

                if rowFrames[selected] then
                    rowFrames[selected].Text = "  " .. RowText(selected)
                end
            end
        end)

        detailReset.OnClick:Connect(function()
            if selected then
                esp.TypeColors[Key(class, selected)] = nil
                Save()
                RefreshDetail()

                if rowFrames[selected] then
                    rowFrames[selected].TextColor3 = ColorFor(class, selected)
                end
            end
        end)

        detailClose.OnClick:Connect(function()
            selected = nil
            RefreshDetail()
        end)

        local resetRow = Instance.new("Frame")
        resetRow.BackgroundTransparency = 1
        resetRow.Size = UDim2.new(1, 0, 0, 32)
        resetRow.LayoutOrder = 7
        resetRow.Parent = section

        local resetChecks = GUI.CreateWidget("Button", resetRow, {
            Name = "ResetChecks",
            Text = "Reset checks",
            Size = UDim2.new(0.5, -3, 1, 0)
        })
        local resetColors = GUI.CreateWidget("Button", resetRow, {
            Name = "ResetColors",
            Text = "Reset colors",
            Position = UDim2.new(0.5, 3, 0, 0),
            Size = UDim2.new(0.5, -3, 1, 0)
        })

        resetChecks.OnClick:Connect(function()
            for key in pairs(esp.Unchecked) do
                if key:sub(1, #class + 1) == class .. "/" then
                    esp.Unchecked[key] = nil
                end
            end

            Save()
            RefreshHeader()
            RefreshDetail()
            Rebuild()
        end)

        resetColors.OnClick:Connect(function()
            for key in pairs(esp.TypeColors) do
                if key:sub(1, #class + 1) == class .. "/" then
                    esp.TypeColors[key] = nil
                end
            end

            Save()
            RefreshDetail()
            Rebuild()
        end)

        RefreshHeader()

        -- New types (spawned things the library didn't have) show up live.
        refreshers[class] = function()
            RefreshHeader()

            if open then
                Rebuild()
            end
        end

        return {
            Rows = rowFrames,
            Header = header,
            Open = function()
                if not open then
                    open = true
                    body.Visible = true
                    RefreshHeader()
                    Rebuild()
                end
            end,
            Select = function(typeName)
                selected = typeName
                RefreshDetail()
            end,
            Detail = detail
        }
    end

    local checklists = {}

    for index, class in ipairs(CLASSES) do
        local section = ui.Section(espList, class, index, "DeadRails.ESP." .. class, index <= 2)

        tab:CreateModuleRow("ESP." .. class, section, {Text = CLASS_TEXT[class], LayoutOrder = 1})

        local picker = GUI.CreateWidget("ColorPicker", section, {
            Name = class .. "Color",
            Text = "Class color",
            Value = Hex(esp.ClassColors[class], CLASS_DEFAULTS[class]),
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = 2
        })

        picker.OnChanged:Connect(function(color)
            esp.ClassColors[class] = color:ToHex()
            Save()

            if refreshers[class] then
                refreshers[class]()
            end
        end)

        ui.Toggle(section, "Chams", esp.Chams, class, 3, Save)

        if LISTED[class] then
            checklists[class] = BuildChecklist(class, section)
        end
    end

    onNewType = function(class)
        if refreshers[class] then
            refreshers[class]()
        end
    end

    local settingsSection = ui.Section(espList, "Settings", 10, "DeadRails.ESP.Settings", false)

    ui.Slider(settingsSection, "Max distance", esp, "MaxDistance", 1, {Min = 50, Max = 5000, TypeMax = 100000}, Save)
    ui.Slider(settingsSection, "Max chams (closest 31 are Roblox Highlights, the rest Dawn chams)", esp, "MaxChams", 2, {Min = 0, Max = 500, Step = 5}, Save)
    ui.Toggle(settingsSection, "Show distance", esp, "ShowDistance", 3, Save)
    ui.Label(settingsSection, "Click a type to check / uncheck it. Right-click it for its color. "
        .. "Chams are on for hostiles and players by default.", 4, {Faded = true, Height = 34})

    -- Item data dump (for the value / fuel hover display) --------------------------------

    local function Serialize(value, depth, seen)
        local kind = typeof(value)

        if kind == "table" then
            if seen[value] or depth > 4 then
                return "{...}"
            end

            seen[value] = true

            local parts = {}
            local keys = {}

            for key in pairs(value) do
                table.insert(keys, key)
            end

            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)

            for _, key in ipairs(keys) do
                table.insert(parts, ("%s%s = %s"):format(string.rep("  ", depth + 1), tostring(key),
                    Serialize(value[key], depth + 1, seen)))
            end

            return "{\n" .. table.concat(parts, "\n") .. "\n" .. string.rep("  ", depth) .. "}"
        elseif kind == "Instance" then
            local ok, name = pcall(function() return value:GetFullName() end)

            return "<" .. value.ClassName .. " " .. (ok and name or "?") .. ">"
        elseif kind == "function" then
            return "<function>"
        elseif kind == "string" then
            return ("%q"):format(value)
        end

        return tostring(value)
    end

    local function DumpItemData()
        Dawn.Log("Event", "Item data: reading the game's item files (can take a bit)...")

        local lines = {"Dawn's Scripthub - Dead Rails item data", "Date: " .. os.date("%Y-%m-%d %H:%M:%S"), ""}
        local roots = {}
        local shared = ReplicatedStorage:FindFirstChild("Shared")
        local universe = shared and shared:FindFirstChild("Universe")
        local object = universe and universe:FindFirstChild("Object")

        if object then
            table.insert(roots, object)
        end

        for _, module in ipairs(ReplicatedStorage:GetDescendants()) do
            if module:IsA("ModuleScript") and (module.Name == "ObjectDefinitions"
                or module.Name:match("Sell") or module.Name:match("Price") or module.Name:match("Fuel")
                or module.Name:match("Shop")) then
                table.insert(roots, module)
            end
        end

        local done, ok, failed = {}, 0, 0

        for _, root in ipairs(roots) do
            local modules = root:IsA("ModuleScript") and {root} or {}

            for _, child in ipairs(root:GetDescendants()) do
                if child:IsA("ModuleScript") then
                    table.insert(modules, child)
                end
            end

            for _, module in ipairs(modules) do
                if not done[module] then
                    done[module] = true

                    -- Some modules wait forever for things; give each 1.5s.
                    local success, result, finished = false, "timed out", false

                    task.spawn(function()
                        local okRequire, value = pcall(require, module)

                        success, result, finished = okRequire, value, true
                    end)

                    local waited = 0

                    while not finished and waited < 1.5 do
                        waited = waited + task.wait()
                    end

                    if not finished then
                        success, result = false, "timed out"
                    end

                    table.insert(lines, "== " .. module:GetFullName())

                    if success then
                        ok = ok + 1
                        table.insert(lines, Serialize(result, 0, {}))
                    else
                        failed = failed + 1
                        table.insert(lines, "(couldn't read: " .. tostring(result) .. ")")
                    end

                    table.insert(lines, "")
                end
            end
        end

        local path = Dawn.Storage.WriteText("Dumps/DeadRails Item Data " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt",
            table.concat(lines, "\n"))

        Dawn.Log("Event", ("Item data: read %d modules (%d failed), saved to %s"):format(ok, failed, tostring(path)))
    end

    local toolsSection = ui.Section(list, "Data", 4, "DeadRails.Data", false)

    ui.Button(toolsSection, "Dump item data (prices, fuel...)", 1, function()
        task.spawn(function()
            local success, err = pcall(DumpItemData)

            if not success then
                Dawn.Log("Error", "Item data dump failed: " .. tostring(err))
            end
        end)
    end)

    ui.Label(toolsSection, "Saves every item's game data to Dawn's Scripthub/Dumps. Send it over to build "
        .. "the hover prices / fuel display.", 2, {Faded = true, Height = 34})

    -- TEST: silent reload. Sends the server a reload for the held gun while keeping the
    -- client's own IsReloading false, so the game should still let you fire. Watch the
    -- ammo: if it jumps to full, the server reloaded. Results go to the log.
    ui.Button(toolsSection, "TEST: silent reload (held gun)", 3, function()
        task.spawn(function()
            local character = LocalPlayer.Character
            local tool = character and character:FindFirstChildOfClass("Tool")
            local client = tool and tool:FindFirstChild("ClientWeaponState")
            local server = tool and tool:FindFirstChild("ServerWeaponState")
            local remote = ReplicatedStorage:FindFirstChild("Remotes")
            remote = remote and remote:FindFirstChild("Weapon")
            remote = remote and remote:FindFirstChild("Reload")

            if not (client and server and remote) then
                Dawn.Log("Error", "Silent reload: hold a gun first (or the Reload remote moved)")
                return
            end

            local clientReloading = client:FindFirstChild("IsReloading")
            local serverAmmo = server:FindFirstChild("CurrentAmmo")
            local clientAmmo = client:FindFirstChild("CurrentAmmo")
            local config = tool:FindFirstChild("WeaponConfiguration")
            local size = config and config:FindFirstChild("MagazineSize")
            local before = serverAmmo and serverAmmo.Value
            local shots = 0
            local connections = {}

            Dawn.Log("Event", ("Silent reload: %s at %s/%s, sending Reload"):format(
                tool.Name, tostring(before), tostring(size and size.Value)))

            -- Keep the client believing it is not reloading.
            if clientReloading then
                clientReloading.Value = false
                table.insert(connections, clientReloading:GetPropertyChangedSignal("Value"):Connect(function()
                    if clientReloading.Value then
                        clientReloading.Value = false
                    end
                end))
            end

            -- Count shots that go out during the reload.
            if clientAmmo then
                local last = clientAmmo.Value
                table.insert(connections, clientAmmo:GetPropertyChangedSignal("Value"):Connect(function()
                    if clientAmmo.Value < last then
                        shots = shots + (last - clientAmmo.Value)
                    end
                    last = clientAmmo.Value
                end))
            end

            remote:FireServer(Workspace:GetServerTimeNow(), tool)

            -- Wait for the server to finish (or give up after 6 s).
            local started = os.clock()
            local sawServerReload = false

            while os.clock() - started < 6 do
                local reloading = server:FindFirstChild("IsReloading")

                if reloading and reloading.Value then
                    sawServerReload = true
                elseif sawServerReload then
                    break
                end

                task.wait()
            end

            task.wait(0.2)

            for _, connection in ipairs(connections) do
                connection:Disconnect()
            end

            local after = serverAmmo and serverAmmo.Value

            -- The client never ran its own reload, so copy the server's mag back.
            if clientAmmo and after and clientAmmo.Value ~= after then
                clientAmmo.Value = after
            end

            Dawn.Log("Event", ("Silent reload: server reloading seen=%s, took %.2fs, ammo %s -> %s, "
                .. "shots fired during reload=%d"):format(tostring(sawServerReload), os.clock() - started,
                tostring(before), tostring(after), shots))
        end)
    end)

    tab.Data.EspChecklists = checklists

    -- Hover stats ------------------------------------------------------------------------
    -- Point at an item: above it shows what a shop sells it for (yellow), what it
    -- sells for (green) and how much fuel it gives when burned (yellow %).
    -- From the game's ObjectDefinitions: component 137 = shop price, 114 = sell
    -- value, 112 = fuel.

    local BUY, SELL, FUEL = 137, 114, 112

    if settings.Hover == nil then settings.Hover = true end
    if type(settings.MaxFuel) ~= "number" then settings.MaxFuel = 240 end

    local definitions = nil

    local function Definitions()
        if definitions ~= nil then
            return definitions or nil
        end

        definitions = false

        local shared = ReplicatedStorage:FindFirstChild("Shared")
        local module = shared and shared:FindFirstChild("ObjectDefinitions", true)

        if module and module:IsA("ModuleScript") then
            local done, result = false, nil

            task.spawn(function()
                local ok, value = pcall(require, module)

                result = ok and type(value) == "table" and value or nil
                done = true
            end)

            local waited = 0

            while not done and waited < 2 do
                waited = waited + task.wait()
            end

            definitions = result or false
        end

        return definitions or nil
    end

    local function ItemStats(model)
        local defs = Definitions()
        local def = defs and defs[model.Name]
        local components = def and def.components

        if type(components) ~= "table" then
            return nil
        end

        local stats = {}
        local buy, sell, fuel = components[BUY], components[SELL], components[FUEL]

        if type(buy) == "number" and buy > 0 then stats.Buy = buy end
        if type(sell) == "number" and sell > 0 then stats.Sell = sell end
        if type(fuel) == "number" and fuel > 0 then stats.Fuel = fuel end

        return next(stats) and stats or nil
    end

    local hoverGui = nil
    local hoverLines = {}
    local hovered = nil

    local function BuildHover()
        hoverGui = Instance.new("BillboardGui")
        hoverGui.Name = "DawnsDeadRailsHover"
        hoverGui.AlwaysOnTop = true
        hoverGui.Size = UDim2.fromOffset(200, 84)
        hoverGui.StudsOffset = Vector3.new(0, 1.5, 0)
        hoverGui.Parent = Dawn.GuiData.Screen:GetInstance().Parent

        local layout = Instance.new("UIListLayout")
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
        layout.Parent = hoverGui

        local colors = {
            Buy = Color3.fromRGB(255, 215, 70),
            Sell = Color3.fromRGB(110, 235, 120),
            Fuel = Color3.fromRGB(255, 215, 70)
        }

        for index, key in ipairs({"Buy", "Sell", "Fuel"}) do
            local label = Instance.new("TextLabel")
            label.Name = key
            label.BackgroundTransparency = 1
            label.Size = UDim2.new(1, 0, 0, 26)
            label.LayoutOrder = index
            label.Font = Enum.Font.GothamBold
            label.TextSize = 20
            label.TextStrokeTransparency = 0.3
            label.TextColor3 = colors[key]
            label.Parent = hoverGui

            hoverLines[key] = label
        end
    end

    local ITEM_ROOTS = {"RuntimeItems", "ObjectModels"}

    -- The item model the mouse is over (a direct child of an item folder).
    local function HoveredItem()
        local mouse = LocalPlayer:GetMouse()
        local target = mouse and mouse.Target

        while target and target.Parent do
            for _, rootName in ipairs(ITEM_ROOTS) do
                if target.Parent == Workspace:FindFirstChild(rootName) then
                    return target
                end
            end

            target = target.Parent
        end

        return nil
    end

    local function RefreshHover()
        local item = settings.Hover and HoveredItem() or nil
        local stats = item and ItemStats(item)

        if not stats then
            if hoverGui then
                hoverGui.Enabled = false
            end

            hovered = nil
            return
        end

        if not hoverGui or not hoverGui.Parent then
            BuildHover()
        end

        if hovered ~= item then
            hovered = item
            hoverGui.Adornee = item
        end

        hoverGui.Enabled = true
        hoverLines.Buy.Visible = stats.Buy ~= nil
        hoverLines.Sell.Visible = stats.Sell ~= nil
        hoverLines.Fuel.Visible = stats.Fuel ~= nil
        hoverLines.Buy.Text = stats.Buy and ("Buy: $" .. stats.Buy) or ""
        hoverLines.Sell.Text = stats.Sell and ("Sell: $" .. stats.Sell) or ""
        hoverLines.Fuel.Text = stats.Fuel
            and ("Fuel: %d%% (+%d)"):format(math.floor(stats.Fuel / settings.MaxFuel * 100 + 0.5), stats.Fuel) or ""
    end

    task.spawn(function()
        while running do
            pcall(RefreshHover)
            task.wait(0.1)
        end
    end)

    tab:Add(function()
        if hoverGui then
            hoverGui:Destroy()
            hoverGui = nil
        end
    end)

    local hoverSection = ui.Section(list, "Hover stats", 5, "DeadRails.Hover", true)

    ui.Toggle(hoverSection, "Show buy / sell / fuel when pointing at an item", settings, "Hover", 1, Save)
    ui.Slider(hoverSection, "Train max fuel (for the fuel %)", settings, "MaxFuel", 2,
        {Min = 50, Max = 1000, TypeMax = 10000}, Save)
    ui.Label(hoverSection, "Yellow $ = shop price, green $ = sell price, yellow % = fuel when burned. "
        .. "Coal is 60 fuel; set max fuel so coal matches what the gauge shows.", 3, {Faded = true, Height = 48})

    -- Auto collect ----------------------------------------------------------------------
    -- Bonds are picked up with Actionable:FireServer(model.ServerEntityId); the server
    -- answers Actionable(true/false, id). Range limit unknown yet, so the log reports
    -- accepted / refused pickups with distance to find it.

    if settings.AutoBonds == nil then settings.AutoBonds = false end
    if settings.BondRange == nil then settings.BondRange = 10000 end

    local collectSection = ui.Section(list, "Auto collect", 6, "DeadRails.Collect", true)
    local pending = {} -- [id] = {Time, Distance}

    local function ActionableRemote()
        local folder = ReplicatedStorage:FindFirstChild("Shared")
        for _, name in ipairs({"Universe", "Network", "RemoteEvent", "Actionable"}) do
            folder = folder and folder:FindFirstChild(name)
        end
        return folder
    end

    local function FindBonds()
        local found = {}
        local folders = {Workspace:FindFirstChild("ObjectModels"), Workspace:FindFirstChild("RuntimeItems")}

        for _, folder in ipairs(folders) do
            for _, model in ipairs(folder and folder:GetChildren() or {}) do
                if model.Name == "bond" and model:GetAttribute("ServerEntityId") then
                    table.insert(found, model)
                end
            end
        end

        return found
    end

    local function CollectBonds(range, verbose)
        local remote = ActionableRemote()
        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")

        if not (remote and root) then
            return 0
        end

        local sent = 0

        for _, bond in ipairs(FindBonds()) do
            local id = bond:GetAttribute("ServerEntityId")
            local last = pending[id]
            local distance = (bond:GetPivot().Position - root.Position).Magnitude

            if distance <= range and (not last or os.clock() - last.Time > 3) then
                pending[id] = {Time = os.clock(), Distance = distance}
                remote:FireServer(id)
                sent = sent + 1
            end
        end

        if verbose then
            Dawn.Log("Event", ("Bonds: %d found, sent %d pickups"):format(#FindBonds(), sent))
        end

        return sent
    end

    -- Server's answer: Actionable(ok, id). Log it with the distance we were at.
    task.spawn(function()
        local remote = ActionableRemote() or (function()
            task.wait(5)
            return ActionableRemote()
        end)()

        if remote then
            local connection = remote.OnClientEvent:Connect(function(ok, id)
                local info = pending[id]

                if info then
                    pending[id] = ok and nil or info
                    Dawn.Log(ok and "Event" or "Error", ("Bond %s pickup %s at %.0f studs"):format(
                        tostring(id), ok and "accepted" or "REFUSED", info.Distance))
                end
            end)

            tab:Add(function()
                connection:Disconnect()
            end)
        end
    end)

    ui.Toggle(collectSection, "Auto collect bonds", settings, "AutoBonds", 1, Save)
    ui.Slider(collectSection, "Bond range (studs)", settings, "BondRange", 2,
        {Min = 5, Max = 10000, TypeMax = 100000}, Save)
    ui.Button(collectSection, "Collect all bonds now (test)", 3, function()
        CollectBonds(settings.BondRange, true)
    end)
    ui.Label(collectSection, "The log says if each pickup was accepted or refused and how far away it was, "
        .. "so we can find the game's real range.", 4, {Faded = true, Height = 34})

    task.spawn(function()
        while running do
            if settings.AutoBonds then
                pcall(CollectBonds, settings.BondRange, false)
            end
            task.wait(0.5)
        end
    end)

    -- Anti-cheat tests ------------------------------------------------------------------
    -- The server allows ~19 speed while it thinks you're sprinting (RequestSprint(true)).
    -- "Always sprint" keeps that flag on and holds your WalkSpeed at the chosen value.
    -- Pair with Movement > Snap-back detector to find the ceiling.

    if settings.AlwaysSprint == nil then settings.AlwaysSprint = false end
    if settings.SprintSpeed == nil or settings.SprintSpeed == 19 then settings.SprintSpeed = 30 end

    -- Guns ------------------------------------------------------------------------------------
    -- From the game's WeaponController (ReplicatedStorage.Client.Game.Controllers.WeaponController),
    -- found with getgc. The server owns ammo and reload state (it ignores shots while it's
    -- reloading), so these use the game's own functions:
    --   Auto reload       calls the game's ReloadGun on the held gun (when empty, or after a pause)
    --   Fire through      PartialReload guns (revolvers, shotguns...) load one round at a time; the
    --   reload            game already lets a click cancel that reload (it sends a no-hit "cancel" shot).
    --                     This makes that click also fire a real shot right after.
    --   Faster reload     TEST: lowers the ReloadDurationMultiplier attribute on your side only.
    ui.Defaults(settings, {AutoReloadEmpty = false, AutoReloadIdle = false, AutoReloadIdleSecs = 1.5,
        AutoReloadBelow = 50, FireThroughReload = false, FastReloadTest = false, FastReloadMult = 0.5})

    local weaponController
    local function WC()
        if weaponController then return weaponController end
        if type(getgc) ~= "function" then return nil end
        for _, t in ipairs(getgc(true)) do
            if type(t) == "table" and rawget(t, "ReloadGun") and rawget(t, "cancelReload") and rawget(t, "_fireSingleBullet") then
                weaponController = t
                break
            end
        end
        return weaponController
    end

    local function HeldGun()
        local char = LocalPlayer.Character
        local tool = char and char:FindFirstChildOfClass("Tool")
        if tool and tool:FindFirstChild("ClientWeaponState") and tool:FindFirstChild("WeaponConfiguration") then
            return tool
        end
        return nil
    end

    local function GunValue(gun, folder, name)
        local f = gun:FindFirstChild(folder)
        local v = f and f:FindFirstChild(name)
        return v and v.Value
    end

    local lastShot = 0
    local gunsAlive = true
    local UserInputService = game:GetService("UserInputService")
    tab:Add(function() gunsAlive = false end)

    -- Fire through reload: wrap the game's single-bullet fire.
    local originalFire
    local function InstallFireHook()
        local wc = WC()
        if not wc or originalFire then return end
        originalFire = wc._fireSingleBullet
        -- the game's "already sent a cancel shot for this reload" table (upvalue u7)
        local cancelSent
        pcall(function()
            -- upvalue order: camera, Camera, UserInputService, u1, u6, WeaponController, u7
            local v = debug.getupvalue(originalFire, 7)
            if type(v) == "table" then cancelSent = v end
        end)

        wc._fireSingleBullet = function(gun, isBurst, options, ...)
            lastShot = os.clock()
            local reloading = GunValue(gun, "ClientWeaponState", "IsReloading")
            local partial = GunValue(gun, "WeaponConfiguration", "PartialReload")
            local ammo = GunValue(gun, "ClientWeaponState", "CurrentAmmo") or 0
            if settings.FireThroughReload and reloading and partial and not isBurst and ammo > 0 then
                originalFire(gun, isBurst, options, ...) -- the game's cancel shot
                if type(cancelSent) == "table" then cancelSent[gun] = nil end
                pcall(wc.cancelReload, gun)
                return originalFire(gun, isBurst, options, ...) -- the real shot
            end
            return originalFire(gun, isBurst, options, ...)
        end
    end

    tab:Add(function()
        if weaponController and originalFire then weaponController._fireSingleBullet = originalFire end
    end)

    -- Auto reload loop.
    task.spawn(function()
        while gunsAlive do
            task.wait(0.15)
            if settings.FireThroughReload then pcall(InstallFireHook) end
            if settings.AutoReloadEmpty or settings.AutoReloadIdle then
                pcall(function()
                    local gun = HeldGun()
                    local wc = gun and WC()
                    if not wc then return end
                    if originalFire == nil then InstallFireHook() end -- to know when you last fired
                    if GunValue(gun, "ClientWeaponState", "IsReloading") then return end
                    local ammo = GunValue(gun, "ClientWeaponState", "CurrentAmmo") or 0
                    local mag = GunValue(gun, "WeaponConfiguration", "MagazineSize") or 1
                    local want = false
                    if settings.AutoReloadEmpty and ammo <= 0 then want = true end
                    if settings.AutoReloadIdle and ammo < mag and ammo / mag * 100 < settings.AutoReloadBelow
                        and os.clock() - lastShot > settings.AutoReloadIdleSecs
                        and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
                        want = true
                    end
                    if want then wc.ReloadGun(gun) end
                end)
            end
            -- Faster reload test.
            pcall(function()
                if settings.FastReloadTest then
                    LocalPlayer:SetAttribute("ReloadDurationMultiplier", settings.FastReloadMult)
                end
            end)
        end
    end)

    -- Kill aura (test) -------------------------------------------------------------------------
    -- Shots are decided by the client (Shoot carries the humanoids hit), so this aims each shot at a
    -- zombie's head and reports it as hit. Respects each gun's fire delay and the server's ammo
    -- (ServerWeaponState). Options to test:
    --   Use every gun you carry: fires guns from your backpack too; while one reloads, the next fires.
    --   Backdate shots: sends shots stamped just before the gun's reload started (does the server
    --   check the stamp or the moment it gets the shot?).
    ui.Defaults(settings, {KillAura = false, KillAuraRange = 150, KillAuraHead = true, KillAuraAllGuns = false,
        KillAuraBackdate = false, KillAuraVisible = true})

    local ENEMY_FOLDERS = {"RuntimeEnemies", "NightEnemies"}
    local reloadStarted = {} -- [gun] = server time the reload was sent
    local lastAuraShot = {}  -- [gun] = os.clock()

    local function Remote(name)
        local r = ReplicatedStorage:FindFirstChild("Remotes")
        r = r and r:FindFirstChild("Weapon")
        return r and r:FindFirstChild(name)
    end

    local function ServerAmmo(gun)
        local v = GunValue(gun, "ServerWeaponState", "CurrentAmmo")
        if v == nil then v = GunValue(gun, "ClientWeaponState", "CurrentAmmo") end
        return v or 0
    end

    local function ServerReloading(gun)
        local v = GunValue(gun, "ServerWeaponState", "IsReloading")
        if v == nil then v = GunValue(gun, "ClientWeaponState", "IsReloading") end
        return v == true
    end

    local function MyGuns()
        local guns = {}
        local held = HeldGun()
        if held then table.insert(guns, held) end
        if settings.KillAuraAllGuns then
            local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
            for _, tool in ipairs(backpack and backpack:GetChildren() or {}) do
                if tool:IsA("Tool") and tool:FindFirstChild("ServerWeaponState") and GunValue(tool, "WeaponConfiguration", "WeaponType") == "Gun" then
                    table.insert(guns, tool)
                end
            end
        end
        return guns
    end

    local function Targets(origin)
        local list = {}
        for _, folderName in ipairs(ENEMY_FOLDERS) do
            local folder = Workspace:FindFirstChild(folderName)
            for _, model in ipairs(folder and folder:GetChildren() or {}) do
                local hum = model:FindFirstChildOfClass("Humanoid")
                local part = settings.KillAuraHead and model:FindFirstChild("Head") or model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
                if hum and part and hum.Health > 0 then
                    local d = (part.Position - origin).Magnitude
                    if d <= settings.KillAuraRange then
                        table.insert(list, {Hum = hum, Part = part, Dist = d, Model = model})
                    end
                end
            end
        end
        for model in pairs(buildingZombies) do
            if model.Parent then
                local hum = model:FindFirstChildOfClass("Humanoid")
                local part = settings.KillAuraHead and model:FindFirstChild("Head") or model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
                if hum and part and hum.Health > 0 then
                    local d = (part.Position - origin).Magnitude
                    if d <= settings.KillAuraRange then
                        table.insert(list, {Hum = hum, Part = part, Dist = d, Model = model})
                    end
                end
            end
        end
        table.sort(list, function(a, b) return a.Dist < b.Dist end)
        return list
    end

    local function Visible(origin, target)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {LocalPlayer.Character, target.Model}
        return Workspace:Raycast(origin, target.Part.Position - origin, params) == nil
    end

    local function AuraReload(gun)
        local now = Workspace:GetServerTimeNow()
        reloadStarted[gun] = now
        local wc = WC()
        if gun.Parent == LocalPlayer.Character and wc then
            pcall(wc.ReloadGun, gun)
        else
            local reload = Remote("Reload")
            if reload then reload:FireServer(now, gun) end
        end
    end

    -- The server rebuilds each shot's pellets from the aim CFrame + the shot's time (spread
    -- and bloom), the same way the game does on our side. So: work out where pellet 1 would
    -- go with the game's own functions, turn the aim so pellet 1 lands on the target, and
    -- only report the pellets that actually reach it.
    local spreadFns
    local function SpreadFns()
        if spreadFns ~= nil then return spreadFns or nil end
        spreadFns = false
        local wc = WC()
        local fire = wc and (originalFire or wc._fireSingleBullet)
        if fire and debug.getupvalue then
            pcall(function()
                -- upvalues: ..., validateLivingCharacter (12), computeShotSpreadDeg (13), getRayDirections (14)
                local spread, dirs = debug.getupvalue(fire, 13), debug.getupvalue(fire, 14)
                if type(spread) == "function" and type(dirs) == "function" then
                    spreadFns = {Spread = spread, Dirs = dirs}
                end
            end)
        end
        return spreadFns or nil
    end

    local function AimShot(gun, origin, target, stamp, pellets)
        local goal = target.Part.Position
        local aim = CFrame.new(origin, goal)
        local fns = SpreadFns()
        local hits = {}
        if fns then
            local ok = pcall(function()
                local deg = fns.Spread(LocalPlayer.Character, gun, stamp)
                local dirs = fns.Dirs(aim, pellets, math.rad(deg), stamp)
                local first = dirs[1] and dirs[1].Unit
                local want = (goal - origin).Unit
                if first then
                    local axis = first:Cross(want)
                    local angle = math.acos(math.clamp(first:Dot(want), -1, 1))
                    if axis.Magnitude > 1e-6 and angle > 1e-5 then
                        aim = CFrame.fromAxisAngle(axis.Unit, angle) * (aim - aim.Position) + origin
                    end
                end
                -- which pellets reach the target now
                local dist = (goal - origin).Magnitude
                local radius = math.max(target.Part.Size.Magnitude / 2, 1.5)
                local newDirs = fns.Dirs(aim, pellets, math.rad(deg), stamp)
                for i, d in ipairs(newDirs) do
                    local point = origin + d.Unit * dist
                    if (point - goal).Magnitude <= radius then hits[tostring(i)] = target.Hum end
                end
            end)
            if ok and next(hits) then return aim, hits end
        end
        hits["1"] = target.Hum
        return aim, hits
    end

    local auraShots = 0
    task.spawn(function()
        while gunsAlive do
            task.wait(0.05)
            if settings.KillAura then
                pcall(function()
                    local char = LocalPlayer.Character
                    local head = char and char:FindFirstChild("Head")
                    local shoot = Remote("Shoot")
                    if not head or not shoot then return end
                    local origin = head.Position
                    local targets = Targets(origin)
                    if settings.KillAuraVisible then
                        local seen = {}
                        for _, t in ipairs(targets) do if Visible(origin, t) then table.insert(seen, t) end end
                        targets = seen
                    end
                    if #targets == 0 then return end

                    for _, gun in ipairs(MyGuns()) do
                        local ammo = ServerAmmo(gun)
                        local reloading = ServerReloading(gun)
                        local delay = (GunValue(gun, "WeaponConfiguration", "FireDelay") or 0.3) + 0.03
                        if ammo <= 0 and not reloading then
                            AuraReload(gun)
                        elseif ammo > 0 and (not reloading or settings.KillAuraBackdate)
                            and os.clock() - (lastAuraShot[gun] or 0) >= delay then
                            local target = targets[1]
                            local now = Workspace:GetServerTimeNow()
                            local stamp = now
                            if reloading and settings.KillAuraBackdate and reloadStarted[gun] then
                                stamp = reloadStarted[gun] - 0.05
                            end
                            local pellets = math.max(1, GunValue(gun, "WeaponConfiguration", "PelletsPerBullet") or 1)
                            local aim, hits = AimShot(gun, origin, target, stamp, pellets)
                            lastAuraShot[gun] = os.clock()
                            shoot:FireServer(stamp, gun, aim, hits)
                            auraShots = auraShots + 1
                            -- keep the game's own ammo counter in step for the held gun
                            local clientAmmo = gun:FindFirstChild("ClientWeaponState") and gun.ClientWeaponState:FindFirstChild("CurrentAmmo")
                            if clientAmmo and clientAmmo.Value > 0 then clientAmmo.Value = clientAmmo.Value - 1 end
                            table.remove(targets, 1)
                            if #targets == 0 then targets = {target} end
                        end
                    end
                end)
            end
        end
    end)

    local gunSection = ui.Section(list, "Guns", 7, "DeadRails.Guns", true)
    ui.Toggle(gunSection, "Auto reload when empty (no click needed)", settings, "AutoReloadEmpty", 1, Save)
    ui.Toggle(gunSection, "Auto reload when you stop shooting", settings, "AutoReloadIdle", 2, Save)
    ui.Slider(gunSection, "...after this many seconds", settings, "AutoReloadIdleSecs", 3, {Min = 0.3, Max = 5, Step = 0.1}, Save)
    ui.Slider(gunSection, "...when the mag is below (%)", settings, "AutoReloadBelow", 4, {Min = 10, Max = 100, Step = 5}, Save)
    ui.Toggle(gunSection, "Fire through reload (revolvers, shotguns: guns that load one round at a time)", settings, "FireThroughReload", 5, Save)
    ui.Label(gunSection, "Magazine guns (Thompson, Mauser...) can't fire while reloading: the server ignores those shots.", 6, {Faded = true, Height = 30})
    ui.Toggle(gunSection, "TEST: faster reload (your side only; the server may not agree)", settings, "FastReloadTest", 7, function()
        Save()
        if not settings.FastReloadTest then pcall(function() LocalPlayer:SetAttribute("ReloadDurationMultiplier", nil) end) end
    end)
    ui.Slider(gunSection, "Faster reload multiplier (lower = faster)", settings, "FastReloadMult", 8, {Min = 0.1, Max = 1, Step = 0.05}, Save)

    local auraSection = ui.Section(list, "Kill aura (test)", 8, "DeadRails.KillAura", true)
    ui.Toggle(auraSection, "Kill aura (shoots zombies in range for you, reloads by itself)", settings, "KillAura", 1, Save)
    ui.Slider(auraSection, "Range (studs, guns reach 500)", settings, "KillAuraRange", 2, {Min = 25, Max = 500, Step = 25}, Save)
    ui.Toggle(auraSection, "Aim for the head", settings, "KillAuraHead", 3, Save)
    ui.Toggle(auraSection, "Only zombies with nothing in the way", settings, "KillAuraVisible", 4, Save)
    ui.Toggle(auraSection, "TEST: use every gun you carry (fires from your backpack, no holding needed)", settings, "KillAuraAllGuns", 5, Save)
    ui.Toggle(auraSection, "TEST: backdate shots while a gun reloads (reload bypass attempt)", settings, "KillAuraBackdate", 6, Save)
    local auraStatus = ui.Label(auraSection, "", 7, {Faded = true})
    task.spawn(function()
        while gunsAlive do
            task.wait(1)
            if auraStatus.Parent then auraStatus.Text = ("Shots sent: %d (watch the zombies' health to see what lands)"):format(auraShots) end
        end
    end)

    local acSection = ui.Section(list, "Anti-cheat tests", 9, "DeadRails.AntiCheat", true)

    local function Remote(path)
        local node = ReplicatedStorage
        for _, name in ipairs(path) do
            node = node and node:FindFirstChild(name)
        end
        return node
    end

    local sprintRemote = function()
        return Remote({"Remotes", "RequestSprint"})
    end

    local sprintWasOn = false
    local savedWalkSpeed = nil

    local function SprintStep()
        local remote = sprintRemote()
        local character = LocalPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")

        if settings.AlwaysSprint then
            if humanoid then
                if not sprintWasOn then
                    savedWalkSpeed = humanoid.WalkSpeed
                end
                humanoid.WalkSpeed = settings.SprintSpeed
            end

            -- Re-send now and then in case the server drops it (stamina etc).
            if remote then
                remote:FireServer(true)
            end

            sprintWasOn = true
        elseif sprintWasOn then
            sprintWasOn = false

            if remote then
                remote:FireServer(false)
            end

            if humanoid and savedWalkSpeed then
                humanoid.WalkSpeed = savedWalkSpeed
            end
        end
    end

    ui.Toggle(acSection, "Always sprint (server thinks you're sprinting)", settings, "AlwaysSprint", 1, Save)
    ui.Slider(acSection, "Sprint walk speed", settings, "SprintSpeed", 2, {Min = 16, Max = 40, TypeMax = 200}, Save)
    ui.Label(acSection, "Real sprint is 19; the server allows up to ~32 while sprinting, so 30 is the safe "
        .. "default. Turn Movement > Walk speed off while using this.", 3, {Faded = true, Height = 48})

    task.spawn(function()
        while running do
            pcall(SprintStep)
            task.wait(0.5)
        end
    end)

    -- Ragdoll / physics test: listen for the game's ragdoll + physics-incident remotes
    -- (logs their arguments), and a button to ask the server for a ragdoll flop.
    local function DescribeArgs(...)
        local parts = {}
        for i = 1, select("#", ...) do
            local value = select(i, ...)
            parts[i] = typeof(value) == "Instance" and value:GetFullName() or tostring(value)
        end
        return table.concat(parts, ", ")
    end

    for _, name in ipairs({"RagdollFlop", "PhysicsIncident"}) do
        local remote = Remote({"Shared", "Universe", "Network", "RemoteEvent", name})

        if remote then
            local connection = remote.OnClientEvent:Connect(function(...)
                Dawn.Log("Event", ("%s from server: (%s)"):format(name, DescribeArgs(...)))
            end)

            tab:Add(function()
                connection:Disconnect()
            end)
        end
    end

    ui.Button(acSection, "TEST: ask server to ragdoll me (RagdollFlop)", 4, function()
        local remote = Remote({"Shared", "Universe", "Network", "RemoteEvent", "RagdollFlop"})

        if remote then
            remote:FireServer()
            Dawn.Log("Event", "Sent RagdollFlop() - watch your character and the log")
        else
            Dawn.Log("Error", "RagdollFlop remote not found")
        end
    end)
    ui.Label(acSection, "Also logs whenever the game itself sends RagdollFlop / PhysicsIncident, so get "
        .. "knocked down normally too and send the log + a recording.", 5, {Faded = true, Height = 48})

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
