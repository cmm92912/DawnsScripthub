-- Dawn's Scriptbase
-- Universal/nativetab.lua
-- Other > Dawn native: every game script in Universal/gamelist.lua, each with a
-- Load button. Loading one adds its tab; loading it again reloads it.

local ROW_HEIGHT = 46
local REPO_API = "https://api.github.com/repos/cmm92912/DawnsScripthub/commits?per_page=1"
local BUTTON_WIDTH = 110
local RIGHT_GAP = 40

return function(GUI, GuiData, page, Options)
    Options = Options or {}

    local style = Options.Style
    local games = Options.Games or {}
    local frame = page.Frame

    local rows = {}
    local HttpService = game:GetService("HttpService")

    -- Last-updated times come from GitHub (latest commit touching that path).
    local function UrlPath(path)
        return (path:gsub(" ", "%%20"))
    end

    local function FetchUpdated(path)
        local url = REPO_API .. (path and ("&path=" .. UrlPath(path)) or "")
        local ok, body = pcall(function() return game:HttpGet(url, true) end)
        if not ok then return nil end
        local okJson, data = pcall(HttpService.JSONDecode, HttpService, body)
        local iso = okJson and type(data) == "table" and data[1] and data[1].commit
            and data[1].commit.committer and data[1].commit.committer.date
        if not iso then return nil end
        local okDate, dt = pcall(DateTime.fromIsoDate, iso)
        return okDate and dt or nil
    end

    -- Universal/updates.lua: unix seconds of the last update, for the hub and each game.
    local updates = type(Options.Updates) == "table" and Options.Updates or {}
    local config = Options.Config -- {Section, Save}
    local nativeSettings = config and config.Section("DawnNative") or {}
    if nativeSettings.ShortTimes == nil then nativeSettings.ShortTimes = false end

    local UNITS = {
        {"year", "y", 365 * 86400}, {"month", "mo", 30 * 86400}, {"week", "w", 7 * 86400},
        {"day", "d", 86400}, {"hour", "h", 3600}, {"minute", "m", 60}, {"second", "s", 1},
    }

    -- Long: the 4 biggest units ("4 months, 3 weeks, 6 days, 4 hours ago").
    -- Short (switch): every unit ("4mo, 3w, 6d, 4h, 12m, 37s ago").
    local function Ago(dt)
        local secs = math.max(0, math.floor(DateTime.now().UnixTimestamp - dt.UnixTimestamp))
        if secs == 0 then return "just now" end
        local short = nativeSettings.ShortTimes
        local parts = {}
        for _, u in ipairs(UNITS) do
            local n = math.floor(secs / u[3])
            if n > 0 then
                secs = secs - n * u[3]
                table.insert(parts, short and (n .. u[2]) or (n .. " " .. u[1] .. (n == 1 and "" or "s")))
                if not short and #parts >= 4 then break end
            end
        end
        return table.concat(parts, ", ") .. " ago"
    end

    local function UpdatedText(dt)
        if not dt then return "Latest update: unknown" end
        local okFmt, when = pcall(function() return dt:FormatLocalTime("MMM D, h:mm:ss A", "en-us") end)
        return "Latest update: " .. (okFmt and when or "?") .. ", " .. Ago(dt)
    end

    local timeLabels = {} -- {Label, Get = function() return dt end}

    local function NewLabel(parent, text, size)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.Text = text
        label.TextSize = size or 15
        label.Font = Enum.Font.GothamMedium
        label.TextColor3 = style.Text
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.Parent = parent

        return label
    end

    local intro = NewLabel(frame, "Load one of Dawn's game scripts. Its tab shows up on the right.", 14)

    intro.Size = UDim2.new(1, -RIGHT_GAP, 0, 20)
    intro.LayoutOrder = -1
    intro.TextTransparency = 0.35

    local overall = NewLabel(frame, "Latest update: checking...", 13)
    overall.Size = UDim2.new(1, -RIGHT_GAP, 0, 18)
    overall.LayoutOrder = 0
    overall.TextTransparency = 0.2
    local overallTime
    table.insert(timeLabels, {Label = overall, Get = function() return overallTime end, Prefix = "Scripthub "})
    local shortSwitch = GUI.CreateWidget("Switch", frame, {
        Name = "ShortTimes",
        Text = "Short time format (4mo, 3w, 6d, 4h, 12m, 37s)",
        Value = nativeSettings.ShortTimes == true,
        Size = UDim2.new(1, -RIGHT_GAP, 0, 32),
        LayoutOrder = -2
    })

    local RefreshTimes
    local Resort

    -- Sorting (saved). Alphabetical ignores case.
    if type(nativeSettings.Sort) ~= "string" then nativeSettings.Sort = "AZ" end
    local sortRow = Instance.new("Frame")
    sortRow.Name = "Sort"
    sortRow.BackgroundTransparency = 1
    sortRow.Size = UDim2.new(1, -RIGHT_GAP, 0, 34)
    sortRow.LayoutOrder = -3
    sortRow.Parent = frame
    local sortLabel = NewLabel(sortRow, "Sort by", 14)
    sortLabel.Size = UDim2.new(0.35, 0, 1, 0)
    local sortDropdown = GUI.CreateWidget("Dropdown", sortRow, {
        Name = "SortDropdown",
        Options = {
            {Text = "Name (A-Z)", Value = "AZ"},
            {Text = "Name (Z-A)", Value = "ZA"},
            {Text = "Last updated (newest first)", Value = "Newest"},
            {Text = "Last updated (oldest first)", Value = "Oldest"},
            {Text = "Loaded first", Value = "Loaded"},
            {Text = "This game first", Value = "ThisGame"},
        },
        Value = nativeSettings.Sort,
        Position = UDim2.fromScale(0.35, 0),
        Size = UDim2.new(0.65, 0, 1, 0)
    })
    sortDropdown.OnChanged:Connect(function(value)
        nativeSettings.Sort = value
        if config then config.Save() end
        if Resort then Resort() end
    end)

    shortSwitch.OnChanged:Connect(function(value)
        nativeSettings.ShortTimes = value == true
        if config then config.Save() end
        if RefreshTimes then RefreshTimes() end
    end)

    local function FromUnix(n)
        return type(n) == "number" and DateTime.fromUnixTimestamp(n) or nil
    end

    task.spawn(function()
        overallTime = FromUnix(updates.Hub) or FetchUpdated(nil)
        overall.Text = "Scripthub " .. UpdatedText(overallTime):gsub("^L", "l")
    end)

    local status = NewLabel(frame, "", 14)

    status.Size = UDim2.new(1, -RIGHT_GAP, 0, 40)
    status.LayoutOrder = 100000
    status.TextTransparency = 0.25
    status.TextWrapped = true
    status.TextTruncate = Enum.TextTruncate.None
    status.TextYAlignment = Enum.TextYAlignment.Top

    if #games == 0 then
        local empty = NewLabel(frame, "No game scripts yet. Add them to Universal/gamelist.lua.", 15)

        empty.Size = UDim2.new(1, -RIGHT_GAP, 0, ROW_HEIGHT)
        empty.LayoutOrder = 1
    end

    local Refresh

    local function DisplayName(entry)
        local name = tostring(entry.Name or entry.Id)

        if Options.IsCurrentGame and Options.IsCurrentGame(entry) then
            name = name .. "  (this game)"
        end

        return name
    end

    for index, entry in ipairs(games) do
        local row = Instance.new("Frame")

        row.Name = "Game_" .. tostring(entry.Id)
        row.BackgroundTransparency = 1
        row.BorderSizePixel = 0
        row.Size = UDim2.new(1, -RIGHT_GAP, 0, ROW_HEIGHT)
        row.LayoutOrder = index
        row.Parent = frame

        local name = NewLabel(row, DisplayName(entry), 15)

        name.Size = UDim2.new(1, -(BUTTON_WIDTH + 12), 0, 24)

        local updated = NewLabel(row, "Latest update: checking...", 12)
        updated.Size = UDim2.new(1, -(BUTTON_WIDTH + 12), 0, 18)
        updated.Position = UDim2.fromOffset(0, 24)
        updated.TextTransparency = 0.4

        local folder = type(entry.Script) == "string" and entry.Script:match("^(.*)/[^/]+$")
        local updatedTime
        table.insert(timeLabels, {Label = updated, Get = function() return updatedTime end})
        task.spawn(function()
            updatedTime = FromUnix(updates.Games and updates.Games[entry.Id]) or (folder and FetchUpdated(folder))
            if updated.Parent then updated.Text = UpdatedText(updatedTime) end
            if rows[index] then rows[index].Time = updatedTime and updatedTime.UnixTimestamp or 0 end
            if Resort then Resort() end
        end)

        local button = GUI.CreateWidget("Button", row, {
            Name = "Load",
            Text = "Load",
            Position = UDim2.new(1, -BUTTON_WIDTH, 0, 2),
            Size = UDim2.fromOffset(BUTTON_WIDTH, ROW_HEIGHT - 4)
        })

        local loading = false

        button.OnClick:Connect(function()
            if loading then
                return
            end

            loading = true

            local gameName = tostring(entry.Name or entry.Id)

            status.Text = "Loading " .. gameName .. "..."
            pcall(function() button:SetEnabled(false) end)

            local ok, err = pcall(Options.Load, entry)

            loading = false

            -- Loading can update Universal and remove this tab, so check first.
            if button:IsDestroyed() then
                return
            end

            if ok then
                status.Text = "Loaded " .. gameName .. "."
            else
                status.Text = "Couldn't load " .. gameName .. ": " .. tostring(err)
                warn("[Scriptbase] " .. tostring(err))
            end

            button:SetEnabled(true)
            Refresh()
        end)

        -- Unload: only shown while the game's tab is loaded. Removes the tab and turns off
        -- everything it was running.
        local unload = GUI.CreateWidget("Button", row, {
            Name = "Unload",
            Text = "Unload",
            Position = UDim2.new(1, -(BUTTON_WIDTH * 2 + 8), 0, 2),
            Size = UDim2.fromOffset(BUTTON_WIDTH, ROW_HEIGHT - 4)
        })

        unload.OnClick:Connect(function()
            local gameName = tostring(entry.Name or entry.Id)
            local ok, err = pcall(Options.Unload, entry)
            if unload:IsDestroyed() then return end
            status.Text = ok and ("Unloaded " .. gameName .. ".") or ("Couldn't unload " .. gameName .. ": " .. tostring(err))
            Refresh()
        end)

        rows[index] = {
            Entry = entry,
            Button = button,
            Unload = unload,
            Labels = {name, updated},
            Frame = row,
            Time = 0
        }
    end

    -- Sort keys are worked out once per sort (never inside the comparator), so a slow or
    -- failing check can't break the sort halfway.
    local function UpdateTime(entry)
        local t = updates.Games and updates.Games[entry.Id]
        return type(t) == "number" and t or 0
    end

    Resort = function()
        local ok, err = pcall(function()
            local mode = nativeSettings.Sort
            local keyed = {}
            for _, r in ipairs(rows) do
                local isLoaded = false
                local isCurrent = false
                pcall(function() isLoaded = Options.IsLoaded and Options.IsLoaded(r.Entry) == true end)
                pcall(function() isCurrent = Options.IsCurrentGame and Options.IsCurrentGame(r.Entry) == true end)
                table.insert(keyed, {
                    Row = r,
                    Name = tostring(r.Entry.Name or r.Entry.Id):lower(),
                    Time = (r.Time and r.Time > 0) and r.Time or UpdateTime(r.Entry),
                    Loaded = isLoaded and 1 or 0,
                    Current = isCurrent and 1 or 0,
                })
            end
            table.sort(keyed, function(a, b)
                if mode == "ZA" then
                    if a.Name ~= b.Name then return a.Name > b.Name end
                elseif mode == "Newest" then
                    if a.Time ~= b.Time then return a.Time > b.Time end
                elseif mode == "Oldest" then
                    if a.Time ~= b.Time then return a.Time < b.Time end
                elseif mode == "Loaded" then
                    if a.Loaded ~= b.Loaded then return a.Loaded > b.Loaded end
                elseif mode == "ThisGame" then
                    if a.Current ~= b.Current then return a.Current > b.Current end
                end
                if a.Name ~= b.Name then return a.Name < b.Name end
                return tostring(a.Row.Entry.Id) < tostring(b.Row.Entry.Id)
            end)
            for i, k in ipairs(keyed) do
                if k.Row.Frame and k.Row.Frame.Parent then k.Row.Frame.LayoutOrder = i end
            end
        end)
        if not ok then warn("[Scriptbase] Dawn native sort failed: " .. tostring(err)) end
    end

    Refresh = function()
        if Resort then task.defer(Resort) end
        for _, row in ipairs(rows) do
            if not row.Button:IsDestroyed() then
                local loaded = Options.IsLoaded and Options.IsLoaded(row.Entry)

                row.Button:SetText(loaded and "Reload" or "Load")

                local showUnload = loaded and Options.Unload ~= nil
                pcall(function() row.Unload:GetInstance().Visible = showUnload end)
                local textWidth = showUnload and (BUTTON_WIDTH * 2 + 20) or (BUTTON_WIDTH + 12)
                for _, label in ipairs(row.Labels) do
                    label.Size = UDim2.new(1, -textWidth, 0, label.Size.Y.Offset)
                end
            end
        end
    end

    Refresh()
    Resort()

    -- Keep the "x ago" parts current (every second, since it goes down to seconds).
    RefreshTimes = function()
        for _, t in ipairs(timeLabels) do
            local dt = t.Get()
            if dt and t.Label.Parent then
                local text = UpdatedText(dt)
                t.Label.Text = t.Prefix and (t.Prefix .. text:gsub("^L", "l")) or text
            end
        end
    end

    task.spawn(function()
        while frame.Parent do
            task.wait(1)
            RefreshTimes()
        end
    end)

    return {
        Refresh = Refresh
    }
end
