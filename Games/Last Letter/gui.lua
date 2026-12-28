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

-- Known: the 10,000 most used English words, most used first (first20hours/google-10000-english).
local KNOWN_URL = "https://raw.githubusercontent.com/first20hours/google-10000-english/master/google-10000-english-usa.txt"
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
    local lists = {Known = nil, Common = nil, Big = nil}  -- [name] = {[first letter] = {words}}
    local knownRank = {} -- [word] = how common it is (1 = most used)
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
                if name == "Known" then
                    local i = 0
                    for word in text:gmatch("[^\r\n]+") do
                        i = i + 1
                        word = word:lower():gsub("%s", "")
                        if not knownRank[word] then knownRank[word] = i end
                    end
                end
                log("Event", name .. " word list loaded")
            else
                log("Error", "Couldn't download the " .. name .. " word list: " .. tostring(text))
            end
            loading[name] = false
        end)
    end
    Load("Known", KNOWN_URL)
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

    -- How many unused words start with `ending` (in the common list): low = a trap.
    local followCache = {}
    local function FollowUps(ending)
        local key = ending .. "|" .. #usedOrder
        if followCache[key] then return followCache[key] end
        local n = 0
        for _, name in ipairs({"Common", "Known"}) do
            local bucket = lists[name] and lists[name][ending:sub(1, 1)]
            for _, w in ipairs(bucket or {}) do
                if w:sub(1, #ending) == ending and not used[w] then n = n + 1 end
            end
        end
        followCache[key] = n
        return n
    end

    -- Picks:
    --   Normal (green, 3): KNOWN words (the most used English words), 4-9 letters, most used first.
    --   Trap (purple, 3): words whose ending leaves the next player the fewest options.
    --   More (blue, 10): half common, half long / unusual.
    -- They stay the same until the letters change, a word is used, or you skip.
    local picks = {Key = nil, Normal = {}, Trap = {}, More = {}}
    local function Suggest()
        local p = prefix:lower()
        if p == "" or not p:match("^%a+$") then return picks end
        local key = p .. "|" .. #usedOrder .. "|" .. tostring(next(skipped))
        if picks.Key == key then return picks end
        local out = {Key = key, Normal = {}, Trap = {}, More = {}}
        local taken = {}
        local function take(list, w) taken[w] = true table.insert(list, w) end

        -- green: known words, by how common they are
        local known = {}
        Candidates(lists.Known, p, math.max(settings.MinLength, 4), math.min(settings.MaxLength, 9), {}, known)
        table.sort(known, function(a, b) return (knownRank[a] or 1e9) < (knownRank[b] or 1e9) end)
        for _, w in ipairs(known) do
            if #out.Normal >= 3 then break end
            take(out.Normal, w)
        end

        -- purple: traps (the next word has to start with this word's last letters)
        local endLen = math.max(1, #p == 1 and 1 or #p)
        local pool = {}
        Candidates(lists.Known, p, math.max(settings.MinLength, 3), settings.MaxLength, {}, pool)
        Candidates(lists.Common, p, math.max(settings.MinLength, 3), math.min(settings.MaxLength, 11), {}, pool)
        local scored, seenTrap = {}, {}
        for _, w in ipairs(pool) do
            if not taken[w] and not seenTrap[w] and #w > endLen then
                seenTrap[w] = true
                table.insert(scored, {W = w, N = FollowUps(w:sub(-endLen)), R = knownRank[w] or 50000})
            end
        end
        table.sort(scored, function(a, b) if a.N ~= b.N then return a.N < b.N end return a.R < b.R end)
        out.TrapCount = {}
        for _, t in ipairs(scored) do
            if #out.Trap >= 3 then break end
            take(out.Trap, t.W)
            out.TrapCount[t.W] = t.N
        end

        -- blue: more, common and long
        local seen = {}
        for w in pairs(taken) do seen[w] = true end
        local common, big = {}, {}
        Candidates(lists.Common, p, settings.MinLength, settings.MaxLength, seen, common)
        Candidates(lists.Known, p, settings.MinLength, settings.MaxLength, seen, common)
        if settings.UseBig then Candidates(lists.Big, p, math.max(settings.MinLength, 8), settings.MaxLength, seen, big) end
        Shuffle(common)
        Shuffle(big)
        while #out.Normal < 3 and #common > 0 do take(out.Normal, table.remove(common, 1)) end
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

    local GREEN, BLUE, RED, GREY, PURPLE = "7CFF8A", "7FC8FF", "FF7070", "AAAAAA", "D59CFF"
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
        if #p.Trap > 0 then
            table.insert(lines, "")
            for _, w in ipairs(p.Trap) do
                local n = p.TrapCount and p.TrapCount[w]
                table.insert(lines, C(PURPLE, "<b>" .. w:upper() .. "</b>" .. (n and ("  <i>trap: " .. n .. " replies</i>") or "")))
            end
        end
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

    -- The word being typed, read from the game's own word display (PlayerGui InGame
    -- Frame.CurrentWord: one box per letter, prefix included) and the table's billboard.
    -- Snapshotted often, because the game clears it the moment the turn moves on.
    local lastWord = ""
    local function ReadWord()
        local word = ""
        pcall(function()
            local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
            local frame = pg and pg:FindFirstChild("InGame")
            frame = frame and frame:FindFirstChild("Frame")
            local cw = frame and frame:FindFirstChild("CurrentWord")
            if not cw then return end
            local boxes = {}
            for _, child in ipairs(cw:GetChildren()) do
                local letter = child:FindFirstChild("Letter")
                if child.Name ~= "Extra" and letter and letter:IsA("TextLabel") and child:IsA("GuiObject") and child.Visible then
                    table.insert(boxes, {Order = child.LayoutOrder, Text = letter.Text})
                end
            end
            table.sort(boxes, function(a, b) return a.Order < b.Order end)
            for _, b in ipairs(boxes) do word = word .. b.Text end
        end)
        word = word:gsub("[^%a]", "")
        if #word < 2 and myTable then
            pcall(function()
                local t = workspace:FindFirstChild("Tables")
                t = t and t:FindFirstChild(myTable)
                local label = t and t.Billboard.Gui:FindFirstChild("CurrentWord")
                if label then word = tostring(label.Text):gsub("[^%a]", "") end
            end)
        end
        return word
    end

    task.spawn(function()
        while alive do
            task.wait(0.05)
            local w = ReadWord()
            if #w >= 2 and w:lower() ~= prefix:lower() then lastWord = w:lower() end
        end
    end)

    local function Hook()
        local r = FindRemotes()
        if not r then return false end
        table.insert(conns, r.Rotate.OnClientEvent:Connect(function(reset, letters, player)
            -- the word that was just played is the table's last text
            if lastWord ~= "" then
                MarkUsed(lastWord)
                lastWord = ""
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
            if lastWord == "" then return end
            if not ok then
                -- not a word the game accepts: show it as rejected and never suggest it
                MarkUsed(lastWord, "rejected")
            else
                MarkUsed(lastWord)
            end
            lastWord = ""
            picks.Key = nil
            Refresh()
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
    ui.Label(section, "Green: 3 well-known words. Purple: trap words (fewest replies for the next player). Blue: 10 more. Right: every word used this game, never suggested.", 7, {Faded = true, Height = 44})

    Refresh()
end
