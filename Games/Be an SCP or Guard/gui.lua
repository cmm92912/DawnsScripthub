-- Dawn's Scriptbase
-- Games/Be an SCP or Guard/gui.lua
--
-- Builds the Be an SCP or Guard tab (rebuilt on every Universal update; anything
-- it starts goes to tab:Add so it's stopped first).
--
--   ESP   Pocket dimension exit: the right exit out of SCP-106's pocket dimension
--         (Workspace."Pocket Dimension".Model.Exit, an invisible part).
--
-- Players: use Universal chams with team colors (teams are SCP / Guard / MTF).
-- Still to add once recorded: SCP-106's portal, SCP-173's teleport field.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local SCAN_INTERVAL = 0.5
local INSIDE_RANGE = 250        -- studs from the pocket dimension's landing spot
local DEFAULT_EXIT_COLOR = "33FF66"

local function FromHex(hex, fallback)
    local ok, color = pcall(Color3.fromHex, hex)

    return ok and color or Color3.fromHex(fallback)
end

return function(tab)
    local GUI = tab.GUI
    local Dawn = tab.Dawn
    local ui = Dawn.UI

    local settings = Dawn.GameConfig.Section("SCPG")

    if type(settings.ExitColor) ~= "string" then settings.ExitColor = DEFAULT_EXIT_COLOR end
    if settings.OnlyInside == nil then settings.OnlyInside = true end

    local function Save()
        Dawn.GameConfig.Save()
    end

    -- Pocket dimension exit ------------------------------------------------------

    local on = false
    local screen = nil
    local marks = {}

    local function PocketModel()
        local folder = Workspace:FindFirstChild("Pocket Dimension")

        return folder and (folder:FindFirstChild("Model") or folder) or nil
    end

    local function IsInside(pocket)
        if not settings.OnlyInside then
            return true
        end

        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local landing = pocket:FindFirstChild("PocketDimensionTeleport", true)
            or pocket:FindFirstChild("Baseplate", true)

        if not root or not landing then
            return false
        end

        return (root.Position - landing.Position).Magnitude <= INSIDE_RANGE
    end

    local function Clear()
        for part, mark in pairs(marks) do
            marks[part] = nil
            pcall(function() mark.Box:Destroy() end)
            pcall(function() mark.Label:Destroy() end)
        end
    end

    local function Mark(part)
        local mark = marks[part]

        if not mark then
            if not screen or not screen.Parent then
                screen = Instance.new("ScreenGui")
                screen.Name = "DawnsSCPG"
                screen.ResetOnSpawn = false
                screen.Parent = Dawn.GuiData.Screen:GetInstance().Parent
            end

            local box = Instance.new("BoxHandleAdornment")
            box.Name = "PocketExit"
            box.Adornee = part
            box.AlwaysOnTop = true
            box.ZIndex = 5
            box.Transparency = 0.4
            box.Size = part.Size
            box.Parent = screen

            local label = Instance.new("BillboardGui")
            label.Name = "PocketExitLabel"
            label.Adornee = part
            label.AlwaysOnTop = true
            label.Size = UDim2.fromOffset(120, 30)
            label.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 1.5, 0)
            label.Parent = screen

            local text = Instance.new("TextLabel")
            text.BackgroundTransparency = 1
            text.Size = UDim2.fromScale(1, 1)
            text.Text = "EXIT"
            text.TextSize = 18
            text.Font = Enum.Font.GothamBold
            text.TextStrokeTransparency = 0.3
            text.Parent = label

            mark = {Box = box, Label = label, Text = text}
            marks[part] = mark
        end

        local color = FromHex(settings.ExitColor, DEFAULT_EXIT_COLOR)

        mark.Box.Color3 = color
        mark.Text.TextColor3 = color
    end

    local function Update()
        local pocket = PocketModel()

        if not pocket or not IsInside(pocket) then
            Clear()
            return
        end

        local seen = {}

        for _, part in ipairs(pocket:GetDescendants()) do
            if part.Name == "Exit" and part:IsA("BasePart") then
                Mark(part)
                seen[part] = true
            end
        end

        for part in pairs(marks) do
            if not seen[part] or not part.Parent then
                local mark = marks[part]

                marks[part] = nil
                pcall(function() mark.Box:Destroy() end)
                pcall(function() mark.Label:Destroy() end)
            end
        end
    end

    local function Stop()
        on = false
        Clear()

        if screen then
            screen:Destroy()
            screen = nil
        end
    end

    tab:AddModule({
        Id = "ESP.PocketExit",
        Name = "ESP: Pocket dimension exit",

        OnEnable = function()
            on = true

            task.spawn(function()
                while on do
                    local ok, err = pcall(Update)

                    if not ok then
                        Dawn.Log("Warning", "Pocket exit ESP: " .. tostring(err))
                    end

                    task.wait(SCAN_INTERVAL)
                end
            end)
        end,

        OnDisable = Stop
    })

    tab:Add(Stop)

    -- Page -----------------------------------------------------------------------

    local page = tab:AddTop("ESP", "ESP")
    local list = ui.ScrollPage(page, "SCPGESPList")
    local section = ui.Section(list, "ESP", 1, "SCPG.ESP", true)

    tab:CreateModuleRow("ESP.PocketExit", section, {Text = "Pocket dimension exit", LayoutOrder = 1})

    ui.Toggle(section, "Only show while I'm in the pocket dimension", settings, "OnlyInside", 2, Save)

    local picker = GUI.CreateWidget("ColorPicker", section, {
        Name = "ExitColor",
        Text = "Exit color",
        Value = FromHex(settings.ExitColor, DEFAULT_EXIT_COLOR),
        Size = UDim2.new(1, 0, 0, 34),
        LayoutOrder = 3
    })

    picker.OnChanged:Connect(function(color)
        settings.ExitColor = color:ToHex()
        Save()
    end)

    ui.Label(section, "For players, use Universal > ESP chams: this game's teams (SCP / Guard / MTF) "
        .. "give each side its own color. SCP-106's portal and SCP-173's field come once they're recorded.",
        4, {Faded = true, Height = 48})

    -- Extras for Other > Tools (dumps + recordings)

    if Dawn.Tools then
        tab:Add(Dawn.Tools.AddProfile({
            Name = "SCPG",
            Keywords = {"Portal", "Pocket", "Dimension", "Field", "Teleport", "106", "173", "Sludge", "SCPName", "Cloak"},
            NeverCollapse = {"Exit", "KillBrick", "PocketDimensionTeleport"}
        }))
    end
end
