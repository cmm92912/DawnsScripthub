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

    local function Ago(dt)
        local secs = math.max(0, DateTime.now().UnixTimestamp - dt.UnixTimestamp)
        local function unit(n, word) n = math.floor(n) return n .. " " .. word .. (n == 1 and "" or "s") .. " ago" end
        if secs < 60 then return "just now" end
        if secs < 3600 then return unit(secs / 60, "minute") end
        if secs < 86400 then return unit(secs / 3600, "hour") end
        return unit(secs / 86400, "day")
    end

    local function UpdatedText(dt)
        if not dt then return "Latest update: unknown" end
        local okFmt, when = pcall(function() return dt:FormatLocalTime("MMM D, h:mm A", "en-us") end)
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
    task.spawn(function()
        overallTime = FetchUpdated(nil)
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
            updatedTime = folder and FetchUpdated(folder)
            if updated.Parent then updated.Text = UpdatedText(updatedTime) end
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
            Labels = {name, updated}
        }
    end

    Refresh = function()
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

    -- Keep the "x minutes ago" parts current.
    task.spawn(function()
        while frame.Parent do
            task.wait(30)
            for _, t in ipairs(timeLabels) do
                local dt = t.Get()
                if dt and t.Label.Parent then
                    local text = UpdatedText(dt)
                    t.Label.Text = t.Prefix and (t.Prefix .. text:gsub("^L", "l")) or text
                end
            end
        end
    end)

    return {
        Refresh = Refresh
    }
end
