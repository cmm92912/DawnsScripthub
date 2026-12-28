-- Dawn's Scriptbase
-- Universal/logger.lua
-- Records everything for Settings > Console:
--   Menu:   Event, Warning, Error  (the menu's own logs, and anything it warns)
--   Roblox: Output, Warning, Error (everything else in the console)
-- Nothing is ever dropped from the record; the Debug page decides what to show.

local LogService = game:GetService("LogService")

local PREFIX = "[Scriptbase]"

return function(Options)
    Options = Options or {}

    local entries = Options.Entries or {}
    local listeners = {}
    local connection = nil

    -- Lines this logger printed itself, so the console echo isn't recorded twice.
    local echoes = {}

    local api = {
        Entries = entries
    }

    local function Add(source, level, text, timestamp)
        local entry = {
            Time = timestamp or os.time(),
            Source = source,
            Level = level,
            Text = tostring(text)
        }

        table.insert(entries, entry)

        for _, listener in ipairs(listeners) do
            pcall(listener, entry)
        end

        return entry
    end

    local function FromMessageType(messageType)
        if messageType == Enum.MessageType.MessageWarning then
            return "Warning"
        elseif messageType == Enum.MessageType.MessageError then
            return "Error"
        end

        return "Output"
    end

    local function Record(message, messageType, timestamp)
        message = tostring(message)

        if echoes[message] and echoes[message] > 0 then
            echoes[message] = echoes[message] - 1
            return
        end

        local level = FromMessageType(messageType)

        if message:sub(1, #PREFIX) == PREFIX then
            -- Something in the menu warned or printed directly.
            local text = message:sub(#PREFIX + 1):gsub("^%s+", "")

            Add("Menu", level == "Output" and "Event" or level, text, timestamp)
        else
            Add("Roblox", level, message, timestamp)
        end
    end

    -- level: "Event", "Warning" or "Error". Also goes to the console.
    function api.Log(level, text)
        level = level == "Warning" and "Warning" or level == "Error" and "Error" or "Event"
        text = tostring(text)

        Add("Menu", level, text)

        local line = PREFIX .. " " .. text

        echoes[line] = (echoes[line] or 0) + 1

        if level == "Event" then
            print(line)
        else
            warn(line)
        end
    end

    function api.OnEntry(callback)
        table.insert(listeners, callback)
    end

    function api.Clear()
        table.clear(entries)

        for _, listener in ipairs(listeners) do
            pcall(listener, nil)
        end
    end

    function api.Destroy()
        if connection then
            connection:Disconnect()
            connection = nil
        end

        table.clear(listeners)
    end

    -- Fresh start: pull in what's already in the console.
    if not Options.Entries then
        pcall(function()
            for _, item in ipairs(LogService:GetLogHistory()) do
                Record(item.message, item.messageType, item.timestamp)
            end
        end)
    end

    connection = LogService.MessageOut:Connect(function(message, messageType)
        Record(message, messageType)
    end)

    return api
end
