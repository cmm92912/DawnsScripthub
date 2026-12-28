-- Dawn's Scriptbase
-- Universal/tools.lua
-- Universal > Debug: game dumps and recordings, in any game.
--
--   Dump     saves the game's structure to Dawn's Scripthub/Dumps/ (players, keyword
--            matches with full paths, remotes, workspace / ReplicatedStorage / your GUI)
--   Record   saves everything that happens for a few seconds (remotes in and out,
--            value + attribute changes, objects added/removed, your character's state)
--
-- Settings (label, extra keywords, lengths) are saved per game. Game tabs can add
-- their own extras with Dawn.Tools.AddProfile (FTF adds its map objects and stats).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BASE_KEYWORDS = {
    "Remote", "Event", "Round", "Map", "Timer", "Status", "Team", "Spawn", "Stat",
    "Data", "Value", "Coin", "Cash", "Money", "Gem", "Level", "Xp", "Health",
    "Ability", "Skill", "Cooldown", "Tool", "Weapon", "Door", "Key", "Quest", "Shop",
    "Minigame", "Action", "Progress"
}

local function Split(text)
    local list = {}

    for item in tostring(text or ""):gmatch("[^,]+") do
        item = item:gsub("^%s+", ""):gsub("%s+$", "")

        if item ~= "" then
            table.insert(list, item)
        end
    end

    return list
end

local function AddUnique(list, seen, items)
    for _, item in ipairs(items or {}) do
        if not seen[item] then
            seen[item] = true
            table.insert(list, item)
        end
    end
end

return function(Dawn, page)
    local GUI = Dawn.GUI
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("Tools")

    if type(settings.Label) ~= "string" then settings.Label = "" end
    if type(settings.Keywords) ~= "string" then settings.Keywords = "" end
    if type(settings.RecordLength) ~= "number" then settings.RecordLength = 3 end
    if type(settings.RecordCountdown) ~= "number" then settings.RecordCountdown = 1 end
    if settings.WatchWorkspace == nil then settings.WatchWorkspace = false end
    if settings.OutgoingMode ~= "Off" and settings.OutgoingMode ~= "Safe" and settings.OutgoingMode ~= "Full" then
        settings.OutgoingMode = "Safe"
    end

    local function Save()
        Dawn.GameConfig.Save()
    end

    -- Profiles: extras from game tabs ---------------------------------------------

    local profiles = {}
    local api = {}

    -- profile: {Name, Keywords = {...}, NeverCollapse = {...},
    --           ValueRoots = function() return {...} end, AddRemoveRoots = function() ... end}
    -- Returns a function that removes it (game tabs give it to tab:Add).
    function api.AddProfile(profile)
        table.insert(profiles, profile)

        return function()
            local index = table.find(profiles, profile)

            if index then
                table.remove(profiles, index)
            end
        end
    end

    local function Collect(field, base)
        local list, seen = {}, {}

        AddUnique(list, seen, base)

        for _, profile in ipairs(profiles) do
            local value = profile[field]

            if type(value) == "function" then
                local ok, result = pcall(value)

                value = ok and result or nil
            end

            if type(value) == "table" then
                for _, item in pairs(value) do
                    if item ~= nil and not seen[item] then
                        seen[item] = true
                        table.insert(list, item)
                    end
                end
            end
        end

        return list
    end

    -- The built-in keywords plus the ones typed in for this game.
    local function BaseKeywords()
        local list, seen = {}, {}

        AddUnique(list, seen, BASE_KEYWORDS)
        AddUnique(list, seen, Split(settings.Keywords))

        return list
    end

    -- The game's real name (cached), cleaned up so it's safe in a file name.
    local gameName
    local function GameName()
        if gameName == nil then
            local ok, info = pcall(function()
                return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
            end)
            local name = ok and info and info.Name or ""
            -- plain ASCII only: emoji and other symbols turn into "?" in Windows file names
            name = name:gsub("[^%w%s%-_'%.,!&%(%)]", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
            gameName = name:sub(1, 40)
        end
        return gameName
    end

    local function Label()
        local label = settings.Label

        if label == "" then
            label = "Dump"
        end

        for _, profile in ipairs(profiles) do
            if profile.Name then
                return profile.Name .. " " .. label
            end
        end

        local name = GameName()
        if name ~= "" then
            return name .. " " .. label
        end

        return label
    end

    -- Page -------------------------------------------------------------------------

    local list = ui.ScrollPage(page, "ToolsList")

    local generalSection = ui.Section(list, "General", 1, "Tools.General", true)
    local dumpSection = ui.Section(list, "Dump game info", 2, "Tools.Dump", true)
    local recordSection = ui.Section(list, "Record", 3, "Tools.Record", true)

    ui.Label(generalSection, "Place ID " .. tostring(game.PlaceId) .. "   ·   Game ID " .. tostring(game.GameId),
        1, {Faded = true})

    local function TextSetting(parent, key, placeholder, order)
        local field = GUI.CreateWidget("TextField", parent, {
            Name = key,
            Text = settings[key],
            Placeholder = placeholder,
            MaxLength = 200,
            Size = UDim2.new(1, 0, 0, 34),
            LayoutOrder = order
        })

        field.OnChanged:Connect(function(text)
            settings[key] = tostring(text or "")
            Save()
        end)

        return field
    end

    ui.Label(generalSection, "Label (added to file names, e.g. lobby, in round, as killer)", 2, {Faded = true})
    TextSetting(generalSection, "Label", "Label", 3)

    ui.Label(generalSection, "Extra keywords to search for (comma separated, saved for this game)", 4, {Faded = true})
    TextSetting(generalSection, "Keywords", "e.g. Generator, Flashlight, Stamina", 5)

    local profileLabel = ui.Label(generalSection, "", 6, {Faded = true, Height = 34})

    -- Dump

    ui.Label(dumpSection, "Saves the game's structure to Dawn's Scripthub/Dumps/. Repeated objects are "
        .. "collapsed after 3 (except ones a game tab marks as important).", 1, {Faded = true, Height = 34})

    local dumpStatus = ui.Label(dumpSection, "", 10, {Faded = true, Height = 34})
    local busy = false

    local function Deliver(statusLabel, path, count, text, unit)
        if path then
            statusLabel.Text = "Saved " .. count .. " " .. unit .. " to " .. path
        elseif type(setclipboard) == "function" then
            setclipboard(text)
            statusLabel.Text = "Your executor can't save files, so it was copied to your clipboard (" .. count .. " " .. unit .. ")."
        else
            statusLabel.Text = "Your executor can't save files or copy to the clipboard."
        end
    end

    local dumpButton = ui.Button(dumpSection, "Dump", 2, function()
        if busy then
            return
        end

        busy = true
        dumpStatus.Text = "Dumping... this can take a few seconds."

        local ok, err = pcall(function()
            local Dumper = Dawn.Fetch("Universal/dumper.lua")
            local path, count, text = Dumper(Dawn, {
                Label = Label(),
                Keywords = Collect("Keywords", BaseKeywords()),
                NeverCollapse = Collect("NeverCollapse", {})
            })

            Deliver(dumpStatus, path, count, text, "lines")
        end)

        busy = false

        if not ok then
            dumpStatus.Text = "Dump failed: " .. tostring(err)
        end
    end, 180)

    dumpButton:GetInstance().Name = "Dump"

    -- Record

    ui.Label(recordSection, "Records everything that happens (remotes in and out, value changes, objects "
        .. "added/removed, your character's state) and saves it to Dawn's Scripthub/Dumps/.",
        1, {Faded = true, Height = 48})

    ui.Slider(recordSection, "Length", settings, "RecordLength", 2,
        {Min = 1, Max = 30, Step = 0.5, TypeMax = 120, Suffix = "s"}, Save)
    ui.Slider(recordSection, "Countdown before recording", settings, "RecordCountdown", 3,
        {Min = 0, Max = 10, Step = 0.5, TypeMax = 60, Suffix = "s"}, Save)
    ui.Toggle(recordSection, "Also watch values in the whole workspace (can be slow in big games)",
        settings, "WatchWorkspace", 4, Save)
    ui.Choice(recordSection, "Outgoing remotes", settings, "OutgoingMode", 6, {"Safe", "Full", "Off"}, Save)
    ui.Label(recordSection, "Safe: only remotes are touched, everything else passes straight through (for games "
        .. "that bait hooks with fake calls like workspace:FireServer()). Off: no hook at all, for games that "
        .. "still kick; use 'Save client code' to see what they send instead.", 7, {Faded = true, Height = 58})

    local recordStatus = ui.Label(recordSection, "", 10, {Faded = true, Height = 34})

    local recordButton = ui.Button(recordSection, "Record", 5, function()
        if busy then
            return
        end

        busy = true

        local ok, err = pcall(function()
            local countdown = settings.RecordCountdown

            while countdown > 0 do
                recordStatus.Text = "Starting in " .. string.format("%.1f", countdown) .. "s..."

                local step = math.min(countdown, 0.25)

                task.wait(step)
                countdown = countdown - step
            end

            -- Every player (leaderstats, stats folders...) and ReplicatedStorage, plus
            -- whatever game tabs add.
            local valueRoots = {ReplicatedStorage}

            for _, player in ipairs(Players:GetPlayers()) do
                table.insert(valueRoots, player)
            end

            if settings.WatchWorkspace then
                table.insert(valueRoots, Workspace)
            end

            local Recorder = Dawn.Fetch("Universal/recorder.lua")
            local path, count, text, hooked = Recorder(Dawn, {
                Label = Label(),
                Duration = settings.RecordLength,
                ValueRoots = Collect("ValueRoots", valueRoots),
                AddRemoveRoots = Collect("AddRemoveRoots", {Workspace}),
                Outgoing = settings.OutgoingMode,
                OnStatus = function(message)
                    recordStatus.Text = message
                end
            })

            Deliver(recordStatus, path, count, text, "events")

            if not hooked and settings.OutgoingMode ~= "Off" then
                recordStatus.Text = recordStatus.Text .. " (outgoing remotes weren't recorded: your executor can't hook)"
            end
        end)

        busy = false

        if not ok then
            recordStatus.Text = "Recording failed: " .. tostring(err)
        end
    end, 180)

    recordButton:GetInstance().Name = "Record"

    -- Scripts the roots below don't reach: ones parented to nil (anti-cheats like to hide there)
    -- and any other running script or loaded module. Roblox's own (CoreGui) are left out.
    local function ExtraScripts()
        local list, seenHere = {}, {}
        local function consider(s)
            if typeof(s) ~= "Instance" or seenHere[s] then return end
            if not (s:IsA("LocalScript") or s:IsA("ModuleScript")) then return end
            local okCore, isCore = pcall(function()
                return s:IsDescendantOf(game:GetService("CoreGui")) or s:IsDescendantOf(game:GetService("CorePackages"))
            end)
            if okCore and isCore then return end
            seenHere[s] = true
            table.insert(list, s)
        end
        if type(getnilinstances) == "function" then
            for _, inst in ipairs(getnilinstances()) do
                consider(inst)
                pcall(function() for _, d in ipairs(inst:GetDescendants()) do consider(d) end end)
            end
        end
        for _, fn in ipairs({getrunningscripts, getloadedmodules, getscripts}) do
            if type(fn) == "function" then
                local ok, scripts = pcall(fn)
                if ok and type(scripts) == "table" then for _, sc in ipairs(scripts) do consider(sc) end end
            end
        end
        return list
    end

    -- Client code: decompiles every script the client can see, so remotes, checks and
    -- anti-cheats can be read without hooking anything.
    local codeStatus = ui.Label(recordSection, "", 12, {Faded = true, Height = 34})
    ui.Button(recordSection, "Save client code (all local scripts + modules)", 11, function()
        if busy then return end
        if type(decompile) ~= "function" then
            codeStatus.Text = "Your executor has no decompile."
            return
        end
        busy = true
        task.spawn(function()
            local out, seen, count = {}, {}, 0
            local skip = {PlayerModule = true, RbxCharacterSounds = true, PlayerScriptsLoader = true,
                ChatScript = true, BubbleChat = true, Animate = true}
            local function add(root)
                if not root then return end
                for _, s in ipairs(root:GetDescendants()) do
                    if (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then
                        local top = s
                        local skipped = false
                        while top and top ~= root do
                            if skip[top.Name] then skipped = true break end
                            top = top.Parent
                        end
                        if not skipped then
                            seen[s] = true
                            local ok, src = pcall(decompile, s)
                            out[#out + 1] = ("-- ==== %s [%s] ====\n%s\n"):format(s:GetFullName(), s.ClassName,
                                ok and src or ("-- failed: " .. tostring(src)))
                            count = count + 1
                            if count % 10 == 0 then
                                codeStatus.Text = "Decompiling... " .. count
                                task.wait()
                            end
                        end
                    end
                end
            end
            local lp = Players.LocalPlayer
            add(lp:FindFirstChild("PlayerScripts"))
            add(lp:FindFirstChildOfClass("PlayerGui"))
            add(lp:FindFirstChildOfClass("Backpack"))
            add(lp:FindFirstChildOfClass("StarterGear"))
            add(lp.Character)
            add(ReplicatedStorage)
            add(game:GetService("ReplicatedFirst"))
            for _, sc in ipairs(ExtraScripts()) do
                if not seen[sc] then
                    seen[sc] = true
                    local ok, src = pcall(decompile, sc)
                    out[#out + 1] = ("-- ==== %s [%s] (nil / hidden) ====\n%s\n"):format(sc:GetFullName(), sc.ClassName,
                        ok and src or ("-- failed: " .. tostring(src)))
                    count = count + 1
                    if count % 10 == 0 then task.wait() end
                end
            end
            local path = Dawn.Storage.WriteText("Dumps/" .. Label():gsub("Dump$", "") .. " Client Code "
                .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt", table.concat(out, "\n"))
            codeStatus.Text = "Saved " .. count .. " scripts to " .. tostring(path)
            busy = false
        end)
    end, 280)

    -- Shows which game tabs are adding extras.
    function api.Refresh()
        local names = {}

        for _, profile in ipairs(profiles) do
            table.insert(names, tostring(profile.Name or "a game tab"))
        end

        profileLabel.Text = #names > 0
            and ("Extras from: " .. table.concat(names, ", ") .. " (their keywords, important objects and stats are included)")
            or "No game tab is adding extras right now."
    end

    local addProfile = api.AddProfile

    function api.AddProfile(profile)
        local remove = addProfile(profile)

        api.Refresh()

        return function()
            remove()
            api.Refresh()
        end
    end

    api.Refresh()

    -- For Dump All (debugtools.lua): the same outputs as the buttons, returned as text, not saved.
    function api.DumpText()
        local Dumper = Dawn.Fetch("Universal/dumper.lua")
        local _, _, text = Dumper(Dawn, {
            Label = Label(),
            Keywords = Collect("Keywords", BaseKeywords()),
            NeverCollapse = Collect("NeverCollapse", {}),
            NoSave = true
        })
        return text
    end

    function api.RecordText(onStatus)
        local valueRoots = {ReplicatedStorage}
        for _, player in ipairs(Players:GetPlayers()) do table.insert(valueRoots, player) end
        if settings.WatchWorkspace then table.insert(valueRoots, Workspace) end
        local Recorder = Dawn.Fetch("Universal/recorder.lua")
        local _, _, text = Recorder(Dawn, {
            Label = Label(),
            Duration = settings.RecordLength,
            ValueRoots = Collect("ValueRoots", valueRoots),
            AddRemoveRoots = Collect("AddRemoveRoots", {Workspace}),
            Outgoing = settings.OutgoingMode,
            OnStatus = onStatus,
            NoSave = true
        })
        return text
    end

    function api.ClientCodeText(onStatus)
        if type(decompile) ~= "function" then return "(your executor has no decompile)" end
        local out, seen, count = {}, {}, 0
        local skip = {PlayerModule = true, RbxCharacterSounds = true, PlayerScriptsLoader = true,
            ChatScript = true, BubbleChat = true, Animate = true}
        local function add(root)
            if not root then return end
            for _, s in ipairs(root:GetDescendants()) do
                if (s:IsA("LocalScript") or s:IsA("ModuleScript")) and not seen[s] then
                    local top, skipped = s, false
                    while top and top ~= root do
                        if skip[top.Name] then skipped = true break end
                        top = top.Parent
                    end
                    if not skipped then
                        seen[s] = true
                        local ok, src = pcall(decompile, s)
                        out[#out + 1] = ("-- ==== %s [%s] ====\n%s\n"):format(s:GetFullName(), s.ClassName,
                            ok and src or ("-- failed: " .. tostring(src)))
                        count = count + 1
                        if count % 10 == 0 then
                            if onStatus then onStatus("Decompiling... " .. count) end
                            task.wait()
                        end
                    end
                end
            end
        end
        local lp = Players.LocalPlayer
        add(lp:FindFirstChild("PlayerScripts"))
        add(lp:FindFirstChildOfClass("PlayerGui"))
        add(lp:FindFirstChildOfClass("Backpack"))
        add(lp:FindFirstChildOfClass("StarterGear"))
        add(lp.Character)
        add(ReplicatedStorage)
        add(game:GetService("ReplicatedFirst"))
        for _, sc in ipairs(ExtraScripts()) do
            if not seen[sc] then
                seen[sc] = true
                local ok, src = pcall(decompile, sc)
                out[#out + 1] = ("-- ==== %s [%s] (nil / hidden) ====\n%s\n"):format(sc:GetFullName(), sc.ClassName,
                    ok and src or ("-- failed: " .. tostring(src)))
                count = count + 1
                if count % 10 == 0 then task.wait() end
            end
        end
        return table.concat(out, "\n"), count
    end

    api.List = list
    api.GameName = GameName

    return api
end
