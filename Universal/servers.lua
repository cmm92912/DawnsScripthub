-- Dawn's Scriptbase
-- Universal/servers.lua
-- Universal > Main > Servers: rejoin, server hop, new server, blacklist.
--
--   Rejoin       back into this same server
--   Server hop   a random other server (never this one or a blacklisted one)
--   New server   a server you've never been in before (emptiest first)
--   Blacklist    servers you can't join again (this game only, saved)
--
-- Filters: min / max players and max ping. (Roblox's server list has no uptime.)
--
-- Every server you load into is remembered (last 500, this game only) so
-- "New server" can skip them.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer

local MAX_HISTORY = 500
local MAX_PAGES = 5

return function(Dawn, parent, order)
    local ui = Dawn.UI
    local log = Dawn.Log

    local settings = Dawn.GameConfig.Section("Servers")

    if type(settings.Blacklist) ~= "table" then settings.Blacklist = {} end
    if type(settings.Visited) ~= "table" then settings.Visited = {} end
    if settings.AutoBlacklist == nil then settings.AutoBlacklist = false end
    if type(settings.MinPlayers) ~= "number" then settings.MinPlayers = 0 end
    if type(settings.MaxPlayers) ~= "number" then settings.MaxPlayers = 100 end
    if type(settings.MaxPing) ~= "number" then settings.MaxPing = 0 end

    local placeId = game.PlaceId
    local jobId = game.JobId

    local function Save()
        Dawn.GameConfig.Save()
    end

    local function IsBlacklisted(id)
        return table.find(settings.Blacklist, id) ~= nil
    end

    local function Blacklist(id)
        if id ~= "" and not IsBlacklisted(id) then
            table.insert(settings.Blacklist, id)
            Save()
        end
    end

    -- Remember this server.
    if jobId ~= "" and not table.find(settings.Visited, jobId) then
        table.insert(settings.Visited, jobId)

        while #settings.Visited > MAX_HISTORY do
            table.remove(settings.Visited, 1)
        end

        Save()
    end

    local busy = false
    local statusLabel

    local function Status(text)
        if statusLabel then
            statusLabel.Text = text
        end
    end

    -- Lists public servers (a few pages). Emptiest first when ascending.
    local function GetServers(ascending)
        local servers = {}
        local cursor = nil

        for _ = 1, MAX_PAGES do
            local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&limit=100%s")
                :format(placeId, ascending and "Asc" or "Desc", cursor and ("&cursor=" .. cursor) or "")

            local ok, result = pcall(function()
                return HttpService:JSONDecode(game:HttpGet(url))
            end)

            if not ok or type(result) ~= "table" or type(result.data) ~= "table" then
                if #servers == 0 then
                    return nil, "couldn't get the server list (" .. tostring(ok and "bad reply" or result) .. ")"
                end

                break
            end

            for _, server in ipairs(result.data) do
                table.insert(servers, server)
            end

            cursor = result.nextPageCursor

            if not cursor then
                break
            end
        end

        return servers
    end

    -- Filters (player count, ping) from the sliders. MaxPing 0 = any.
    local function PassesFilters(server)
        local playing = tonumber(server.playing) or 0
        local ping = tonumber(server.ping)

        if playing < settings.MinPlayers or playing > settings.MaxPlayers then
            return false
        end

        if settings.MaxPing > 0 and ping and ping > settings.MaxPing then
            return false
        end

        return true
    end

    local function Usable(server, skipVisited)
        return type(server.id) == "string"
            and PassesFilters(server)
            and server.id ~= jobId
            and not IsBlacklisted(server.id)
            and not (skipVisited and table.find(settings.Visited, server.id))
            and (tonumber(server.playing) or 0) < (tonumber(server.maxPlayers) or 0)
    end

    local function Leaving()
        if settings.AutoBlacklist then
            Blacklist(jobId)
        end
    end

    -- Tries each candidate in turn until a teleport starts.
    local function TeleportToOne(candidates, what)
        local failed = false

        local connection = TeleportService.TeleportInitFailed:Connect(function(player, _, message)
            if player == LocalPlayer then
                failed = true
                log("Warning", what .. ": teleport failed (" .. tostring(message) .. "), trying another")
            end
        end)

        for index, server in ipairs(candidates) do
            if index > 5 then
                break
            end

            failed = false
            Status(what .. ": joining a server with " .. tostring(server.playing) .. "/" .. tostring(server.maxPlayers) .. " players...")
            Leaving()

            pcall(function()
                TeleportService:TeleportToPlaceInstance(placeId, server.id, LocalPlayer)
            end)

            -- Still here after a while and no failure means it's loading; leave it.
            local waited = 0

            while waited < 8 and not failed do
                waited = waited + task.wait(0.25)
            end

            if not failed then
                connection:Disconnect()
                return true
            end
        end

        connection:Disconnect()
        return false
    end

    local function Run(what, fn)
        if busy then
            log("Warning", "Already joining a server, wait a sec")
            return
        end

        busy = true

        task.spawn(function()
            local ok, err = pcall(fn)

            if not ok then
                log("Error", what .. " failed: " .. tostring(err))
                Status(what .. " failed")
            end

            busy = false
        end)
    end

    local function Rejoin()
        Run("Rejoin", function()
            if IsBlacklisted(jobId) then
                log("Warning", "Rejoin: this server is blacklisted")
                Status("This server is blacklisted, can't rejoin it")
                return
            end

            Status("Rejoining...")
            log("Event", "Rejoining this server")

            if #Players:GetPlayers() <= 1 then
                -- Alone: the server closes when you leave, so just join the game.
                TeleportService:Teleport(placeId, LocalPlayer)
            else
                TeleportService:TeleportToPlaceInstance(placeId, jobId, LocalPlayer)
            end
        end)
    end

    local function Hop()
        Run("Server hop", function()
            Status("Server hop: finding servers...")

            local servers, err = GetServers(false)

            if not servers then
                log("Warning", "Server hop: " .. err)
                Status("Server hop: " .. err)
                return
            end

            local candidates = {}

            for _, server in ipairs(servers) do
                if Usable(server, false) then
                    table.insert(candidates, server)
                end
            end

            -- Random order so you don't always land in the same one.
            for i = #candidates, 2, -1 do
                local j = math.random(1, i)
                candidates[i], candidates[j] = candidates[j], candidates[i]
            end

            if #candidates == 0 then
                log("Warning", "Server hop: no other servers match (check the filters)")
                Status("Server hop: no other servers match (check the filters)")
                return
            end

            log("Event", "Server hopping (" .. #candidates .. " servers to pick from)")

            if not TeleportToOne(candidates, "Server hop") then
                Status("Server hop: every try failed")
            end
        end)
    end

    local function NewServer()
        Run("New server", function()
            Status("New server: finding servers...")

            local servers, err = GetServers(true)

            if not servers then
                log("Warning", "New server: " .. err)
                Status("New server: " .. err)
                return
            end

            local candidates = {}

            for _, server in ipairs(servers) do
                if Usable(server, true) then
                    table.insert(candidates, server)
                end
            end

            table.sort(candidates, function(a, b)
                return (tonumber(a.playing) or 0) < (tonumber(b.playing) or 0)
            end)

            if #candidates == 0 then
                log("Warning", "New server: no new servers match (check the filters)")
                Status("New server: none left you haven't been in")
                return
            end

            log("Event", "Joining a server you've never been in")

            if not TeleportToOne(candidates, "New server") then
                Status("New server: every try failed")
            end
        end)
    end

    -- Page -------------------------------------------------------------------------

    local content = ui.Section(parent, "Servers", order, "Main.Servers", true)
    local index = 0

    local function Next()
        index = index + 1
        return index
    end

    ui.Button(content, "Rejoin", Next(), Rejoin)
    ui.Button(content, "Server hop", Next(), Hop)
    ui.Button(content, "New server (never been in)", Next(), NewServer)

    local blacklistLabel

    local function UpdateCount()
        if blacklistLabel then
            blacklistLabel.Text = ("Blacklisted: %d   ·   Servers visited: %d"):format(#settings.Blacklist, #settings.Visited)
        end
    end

    ui.Button(content, "Blacklist this server", Next(), function()
        if IsBlacklisted(jobId) then
            log("Event", "This server is already blacklisted")
        else
            Blacklist(jobId)
            log("Event", "Blacklisted this server")
        end

        UpdateCount()
    end)

    ui.Label(content, "Filters (for Server hop and New server)", Next(), {Bold = true})
    ui.Slider(content, "Min players", settings, "MinPlayers", Next(), {Min = 0, Max = 100, TypeMax = 1000}, Save)
    ui.Slider(content, "Max players", settings, "MaxPlayers", Next(), {Min = 0, Max = 100, TypeMax = 1000}, Save)
    ui.Slider(content, "Max ping (0 = any)", settings, "MaxPing", Next(), {Min = 0, Max = 500, TypeMax = 5000}, Save)

    ui.Toggle(content, "Auto-blacklist servers I hop out of", settings, "AutoBlacklist", Next(), Save)

    ui.Button(content, "Clear blacklist", Next(), function()
        table.clear(settings.Blacklist)
        Save()
        UpdateCount()
        log("Event", "Server blacklist cleared")
    end)

    blacklistLabel = ui.Label(content, "", Next(), {Faded = true})
    statusLabel = ui.Label(content, "", Next(), {Faded = true})

    UpdateCount()

    return {
        Rejoin = Rejoin,
        Hop = Hop,
        NewServer = NewServer,
        Blacklist = Blacklist,
        IsBlacklisted = IsBlacklisted
    }
end
