-- Dawn's Scriptbase
-- Universal/dumper.lua
-- Writes a text file describing a game's structure, so game-specific features
-- can be written against the real object names. Saved to
-- "Dawn's Scripthub/Dumps/<label> <date>.txt".
--
-- Usage: local Dump = Dawn.Fetch("Universal/dumper.lua")
--        local path, lines = Dump(Dawn, {Label = "FTF survivor", Keywords = {...}})

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MAX_DEPTH = 6
local SAME_NAME_SHOWN = 3       -- siblings with the same name+class beyond this are summarized
local MAX_MATCHES = 150         -- per keyword
local YIELD_EVERY = 1500

local VALUE_CLASSES = {
    StringValue = true, NumberValue = true, IntValue = true, BoolValue = true,
    ObjectValue = true, Color3Value = true, Vector3Value = true, CFrameValue = true,
    BrickColorValue = true, RayValue = true
}

local REMOTE_CLASSES = {
    RemoteEvent = true, RemoteFunction = true, UnreliableRemoteEvent = true,
    BindableEvent = true, BindableFunction = true
}

return function(Dawn, options)
    options = options or {}

    local lines = {}
    local counter = 0

    local function Yield()
        counter = counter + 1

        if counter % YIELD_EVERY == 0 then
            task.wait()
        end
    end

    local function Add(text)
        table.insert(lines, text)
    end

    -- Returns fallback only if the call errors (false and nil come through as-is).
    local function Safe(callback, fallback)
        local ok, result = pcall(callback)

        if ok then
            return result
        end

        return fallback
    end

    -- Names that are never collapsed, however many there are (e.g. every computer).
    local neverCollapse = {}

    for _, name in ipairs(options.NeverCollapse or {}) do
        neverCollapse[name] = true
    end

    local function Describe(instance)
        local text = instance.Name .. " [" .. instance.ClassName .. "]"

        if VALUE_CLASSES[instance.ClassName] then
            local value = Safe(function() return instance.Value end, "?")

            if typeof(value) == "Instance" then
                value = Safe(function() return value:GetFullName() end, value.Name)
            end

            text = text .. " = " .. tostring(value)
        end

        local attributes = Safe(function() return instance:GetAttributes() end, {}) or {}
        local parts = {}

        for key, value in pairs(attributes) do
            table.insert(parts, key .. "=" .. tostring(value))
        end

        if #parts > 0 then
            table.sort(parts)
            text = text .. "  {" .. table.concat(parts, ", ") .. "}"
        end

        if instance:IsA("BasePart") then
            text = text .. "  color=" .. Safe(function() return instance.Color:ToHex() end, "?")
                .. " transp=" .. tostring(Safe(function() return instance.Transparency end, "?"))
        end

        return text
    end

    -- The menu's own screens (DawnsUniversal, DawnsESP, ...) are left out.
    local function IsOurs(instance)
        if instance:IsA("ScreenGui") and instance.Name:sub(1, 5) == "Dawns" then
            return true
        end

        local screen = instance:FindFirstAncestorWhichIsA("ScreenGui")

        return screen ~= nil and screen.Name:sub(1, 5) == "Dawns"
    end

    -- Tree with repeated siblings collapsed ("Part [Part] x40 more").
    local function Tree(instance, depth, maxDepth)
        Yield()

        Add(string.rep("  ", depth) .. Describe(instance))

        if depth >= maxDepth then
            local count = #Safe(function() return instance:GetChildren() end, {})

            if count > 0 then
                Add(string.rep("  ", depth + 1) .. "... " .. count .. " children not shown")
            end

            return
        end

        local seen = {}

        for _, child in ipairs(Safe(function() return instance:GetChildren() end, {})) do
            if not IsOurs(child) then
                local key = child.Name .. "|" .. child.ClassName

                seen[key] = (seen[key] or 0) + 1

                if seen[key] <= SAME_NAME_SHOWN or neverCollapse[child.Name] then
                    Tree(child, depth + 1, maxDepth)
                end
            end
        end

        for key, count in pairs(seen) do
            if count > SAME_NAME_SHOWN and not neverCollapse[key:match("^(.-)|")] then
                local name = key:match("^(.-)|")
                local class = key:match("|(.*)$")

                Add(string.rep("  ", depth + 1) .. name .. " [" .. class .. "] x" .. (count - SAME_NAME_SHOWN) .. " more")
            end
        end
    end

    local function Section(title)
        Add("")
        Add(string.rep("=", 70))
        Add(title)
        Add(string.rep("=", 70))
    end

    local localPlayer = Players.LocalPlayer

    -- Header

    Add("Dawn's Scripthub game dump")
    Add("Label: " .. tostring(options.Label or "none"))
    do
        local ok, info = pcall(function()
            return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
        end)
        Add("Game: " .. tostring(ok and info and info.Name or "unknown"))
    end

    Add("Date: " .. os.date("%Y-%m-%d %H:%M:%S"))
    Add("PlaceId: " .. tostring(game.PlaceId) .. "   GameId: " .. tostring(game.GameId))
    Add("You: " .. localPlayer.Name .. "  team=" .. tostring(localPlayer.Team and localPlayer.Team.Name))

    -- Players

    Section("PLAYERS (team, attributes, character children)")

    for _, player in ipairs(Players:GetPlayers()) do
        Add(Describe(player) .. "  team=" .. tostring(player.Team and player.Team.Name))

        for _, child in ipairs(player:GetChildren()) do
            -- PlayerGui / PlayerScripts / Backpack get their own sections below.
            if child.ClassName ~= "PlayerGui" and child.ClassName ~= "PlayerScripts" and child.ClassName ~= "Backpack" then
                Tree(child, 1, 3)
            end
        end

        local character = player.Character

        if character then
            Add("  Character: " .. Describe(character))

            for _, child in ipairs(character:GetChildren()) do
                if not child:IsA("BasePart") and not child:IsA("Accessory") then
                    Tree(child, 2, 3)
                end
            end
        end
    end

    -- Keyword search

    local keywords = options.Keywords or {}

    if #keywords > 0 then
        Section("KEYWORD MATCHES (full paths, anywhere in the game)")

        local matches = {}

        for _, keyword in ipairs(keywords) do
            matches[keyword] = {}
        end

        local roots = {Workspace, ReplicatedStorage, localPlayer}

        for _, root in ipairs(roots) do
            for _, instance in ipairs(Safe(function() return root:GetDescendants() end, {})) do
                Yield()

                local name = string.lower(instance.Name)
                local skip = IsOurs(instance)

                for _, keyword in ipairs(skip and {} or keywords) do
                    local list = matches[keyword]

                    if #list < MAX_MATCHES and string.find(name, string.lower(keyword), 1, true) then
                        table.insert(list, Safe(function() return instance:GetFullName() end, instance.Name)
                            .. "  " .. Describe(instance))
                    end
                end
            end
        end

        for _, keyword in ipairs(keywords) do
            Add("")
            Add("-- \"" .. keyword .. "\" (" .. #matches[keyword] .. (#matches[keyword] >= MAX_MATCHES and "+" or "") .. ")")

            for _, line in ipairs(matches[keyword]) do
                Add("  " .. line)
            end
        end
    end

    -- Remotes

    Section("REMOTES (ReplicatedStorage + Workspace)")

    for _, root in ipairs({ReplicatedStorage, Workspace}) do
        for _, instance in ipairs(Safe(function() return root:GetDescendants() end, {})) do
            Yield()

            if REMOTE_CLASSES[instance.ClassName] then
                Add("  " .. Safe(function() return instance:GetFullName() end, instance.Name) .. " [" .. instance.ClassName .. "]")
            end
        end
    end

    -- Trees

    Section("WORKSPACE (depth " .. MAX_DEPTH .. ", repeats collapsed)")

    for _, child in ipairs(Workspace:GetChildren()) do
        if child.ClassName ~= "Terrain" and not Players:GetPlayerFromCharacter(child) then
            Tree(child, 0, MAX_DEPTH)
        end
    end

    Section("REPLICATEDSTORAGE (depth 4)")
    Tree(ReplicatedStorage, 0, 4)

    local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")

    -- Text on screen: what menus show (challenges, quests, shop prices...).
    Section("TEXT ON SCREEN (your PlayerGui, visible text first)")

    if playerGui then
        local TEXT_CLASSES = {TextLabel = true, TextButton = true, TextBox = true}
        local shown, hidden = {}, {}
        local guiPath = Safe(function() return playerGui:GetFullName() end, "PlayerGui")

        -- Visible means it and every GUI above it is shown.
        local function OnScreen(instance)
            local current = instance

            while current and current ~= playerGui do
                if current:IsA("GuiObject") and not current.Visible then
                    return false
                end

                if current:IsA("LayerCollector") and not current.Enabled then
                    return false
                end

                current = current.Parent
            end

            return true
        end

        for _, instance in ipairs(Safe(function() return playerGui:GetDescendants() end, {})) do
            Yield()

            if TEXT_CLASSES[instance.ClassName] and not IsOurs(instance) then
                local text = Safe(function() return instance.ContentText end, nil)
                    or Safe(function() return instance.Text end, "")

                text = tostring(text):gsub("%s+", " ")

                if text ~= "" and text:match("%S") then
                    local path = Safe(function() return instance:GetFullName() end, instance.Name)

                    path = path:sub(#guiPath + 2)

                    local line = "  " .. path .. "  \"" .. text:sub(1, 200) .. "\""

                    if Safe(function() return OnScreen(instance) end, false) then
                        table.insert(shown, line)
                    else
                        table.insert(hidden, line)
                    end
                end
            end
        end

        Add("-- Visible (" .. #shown .. ")")

        for index, line in ipairs(shown) do
            if index > 1500 then
                Add("  ... " .. (#shown - 1500) .. " more")
                break
            end

            Add(line)
        end

        Add("")
        Add("-- Hidden right now (" .. #hidden .. ")")

        for index, line in ipairs(hidden) do
            if index > 1000 then
                Add("  ... " .. (#hidden - 1000) .. " more")
                break
            end

            Add(line)
        end
    end

    Section("YOUR PLAYERGUI (depth 4)")

    if playerGui then
        Tree(playerGui, 0, 4)
    end

    Section("YOUR PLAYERSCRIPTS / BACKPACK (names only, depth 3)")

    for _, name in ipairs({"PlayerScripts", "Backpack"}) do
        local folder = localPlayer:FindFirstChild(name)

        if folder then
            Tree(folder, 0, 3)
        end
    end

    -- Save

    local text = table.concat(lines, "\n")
    local label = tostring(options.Label or "Dump"):gsub("[^%w%s%-_]", "")
    local name = "Dumps/" .. label .. " " .. os.date("%Y-%m-%d %H-%M-%S") .. ".txt"

    local path = (not options.NoSave) and Dawn.Storage.WriteText(name, text) or nil

    if options.NoSave then
    elseif path then
        Dawn.Log("Event", "Game dump saved: " .. path .. " (" .. #lines .. " lines)")
    else
        Dawn.Log("Warning", "Game dump couldn't be saved (your executor may not support writefile)")
    end

    return path, #lines, text
end
