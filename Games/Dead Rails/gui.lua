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
-- Round features (ESP, train, items) come once there's a round dump + recording.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

local REFRESH_INTERVAL = 2

local function Trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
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

    ui.Label(list, "Round stuff (ESP for items, enemies, the train) comes after a round dump + recording.",
        3, {Faded = true, Height = 34})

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
