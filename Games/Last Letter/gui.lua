-- Dawn's Scriptbase
-- Games/Last Letter/gui.lua   (Last Letter)
--
-- How a round works (PlayerScripts.Client.GameHandler):
--   Remotes.Rotate(reset, letters, playerName, chair): it's playerName's turn, and the word has
--   to start with `letters` (one letter in Last Letter mode, more in others). "Picking" / "Ended"
--   are special values.
--   Remotes.TableText(tableName, text): what's being typed at that table (the finished word
--   is the last text before the turn moves on).
-- Remotes is ReplicatedStorage.Constants.Remotes (Packet library). We find the game's own copy
-- with getgc so we listen on the same packets it does.
-- The game's dictionary is on the server, so word lists come from GitHub:
--   dolph/dictionary popular.txt (~25k common words) first, dwyl words_alpha (~370k) as backup.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer

local COMMON_URL = "https://raw.githubusercontent.com/dolph/dictionary/master/popular.txt"
local BIG_URL = "https://raw.githubusercontent.com/dwyl/english-words/master/words_alpha.txt"

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI
    local style = Dawn.Style or {}

    local settings = Dawn.GameConfig.Section("LastLetter")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {Popup = true, Prefer = "Short", MinLength = 3, MaxLength = 12, Shown = 3, UseBig = true, PopupPos = nil})

    local alive = true
    tab:Add(function() alive = false end)
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Last Letter] " .. msg) end

    -- Word lists ------------------------------------------------------------------------------------
    local lists = {Common = nil, Big = nil}  -- [name] = {[prefix letter] = {words}}
    local loading = {}

    local function Index(text)
        local byLetter = {}
        for word in text:gmatch("[^\r\n]+") do
            word = word:lower():gsub("%s", "")
            if word:match("^%a+$") then
                local first = word:sub(1, 1)
                byLetter[first] = byLetter[first] or {}
                table.insert(byLetter[first], word)
            end
        end
        return byLetter
    end

    local function Load(name, url)
        if lists[name] or loading[name] then return end
        loading[name] = true
        task.spawn(function()
            local ok, text = pcall(function() return game:HttpGet(url, true) end)
            if ok and type(text) == "string" and #text > 1000 then
                lists[name] = Index(text)
                log("Event", name .. " word list loaded")
            else
                log("Error", "Couldn't download the " .. name .. " word list: " .. tostring(text))
            end
            loading[name] = false
        end)
    end
    Load("Common", COMMON_URL)
    if settings.UseBig then Load("Big", BIG_URL) end

    -- Game state ----------------------------------------------------------------------------------------
    local used = {}            -- words already said this game (lowercase)
    local prefix = ""          -- what the current word has to start with
    local turnPlayer = ""      -- whose turn it is
    local lastTableText = {}   -- [table] = text
    local myTable = nil
    local skipped = {}         -- words you skipped with "Next"

    -- Every word said this game, newest last (shown on the right, and never suggested).
    local usedOrder = {}
    local function MarkUsed(word, why)
        word = tostring(word or ""):lower():gsub("[^%a]", "")
        if #word < 2 or used[word] then return end
        used[word] = why or "used"
        table.insert(usedOrder, word)
    end

    local function Candidates(list, p, minLen, maxLen, seen, out)
        local bucket = list and list[p:sub(1, 1)]
        if not bucket then return end
        for _, w in ipairs(bucket) do
            if #w >= minLen and #w <= maxLen and w:sub(1, #p) == p and not used[w] and not skipped[w] and not seen[w] then
                seen[w] = true
                table.insert(out, w)
            end
        end
    end

    local function Shuffle(t)
        for i = #t, 2, -1 do local j = math.random(1, i) t[i], t[j] = t[j], t[i] end
        return t
    end

    -- Picks: 3 "normal" words (common list, 5-9 letters), then 10 more: half common, half
    -- long or unusual (big list). Picks stay the same until the letters change or you skip.
    local picks = {Key = nil, Normal = {}, More = {}}
    local function Suggest()
        local p = prefix:lower()
        if p == "" or not p:match("^%a+$") then return picks end
        local key = p .. "|" .. #usedOrder .. "|" .. tostring(next(skipped))
        if picks.Key == key then return picks end
        local seen = {}
        local normal, common, big = {}, {}, {}
        Candidates(lists.Common, p, math.max(settings.MinLength, 5), math.min(settings.MaxLength, 9), seen, normal)
        -- most "normal": 6-7 letters first
        Shuffle(normal)
        table.sort(normal, function(a, b) return math.abs(#a - 6.5) < math.abs(#b - 6.5) end)
        local out = {Key = key, Normal = {}, More = {}}
        for i = 1, math.min(3, #normal) do table.insert(out.Normal, normal[i]) end
        for i = 4, #normal do table.insert(common, normal[i]) end
        Candidates(lists.Common, p, settings.MinLength, settings.MaxLength, seen, common)
        if settings.UseBig then Candidates(lists.Big, p, math.max(settings.MinLength, 8), settings.MaxLength, seen, big) end
        Shuffle(common)
        Shuffle(big)
        -- if the common list had no "normal" word, take any common one
        while #out.Normal < 3 and #common > 0 do table.insert(out.Normal, table.remove(common, 1)) end
        while #out.Normal < 3 and #big > 0 do table.insert(out.Normal, table.remove(big, 1)) end
        local ci, bi = 1, 1
        while #out.More < 10 and (common[ci] or big[bi]) do
            if common[ci] then table.insert(out.More, common[ci]) ci = ci + 1 end
            if #out.More < 10 and big[bi] then table.insert(out.More, big[bi]) bi = bi + 1 end
        end
        picks = out
        return out
    end

    -- Popup ----------------------------------------------------------------------------------------------
    local gui = Instance.new("ScreenGui")
    gui.Name = "DawnsLastLetter"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 50
    gui.Parent = Dawn.GuiData.Screen:GetInstance().Parent
    tab:Add(function() gui:Destroy() end)

    local fill = style.Fill or Color3.fromRGB(24, 22, 34)
    local outline = style.Outline or Color3.fromRGB(150, 120, 255)
    local textColor = style.Text or Color3.new(1, 1, 1)
    local accent = style.Selected or outline

    local panel = Instance.new("Frame")
    panel.Name = "Popup"
    panel.Size = UDim2.fromOffset(240, 0)
    panel.AutomaticSize = Enum.AutomaticSize.Y
    panel.AnchorPoint = Vector2.new(0.5, 0)
    panel.Position = settings.PopupPos and UDim2.fromOffset(settings.PopupPos[1], settings.PopupPos[2]) or UDim2.new(0.5, 0, 0, 90)
    panel.BackgroundColor3 = fill
    panel.BackgroundTransparency = 0.1
    panel.Active = true
    panel.Parent = gui
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)
    local stroke = Instance.new("UIStroke", panel)
    stroke.Color = outline
    stroke.Thickness = 2
    stroke.Transparency = style.StrokeTransparency or 0.35
    local pad = Instance.new("UIPadding", panel)
    pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
    pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
    local layout = Instance.new("UIListLayout", panel)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)

    local function Text(order, size, bold)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Size = UDim2.new(1, 0, 0, size + 6)
        l.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
        l.TextSize = size
        l.TextColor3 = textColor
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.RichText = true
        l.LayoutOrder = order
        l.Parent = panel
        return l
    end

    panel.Size = UDim2.fromOffset(420, 0)

    local header = Text(1, 13, false)
    header.TextTransparency = 0.15

    local columns = Instance.new("Frame")
    columns.BackgroundTransparency = 1
    columns.Size = UDim2.new(1, 0, 0, 0)
    columns.AutomaticSize = Enum.AutomaticSize.Y
    columns.LayoutOrder = 2
    columns.Parent = panel

    local function Column(x, width)
        local c = Instance.new("TextLabel")
        c.BackgroundTransparency = 1
        c.Position = UDim2.new(x, 0, 0, 0)
        c.Size = UDim2.new(width, -6, 0, 0)
        c.AutomaticSize = Enum.AutomaticSize.Y
        c.Font = Enum.Font.GothamMedium
        c.TextSize = 14
        c.TextColor3 = textColor
        c.TextXAlignment = Enum.TextXAlignment.Left
        c.TextYAlignment = Enum.TextYAlignment.Top
        c.TextWrapped = true
        c.RichText = true
        c.Parent = columns
        return c
    end
    local left = Column(0, 0.6)
    local right = Column(0.6, 0.4)
    right.TextSize = 12

    local nextButton = Instance.new("TextButton")
    nextButton.Size = UDim2.new(1, 0, 0, 24)
    nextButton.BackgroundColor3 = fill
    nextButton.BackgroundTransparency = 0
    nextButton.Font = Enum.Font.GothamBold
    nextButton.TextSize = 12
    nextButton.TextColor3 = textColor
    nextButton.Text = "Skip the top word"
    nextButton.AutoButtonColor = true
    nextButton.LayoutOrder = 4
    nextButton.Parent = panel
    Instance.new("UICorner", nextButton).CornerRadius = UDim.new(0, 6)
    local bstroke = Instance.new("UIStroke", nextButton)
    bstroke.Color = outline
    bstroke.Transparency = 0.4
    bstroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

    local GREEN, BLUE, RED, GREY = "7CFF8A", "7FC8FF", "FF7070", "AAAAAA"
    local function C(hex, t) return ('<font color="#%s">%s</font>'):format(hex, t) end

    local function UsedText()
        local lines = {C(RED, ("<b>Used: %d</b>"):format(#usedOrder))}
        for i = #usedOrder, math.max(1, #usedOrder - 17), -1 do
            local w = usedOrder[i]
            table.insert(lines, C(used[w] == "rejected" and GREY or RED, w .. (used[w] == "rejected" and " (rejected)" or "")))
        end
        if #usedOrder > 18 then table.insert(lines, C(GREY, ("+%d more"):format(#usedOrder - 18))) end
        return table.concat(lines, "\n")
    end

    local function Refresh()
        panel.Visible = settings.Popup
        if not settings.Popup then return end
        right.Text = UsedText()
        local mine = turnPlayer == LocalPlayer.Name
        if prefix == "" then
            header.Text = "Waiting for a turn..."
            left.Text = lists.Common and "" or "Loading word list..."
            return
        end
        header.Text = (mine and "<b>Your turn!</b>  " or (turnPlayer ~= "" and (turnPlayer .. "'s turn  ") or "")) .. "Starts with: <b>" .. prefix:upper() .. "</b>"
        local p = Suggest()
        if #p.Normal == 0 then
            left.Text = lists.Common and "No word found" or "Loading words..."
            return
        end
        local lines = {}
        for _, w in ipairs(p.Normal) do table.insert(lines, C(GREEN, "<b>" .. w:upper() .. "</b>")) end
        if #p.More > 0 then
            table.insert(lines, "")
            for _, w in ipairs(p.More) do table.insert(lines, C(BLUE, w)) end
        end
        left.Text = table.concat(lines, "\n")
        -- green words bigger
        left.TextSize = 15
    end

    nextButton.Activated:Connect(function()
        local top = picks.Normal and picks.Normal[1]
        if top then skipped[top] = true end
        picks.Key = nil
        Refresh()
    end)

    -- dragging
    do
        local dragging, startPos, startMouse
        panel.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging, startMouse, startPos = true, input.Position, panel.AbsolutePosition
            end
        end)
        local c1 = UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local d = input.Position - startMouse
                local x = startPos.X + d.X + panel.AbsoluteSize.X / 2
                local y = startPos.Y + d.Y
                panel.Position = UDim2.fromOffset(x, y)
            end
        end)
        local c2 = UserInputService.InputEnded:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
                settings.PopupPos = {panel.Position.X.Offset, panel.Position.Y.Offset}
                Save()
            end
        end)
        tab:Add(function() c1:Disconnect() c2:Disconnect() end)
    end

    -- Listening to the game -------------------------------------------------------------------------
    local remotes
    local function FindRemotes()
        if remotes then return remotes end
        if type(getgc) ~= "function" then return nil end
        for _, t in ipairs(getgc(true)) do
            if type(t) == "table" and rawget(t, "Rotate") and rawget(t, "TableText") and rawget(t, "GetWordFromPlayer") then
                remotes = t
                break
            end
        end
        return remotes
    end

    local conns = {}
    tab:Add(function() for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end end)

    local function Hook()
        local r = FindRemotes()
        if not r then return false end
        table.insert(conns, r.Rotate.OnClientEvent:Connect(function(reset, letters, player)
            -- the word that was just played is the table's last text
            if myTable and lastTableText[myTable] and #lastTableText[myTable] > 1 then
                MarkUsed(lastTableText[myTable])
                lastTableText[myTable] = nil
            end
            if letters == "Picking" or letters == "" then
                prefix = ""
            elseif player == "Ended" then
                prefix = ""
            else
                prefix = tostring(letters)
            end
            turnPlayer = tostring(player or "")
            table.clear(skipped)
            picks.Key = nil
            Refresh()
        end))
        -- a word of yours the game rejected: don't suggest it again
        table.insert(conns, r.AnswerResults.OnClientEvent:Connect(function(ok, userId)
            if not ok and myTable and lastTableText[myTable] then
                -- not a word the game accepts: show it as rejected and never suggest it
                MarkUsed(lastTableText[myTable], "rejected")
                lastTableText[myTable] = nil
                picks.Key = nil
                Refresh()
            elseif ok and myTable and lastTableText[myTable] then
                MarkUsed(lastTableText[myTable])
                picks.Key = nil
                Refresh()
            end
        end))
        table.insert(conns, r.TableText.OnClientEvent:Connect(function(tableName, text)
            lastTableText[tableName] = text
        end))
        table.insert(conns, r.InTable.OnClientEvent:Connect(function(t)
            myTable = typeof(t) == "Instance" and t.Name or myTable
        end))
        table.insert(conns, r.GameStarting.OnClientEvent:Connect(function()
            table.clear(used)
            table.clear(usedOrder)
            picks.Key = nil
            table.clear(skipped)
            prefix, turnPlayer = "", ""
            Refresh()
        end))
        table.insert(conns, r.GameEnded.OnClientEvent:Connect(function()
            prefix, turnPlayer = "", ""
            Refresh()
        end))
        log("Event", "Listening to the game's rounds")
        return true
    end

    task.spawn(function()
        for _ = 1, 30 do
            if not alive then return end
            if pcall(Hook) and remotes then break end
            task.wait(2)
        end
        if not remotes then log("Error", "Couldn't find the game's remotes (getgc)") end
    end)

    task.spawn(function()
        while alive do
            task.wait(1)
            pcall(Refresh)
        end
    end)

    -- UI -----------------------------------------------------------------------------------------------
    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "LastLetterMain")
    local section = ui.Section(list, "Word helper", 1, "LastLetter.Words", true)
    ui.Toggle(section, "Show the word popup (drag it anywhere)", settings, "Popup", 1, function() Save() Refresh() end)
    ui.Slider(section, "Shortest word", settings, "MinLength", 3, {Min = 1, Max = 10}, function() Save() Refresh() end)
    ui.Slider(section, "Longest word", settings, "MaxLength", 4, {Min = 3, Max = 25}, function() Save() Refresh() end)
    ui.Toggle(section, "Use the big word list too when common words run out", settings, "UseBig", 6, function()
        Save()
        if settings.UseBig then Load("Big", BIG_URL) end
        Refresh()
    end)
    ui.Label(section, "Green: 3 normal words (5-9 letters). Blue: 10 more, common and long. Right: every word used this game (and rejected ones), never suggested.", 7, {Faded = true, Height = 44})

    Refresh()
end
