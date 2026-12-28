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

-- The game's dictionary is dwyl/english-words words_alpha (370k words): its "removed words"
-- list (Ui.List) is made of words_alpha's own typos. So that's the list of VALID words, minus
-- the removed ones (read from the game's List module with getgc).
-- How well-known a word is comes from hermitdave/FrequencyWords en_50k (subtitles, most used first).
local VALID_URL = "https://raw.githubusercontent.com/dwyl/english-words/master/words_alpha.txt"
local FREQ_URL = "https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/en/en_50k.txt"

return function(tab)
    local Dawn = tab.Dawn
    local ui = Dawn.UI
    local style = Dawn.Style or {}

    local settings = Dawn.GameConfig.Section("LastLetter")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {Popup = true, Prefer = "Short", MinLength = 3, MaxLength = 12, Shown = 3, PopupPos = nil})

    local alive = true
    tab:Add(function() alive = false end)
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Last Letter] " .. msg) end

    -- Word lists ------------------------------------------------------------------------------------
    local valid = nil        -- [first letter] = {words}  (the game's dictionary)
    local validSet = {}      -- [word] = true
    local rank = {}          -- [word] = 1 (most used) ... 50000
    local removed = {}       -- [word] = true (the game took these out)
    local ready = false

    local function ReadRemoved()
        if type(getgc) ~= "function" then return end
        for _, t in ipairs(getgc(true)) do
            if type(t) == "table" and type(rawget(t, "RemovedWords")) == "table" then
                for _, group in pairs(t.RemovedWords) do
                    for _, line in pairs(type(group) == "table" and group or {}) do
                        local w = tostring(line):match("^%s*(%a+)")
                        if w then removed[w:lower()] = true end
                    end
                end
                return
            end
        end
    end

    task.spawn(function()
        pcall(ReadRemoved)
        local okV, text = pcall(function() return game:HttpGet(VALID_URL, true) end)
        if not okV or type(text) ~= "string" or #text < 100000 then
            log("Error", "Couldn't download the dictionary: " .. tostring(text))
            return
        end
        local byLetter, n = {}, 0
        for word in text:gmatch("[^\r\n]+") do
            word = word:lower():gsub("%s", "")
            if #word > 0 and not removed[word] then
                local first = word:sub(1, 1)
                local bucket = byLetter[first]
                if not bucket then bucket = {} byLetter[first] = bucket end
                bucket[#bucket + 1] = word
                validSet[word] = true
            end
            n = n + 1
            if n % 40000 == 0 then task.wait() end
        end
        valid = byLetter
        local okF, freq = pcall(function() return game:HttpGet(FREQ_URL, true) end)
        if okF and type(freq) == "string" then
            local i = 0
            for word in freq:gmatch("(%a+)%s+%d+") do
                word = word:lower()
                if validSet[word] and not rank[word] then
                    i = i + 1
                    rank[word] = i
                end
            end
        end
        ready = true
        log("Event", "Dictionary loaded (" .. n .. " words)")
    end)

    local function Rank(w) return rank[w] or 1e9 end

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

    local function Shuffle(t)
        for i = #t, 2, -1 do local j = math.random(1, i) t[i], t[j] = t[j], t[i] end
        return t
    end

    -- Every valid, unused word starting with p.
    local function Candidates(p)
        local out = {}
        for _, w in ipairs(valid and valid[p:sub(1, 1)] or {}) do
            if #w >= settings.MinLength and #w <= settings.MaxLength and w:sub(1, #p) == p
                and not used[w] and not skipped[w] then
                out[#out + 1] = w
            end
        end
        return out
    end

    -- How many valid, unused words start with `ending` (what the next player could say).
    local followCache = {}
    local function FollowUps(ending)
        local key = ending .. "|" .. #usedOrder
        local hit = followCache[key]
        if hit then return hit end
        local n = 0
        for _, w in ipairs(valid and valid[ending:sub(1, 1)] or {}) do
            if w:sub(1, #ending) == ending and not used[w] then n = n + 1 end
        end
        followCache[key] = n
        return n
    end

    -- Picks (all of them are in the game's dictionary):
    --   Normal (green, 3): the most used words, 4-9 letters
    --   Trap (purple, 3): well-known words that leave the next player the fewest replies
    --   More (blue, 10): the next most used words, then long ones
    local picks = {Key = nil, Normal = {}, Trap = {}, More = {}}
    local function Suggest()
        local p = prefix:lower()
        if not ready or p == "" or not p:match("^%a+$") then return picks end
        local key = p .. "|" .. #usedOrder .. "|" .. tostring(next(skipped))
        if picks.Key == key then return picks end
        local all = Candidates(p)
        table.sort(all, function(a, b) local ra, rb = Rank(a), Rank(b) if ra ~= rb then return ra < rb end return #a < #b end)
        local out = {Key = key, Normal = {}, Trap = {}, More = {}, TrapCount = {}}
        local taken = {}

        for _, w in ipairs(all) do
            if #out.Normal >= 3 then break end
            if #w >= 4 and #w <= 9 then taken[w] = true table.insert(out.Normal, w) end
        end
        for _, w in ipairs(all) do -- nothing 4-9 letters: any
            if #out.Normal >= 3 then break end
            if not taken[w] then taken[w] = true table.insert(out.Normal, w) end
        end

        -- traps: among words people know (top 30k), the fewest replies
        local endLen = #p
        local scored = {}
        for _, w in ipairs(all) do
            if not taken[w] and Rank(w) <= 30000 and #w > endLen then
                table.insert(scored, {W = w, N = FollowUps(w:sub(-endLen)), R = Rank(w)})
            end
            if #scored >= 600 then break end
        end
        table.sort(scored, function(a, b) if a.N ~= b.N then return a.N < b.N end return a.R < b.R end)
        for _, t in ipairs(scored) do
            if #out.Trap >= 3 then break end
            taken[t.W] = true
            table.insert(out.Trap, t.W)
            out.TrapCount[t.W] = t.N
        end

        -- more: 6 by how well-known, then 4 long ones
        for _, w in ipairs(all) do
            if #out.More >= 6 then break end
            if not taken[w] then taken[w] = true table.insert(out.More, w) end
        end
        local long = {}
        for _, w in ipairs(all) do
            if not taken[w] and #w >= 9 then table.insert(long, w) end
            if #long >= 40 then break end
        end
        if #long < 4 then
            for _, w in ipairs(all) do if not taken[w] and #w >= 9 then table.insert(long, w) end end
            Shuffle(long)
        end
        for _, w in ipairs(long) do
            if #out.More >= 10 then break end
            if not taken[w] then taken[w] = true table.insert(out.More, w) end
        end
        out.Total = #all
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
            left.Text = ready and "" or "Loading the dictionary..."
            return
        end
        header.Text = (mine and "<b>Your turn!</b>  " or (turnPlayer ~= "" and (turnPlayer .. "'s turn  ") or "")) .. "Starts with: <b>" .. prefix:upper() .. "</b>"
        local p = Suggest()
        if p.Total then header.Text = header.Text .. ("  <font color=\"#AAAAAA\">(%d words fit)</font>"):format(p.Total) end
        if #p.Normal == 0 then
            left.Text = ready and "No word found" or "Loading the dictionary..."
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

    -- Other players' words: the server sends each letter they type (AddLetter, RemoveLetter).
    -- The game shows random letters instead, but the real letter is in the message.
    local typed = ""
    local function OthersWord()
        local p = prefix:lower()
        local t = typed:lower():gsub("[^%a]", "")
        for _, w in ipairs({t, p .. t}) do
            if #w >= 2 and w:sub(1, #p) == p and (validSet[w] or not ready) then return w end
        end
        return nil
    end

    local function FinishTurn(rejected)
        local mine = turnPlayer == LocalPlayer.Name
        local word = mine and lastWord or OthersWord()
        if word and word ~= "" then
            MarkUsed(word, rejected and "rejected" or nil)
            picks.Key = nil
        end
        if mine then lastWord = "" end
        typed = ""
    end

    local function Hook()
        local r = FindRemotes()
        if not r then return false end
        table.insert(conns, r.Rotate.OnClientEvent:Connect(function(reset, letters, player)
            -- the word that was just played is the table's last text
            FinishTurn(false)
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
            -- not accepted: shown as rejected, never suggested
            FinishTurn(not ok)
            Refresh()
        end))
        table.insert(conns, r.AddLetter.OnClientEvent:Connect(function(letter)
            typed = typed .. tostring(letter or "")
        end))
        table.insert(conns, r.RemoveLetter.OnClientEvent:Connect(function()
            typed = typed:sub(1, -2)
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
    ui.Label(section, "Green: 3 well-known words. Purple: trap words (fewest replies for the next player). Blue: 10 more. Right: every word used this game, never suggested.", 7, {Faded = true, Height = 44})

    Refresh()
end
