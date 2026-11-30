-- Dawn's Scriptbase
-- Universal/autoload.lua
-- Universal > Main > Auto-load.
--
--   Teleports   when a game teleports you (new place, new server, rejoin, server
--               hop), Universal is queued to run again in the next server, and the
--               game's script loads with it (if Dawn has one for that game).
--   Joining     leaving Roblox fully ends the script, so this needs the small
--               autoexec loader (button below) in your executor's autoexec folder.
--               It loads Universal in every game. The game scripts you had loaded
--               come back only if you join the same game again (left FTF with the
--               FTF tab, joined FTF: FTF loads; joined another game: no game script).
--
-- AutoLoad.json (in Dawn's Scripthub) keeps the last game and the switches, so the
-- autoexec loader can read them without loading anything else.

local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer

local FILE = "AutoLoad.json"

local function GetQueue()
    local env = (type(getgenv) == "function" and getgenv()) or {}

    local candidates = {
        env.queue_on_teleport,
        env.queueonteleport,
        type(env.syn) == "table" and env.syn.queue_on_teleport or nil,
        type(env.fluxus) == "table" and env.fluxus.queue_on_teleport or nil
    }

    for _, fn in ipairs(candidates) do
        if type(fn) == "function" then
            return fn
        end
    end

    local ok, fn = pcall(function()
        return queue_on_teleport or queueonteleport
    end)

    return ok and type(fn) == "function" and fn or nil
end

return function(Dawn, parent, order, options)
    local ui = Dawn.UI
    local log = Dawn.Log
    local storage = Dawn.Storage
    local base = options.Base

    local saved = storage.Read(FILE)

    if type(saved) ~= "table" then
        saved = {}
    end

    if saved.Teleport == nil then saved.Teleport = true end
    if saved.Rejoin == nil then saved.Rejoin = true end

    local function Save()
        storage.Write(FILE, saved)
    end

    -- This game is now the "last game", with whichever game scripts are loaded.
    local function Remember()
        saved.LastGameId = game.GameId
        saved.LastPlaceId = game.PlaceId
        saved.LastScripts = Dawn.GetGames()
        Save()
    end

    Remember()
    options.OnGamesChanged(Remember)

    -- Teleports ----------------------------------------------------------------------

    local queue = GetQueue()

    -- The queued loader checks AutoLoad.json when it runs, so turning the switch off
    -- still works after queueing. It writes what happened to AutoLoad status.txt.
    local LOADER = ([[
if not game:IsLoaded() then game.Loaded:Wait() end
local env = (type(getgenv) == "function" and getgenv()) or shared
local function status(text)
    pcall(writefile, "Dawn's Scripthub/AutoLoad status.txt", os.date("%%Y-%%m-%%d %%H:%%M:%%S") .. "  teleport: " .. text)
end
local ok, data = pcall(function()
    return game:GetService("HttpService"):JSONDecode(readfile("Dawn's Scripthub/AutoLoad.json"))
end)
if ok and type(data) == "table" and data.Teleport == false then return status("switched off") end
if env.DawnsUniversal or env.DawnsAutoLoading then return status("Dawn was already running") end
env.DawnsAutoLoading = true
env.DawnsAutoLoadReason = "teleport"
local loaded, err = pcall(function()
    loadstring(game:HttpGet("%sUniversal/main.lua?cb=" .. os.time(), true))()
end)
status(loaded and "loaded" or ("failed: " .. tostring(err)))
]]):format(base)

    -- Queue right away (once per server): game-made teleports don't always fire
    -- OnTeleport on the client, so waiting for it can miss them.
    local env = (type(getgenv) == "function" and getgenv()) or shared

    if queue and not env.DawnsTeleportQueued then
        local ok, err = pcall(queue, LOADER)

        if ok then
            env.DawnsTeleportQueued = true
        else
            log("Warning", "Auto-load: couldn't queue for teleports (" .. tostring(err) .. ")")
        end
    end

    -- Page -------------------------------------------------------------------------

    local content = ui.Section(parent, "Auto-load", order, "Main.AutoLoad", false)
    local index = 0

    local function Next()
        index = index + 1
        return index
    end

    ui.Toggle(content, "Load again after teleports (in-game, rejoin, server hop)", saved, "Teleport", Next(), Save)

    if not queue then
        ui.Label(content, "Your executor can't queue scripts for teleports, so this one won't work.",
            Next(), {Faded = true, Height = 34})
    end

    ui.Toggle(content, "Load when I join any game (needs the autoexec loader)", saved, "Rejoin", Next(), Save)

    local AUTOEXEC = ([[
-- Dawn's Scripthub autoexec loader. Put this in your executor's autoexec folder.
-- Loads Universal in every game; game scripts come back only in the same game.
if not game:IsLoaded() then game.Loaded:Wait() end
local ok, data = pcall(function()
    return game:GetService("HttpService"):JSONDecode(readfile("Dawn's Scripthub/AutoLoad.json"))
end)
if not ok or type(data) ~= "table" then data = {} end
if data.Rejoin == false then return end
local env = (type(getgenv) == "function" and getgenv()) or shared
if env.DawnsUniversal or env.DawnsAutoLoading then return end
env.DawnsAutoLoading = true
env.DawnsAutoLoadReason = "join"
env.DawnsAutoLoadPrevious = data
local loaded, err = pcall(function()
    loadstring(game:HttpGet("%sUniversal/main.lua?cb=" .. os.time(), true))()
end)
pcall(writefile, "Dawn's Scripthub/AutoLoad status.txt", os.date("%%Y-%%m-%%d %%H:%%M:%%S") .. "  autoexec: "
    .. (loaded and "loaded" or ("failed: " .. tostring(err))))
]]):format(base)

    ui.Button(content, "Copy autoexec loader", Next(), function()
        storage.WriteText("autoexec loader.lua", AUTOEXEC)

        if type(setclipboard) == "function" then
            pcall(setclipboard, AUTOEXEC)
            log("Event", "Autoexec loader copied (also saved as Dawn's Scripthub/autoexec loader.lua)")
        else
            log("Event", "Autoexec loader saved as Dawn's Scripthub/autoexec loader.lua")
        end
    end)

    ui.Label(content, "Paste it into a new file in your executor's autoexec folder. Only needed once.",
        Next(), {Faded = true, Height = 34})

    return {
        CanQueue = queue ~= nil
    }
end
