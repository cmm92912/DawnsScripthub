-- Dawn's Scriptbase
-- Universal/storage.lua
-- Saves to the executor's workspace folder:
--
--   Dawn's Scripthub/
--       Settings.json      opacity, keybinds, module modes, ESP settings
--       Games/<GameId>.json   per-game settings (ESP team colors)
--       Logs/              debug logs saved from Settings > Console
--       Saves/             for the save system (later)
--
-- If the executor has no file functions, everything still works; it just
-- doesn't remember anything between sessions.

local HttpService = game:GetService("HttpService")

local ROOT = "Dawn's Scripthub"

return function()
    local supported = type(writefile) == "function"
        and type(readfile) == "function"
        and type(isfile) == "function"

    local function EnsureFolder(path)
        if type(makefolder) ~= "function" then
            return
        end

        local current = ""

        for part in path:gmatch("[^/]+") do
            current = current == "" and part or (current .. "/" .. part)

            if type(isfolder) ~= "function" or not isfolder(current) then
                pcall(makefolder, current)
            end
        end
    end

    local api = {
        Root = ROOT,
        Supported = supported
    }

    -- name is relative to the Dawn's Scripthub folder, e.g. "Settings.json".
    function api.Read(name)
        if not supported then
            return nil
        end

        local path = ROOT .. "/" .. name

        local ok, data = pcall(function()
            if not isfile(path) then
                return nil
            end

            return HttpService:JSONDecode(readfile(path))
        end)

        if not ok then
            warn("[Scriptbase] Couldn't read " .. path .. ": " .. tostring(data))
            return nil
        end

        return data
    end

    function api.Write(name, data)
        if not supported then
            return false
        end

        local path = ROOT .. "/" .. name

        local ok, err = pcall(function()
            EnsureFolder(path:match("^(.*)/[^/]*$") or ROOT)
            writefile(path, HttpService:JSONEncode(data))
        end)

        if not ok then
            warn("[Scriptbase] Couldn't write " .. path .. ": " .. tostring(err))
        end

        return ok
    end

    -- Plain text (log files). Returns the full path, or nil if it couldn't write.
    function api.WriteText(name, text)
        if not supported then
            return nil
        end

        local path = ROOT .. "/" .. name

        local ok, err = pcall(function()
            EnsureFolder(path:match("^(.*)/[^/]*$") or ROOT)
            writefile(path, text)
        end)

        if not ok then
            warn("[Scriptbase] Couldn't write " .. path .. ": " .. tostring(err))
            return nil
        end

        return path
    end

    -- Keybinds hold EnumItems, which JSON can't store; these convert them.
    function api.EncodeBinding(binding)
        if not binding then
            return false
        end

        return {
            Key = binding.Key.Name,
            Type = binding.Key.EnumType == Enum.KeyCode and "KeyCode" or "UserInputType",
            Control = binding.Control == true,
            Shift = binding.Shift == true,
            Alt = binding.Alt == true
        }
    end

    function api.DecodeBinding(data)
        if data == false then
            return false
        end

        if type(data) ~= "table" or type(data.Key) ~= "string" then
            return nil
        end

        local ok, key = pcall(function()
            return Enum[data.Type == "UserInputType" and "UserInputType" or "KeyCode"][data.Key]
        end)

        if not ok or typeof(key) ~= "EnumItem" then
            return nil
        end

        return {
            Key = key,
            Control = data.Control == true,
            Shift = data.Shift == true,
            Alt = data.Alt == true
        }
    end

    if supported then
        EnsureFolder(ROOT .. "/Saves")
    end

    return api
end
