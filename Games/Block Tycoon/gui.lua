-- Dawn's Scriptbase
-- Games/Block Tycoon/gui.lua
--
-- From the client code (PlayerScripts.Modules.PlayerGlobals + the build scripts):
--   Breaking: BreakBlockE:FireServer(1, {PlayerGlobals.SelectedItem, blockPos}), blockPos =
--     roundTo3 of the block's position, on your current plot (workspace.Plots[CurrentPlot].Blocks).
--     The client waits Items[tool].mineSpeed between hits and subtracts mineDamage.
--   Placing: PlaceBlockE:FireServer(1, {itemName, pos, SelectedItem (your inventory item), rotation[, extra]}).
--     Name and the item object are both sent, so the server can check you own what you place.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

return function(tab)
    local Dawn = tab.Dawn
    local GUI = tab.GUI
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("BlockTycoon")
    local function Save() Dawn.GameConfig.Save() end
    ui.Defaults(settings, {Nuke = false, NukeRange = 15, NukeRate = 20, FastMine = false, PlaceAs = false, PlaceAsName = ""})

    local page = tab:AddTop("Main", "Main")
    local list = ui.ScrollPage(page, "BlockTycoonMain")
    local function log(kind, msg) pcall(Dawn.Log, kind, "[Block Tycoon] " .. msg) end
    local alive = true
    tab:Add(function() alive = false end)

    -- The game's PlayerGlobals table (found in memory; require() would give a fresh copy).
    local G, lastFind = nil, -10
    local function Globals()
        if G then return G end
        if os.clock() - lastFind < 3 or type(getgc) ~= "function" then return nil end
        lastFind = os.clock()
        for _, v in ipairs(getgc(true)) do
            if type(v) == "table" and rawget(v, "PlotCenters") and rawget(v, "StatTypes") and rawget(v, "Roots") then
                G = v
                log("Event", "Found the game's PlayerGlobals")
                break
            end
        end
        return G
    end

    local function BreakRemote() return ReplicatedStorage:FindFirstChild("BreakBlockE") end

    local function PlotBlocks()
        local plotId = LocalPlayer:FindFirstChild("CurrentPlot")
        local plots = Workspace:FindFirstChild("Plots")
        local plot = plotId and plots and plots:FindFirstChild(tostring(plotId.Value))
        return plot and plot:FindFirstChild("Blocks")
    end

    local function BlockPos(b)
        local p = b:IsA("Model") and (b.PrimaryPart or b:FindFirstChildWhichIsA("BasePart")) or b
        return p and p:IsA("BasePart") and p.Position
    end

    -- Speed nuker ------------------------------------------------------------------------
    local recent = {} -- [block] = os.clock() it was hit

    local nukeStatus
    task.spawn(function()
        local acc = 0
        while alive do
            local dt = RunService.Heartbeat:Wait()
            if settings.Nuke then
                acc = acc + dt
                local per = 1 / math.max(1, settings.NukeRate)
                local g, remote, blocks = Globals(), BreakRemote(), PlotBlocks()
                local char = LocalPlayer.Character
                local root = char and char:FindFirstChild("HumanoidRootPart")
                if not (g and remote and blocks and root) then
                    if nukeStatus then nukeStatus.Text = "Waiting: " .. (not g and "game data" or not blocks and "your plot" or "character") end
                elseif not g.SelectedItem then
                    if nukeStatus then nukeStatus.Text = "Hold your pickaxe." end
                elseif acc >= per then
                    -- Pick the closest blocks in range not hit in the last second.
                    local cand = {}
                    for _, b in ipairs(blocks:GetChildren()) do
                        local pos = BlockPos(b)
                        if pos then
                            local d = (pos - root.Position).Magnitude
                            if d <= settings.NukeRange and (not recent[b] or os.clock() - recent[b] > 1) then
                                table.insert(cand, {b, pos, d})
                            end
                        end
                    end
                    table.sort(cand, function(a, c) return a[3] < c[3] end)
                    local n = math.min(#cand, math.floor(acc / per))
                    acc = acc - n * per
                    if #cand == 0 then acc = 0 end
                    for i = 1, n do
                        local b, pos = cand[i][1], cand[i][2]
                        recent[b] = os.clock()
                        local at = type(g.roundTo3) == "function" and g.roundTo3(pos) or pos
                        remote:FireServer(1, {g.SelectedItem, at})
                    end
                    if nukeStatus then nukeStatus.Text = string.format("Nuking: %d blocks in range", #cand) end
                end
            end
        end
    end)

    -- Fast mining: the game's own hold-to-mine loop, with no wait and full damage per hit.
    local saved = {}
    task.spawn(function()
        while alive do
            task.wait(0.5)
            local g = Globals()
            local item = g and g.SelectedItem
            local data = item and g.Items and g.Items[item.Name]
            if data then
                if settings.FastMine then
                    if not saved[data] then saved[data] = {data.mineSpeed, data.mineDamage} end
                    data.mineSpeed = 0.1
                    data.mineDamage = 100
                elseif saved[data] then
                    data.mineSpeed, data.mineDamage = saved[data][1], saved[data][2]
                    saved[data] = nil
                end
            end
        end
    end)
    tab:Add(function()
        for data, v in pairs(saved) do data.mineSpeed, data.mineDamage = v[1], v[2] end
    end)

    -- Place as (test) ------------------------------------------------------------------------
    -- Swaps the block name in your place message for another item's name, keeping the item
    -- you actually hold. If the server checks the item object, it will refuse.
    if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local placeRemote = ReplicatedStorage:FindFirstChild("PlaceBlockE")
        local old
        local function handler(self, ...)
            if alive and self == placeRemote and settings.PlaceAs and settings.PlaceAsName ~= ""
                and getnamecallmethod() == "FireServer" and not (type(checkcaller) == "function" and checkcaller()) then
                local mode, data = ...
                if mode == 1 and type(data) == "table" and type(data[1]) == "string" then
                    data[1] = settings.PlaceAsName
                end
            end
            return old(self, ...)
        end
        old = hookmetamethod(game, "__namecall", type(newcclosure) == "function" and newcclosure(handler) or handler)
    end

    -- UI --------------------------------------------------------------------------------------
    local mine = ui.Section(list, "Mining", 1, "BlockTycoon.Mining", true)
    ui.Toggle(mine, "Speed nuker (breaks every block around you)", settings, "Nuke", 1, Save)
    ui.Slider(mine, "Nuker range (studs)", settings, "NukeRange", 2, {Min = 3, Max = 30}, Save)
    ui.Slider(mine, "Blocks per second", settings, "NukeRate", 3, {Min = 1, Max = 100}, Save)
    nukeStatus = ui.Label(mine, "Hold your pickaxe, then turn it on. Works on the plot you're standing in.", 4, {Faded = true, Height = 30})
    ui.Toggle(mine, "Fast mining (hold click: no delay, full damage per hit)", settings, "FastMine", 5, Save)
    ui.Label(mine, "The game's normal reach is 30 studs; past that the server may ignore breaks. If blocks "
        .. "come back, lower the rate: the server likely limits how fast you can break.", 6, {Faded = true, Height = 44})

    local place = ui.Section(list, "Place as (test)", 2, "BlockTycoon.Place", true)
    ui.Toggle(place, "Place blocks as another item", settings, "PlaceAs", 1, Save)
    local field = GUI.CreateWidget("TextField", place, {
        Name = "PlaceAsName", Text = settings.PlaceAsName, Placeholder = "Exact item name, e.g. CashBlock",
        MaxLength = 60, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 2
    })
    field.OnChanged:Connect(function(text) settings.PlaceAsName = tostring(text or "") Save() end)
    ui.Button(place, "Save every item name to a file", 3, function()
        local g = Globals()
        if not (g and g.Items) then log("Warning", "Game data not found yet") return end
        local names = {}
        for name in pairs(g.Items) do table.insert(names, tostring(name)) end
        table.sort(names)
        local path = Dawn.Storage.WriteText("Dumps/Block Tycoon Items.txt", table.concat(names, "\n"))
        log("Event", "Saved " .. #names .. " item names to " .. tostring(path))
    end)
    ui.Label(place, "Hold any block you own and place it: the server is told it's the item named above. "
        .. "Your place message also sends the real item you hold, so this is likely patched; it's here to test.",
        4, {Faded = true, Height = 44})
end
