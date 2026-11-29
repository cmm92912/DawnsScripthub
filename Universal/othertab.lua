-- Dawn's Scriptbase
-- Universal/othertab.lua
-- "Other" > Main: the game detector.

local MarketplaceService = game:GetService("MarketplaceService")

local CARD_WIDTH = 220
local CARD_HEIGHT = 170

return function(GUI, GuiData, layout, page, Options)
    Options = Options or {}

    local style = Options.Style
    local games = Options.Games or {}
    local root = page.Root

    local white = Color3.new(1, 1, 1)

    local function NewLabel(text, size, font)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.Text = text
        label.TextSize = size
        label.Font = font or Enum.Font.GothamMedium
        label.TextColor3 = style.Text
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Top
        label.TextWrapped = true
        label.Parent = root

        return label
    end

    -- Left side: heading, status, detect button

    local heading = NewLabel("Game detector", 20, Enum.Font.GothamBold)

    heading.Position = UDim2.fromOffset(0, 0)
    heading.Size = UDim2.new(1, -(CARD_WIDTH + 20), 0, 28)

    local status = NewLabel("Press the button to detect the game you're in.", 14)

    status.Position = UDim2.fromOffset(0, 36)
    status.Size = UDim2.new(1, -(CARD_WIDTH + 20), 0, 44)
    status.TextTransparency = 0.25

    local detectButton = GUI.CreateWidget("Button", root, {
        Name = "DetectButton",
        Text = "Run detection",
        Position = UDim2.fromOffset(0, 88),
        Size = UDim2.fromOffset(160, 36)
    })

    -- Right side: game card and run button

    local card = Instance.new("Frame")

    card.Name = "GameCard"
    card.BorderSizePixel = 0
    card.BackgroundColor3 = style.Fill:Lerp(white, 0.1)
    card.BackgroundTransparency = 0.2
    card.Position = UDim2.new(1, -CARD_WIDTH, 0, 0)
    card.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
    card.Parent = root

    local cardCorner = Instance.new("UICorner")

    cardCorner.CornerRadius = UDim.new(0, 14)
    cardCorner.Parent = card

    local cardStroke = Instance.new("UIStroke")

    cardStroke.Color = style.Outline
    cardStroke.Thickness = 2
    cardStroke.Transparency = style.StrokeTransparency or 0.35
    cardStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    cardStroke.Parent = card

    local icon = Instance.new("ImageLabel")

    icon.Name = "GameIcon"
    icon.BackgroundTransparency = 1
    icon.BorderSizePixel = 0
    icon.Position = UDim2.fromOffset(12, 12)
    icon.Size = UDim2.new(1, -24, 0, 100)
    icon.ScaleType = Enum.ScaleType.Crop
    icon.Visible = false
    icon.Parent = card

    local iconCorner = Instance.new("UICorner")

    iconCorner.CornerRadius = UDim.new(0, 8)
    iconCorner.Parent = icon

    local nameLabel = Instance.new("TextLabel")

    nameLabel.Name = "GameName"
    nameLabel.BackgroundTransparency = 1
    nameLabel.BorderSizePixel = 0
    nameLabel.Position = UDim2.fromOffset(12, 118)
    nameLabel.Size = UDim2.new(1, -24, 0, 42)
    nameLabel.Text = "No game detected yet"
    nameLabel.TextSize = 15
    nameLabel.Font = Enum.Font.GothamMedium
    nameLabel.TextColor3 = style.Text
    nameLabel.TextWrapped = true
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.Parent = card

    local runButton = GUI.CreateWidget("Button", root, {
        Name = "RunScriptButton",
        Text = "Run script",
        Position = UDim2.new(1, -CARD_WIDTH, 0, CARD_HEIGHT + 12),
        Size = UDim2.fromOffset(CARD_WIDTH, 36),
        Enabled = false
    })

    -- Detection

    local detected = nil

    local function Detect()
        status.Text = "Detecting..."

        local placeId = game.PlaceId
        local gameId = game.GameId

        local ok, product = pcall(function()
            return MarketplaceService:GetProductInfo(placeId)
        end)

        local name = ok and product and product.Name
            or Options.FallbackName
            or "Unknown game"

        local entry = games[placeId] or games[gameId]

        detected = entry

        nameLabel.Text = name

        if gameId ~= 0 then
            icon.Image = "rbxthumb://type=GameIcon&id=" .. gameId .. "&w=150&h=150"
            icon.Visible = true
        else
            icon.Visible = false
        end

        layout:SetSideText("Game", name)

        if entry then
            status.Text = "Supported game detected. A script is available."
        else
            status.Text = "Detected " .. name .. ". No script is available for it yet."
        end

        runButton:SetEnabled(entry ~= nil)
    end

    detectButton.OnClick:Connect(function()
        task.spawn(Detect)
    end)

    runButton.OnClick:Connect(function()
        if detected and Options.RunScript then
            local success, err = pcall(Options.RunScript, detected)

            if not success then
                status.Text = "Script failed: " .. tostring(err)
                warn("[Scriptbase] " .. tostring(err))
            end
        end
    end)

    if Options.AutoDetect then
        task.spawn(Detect)
    end

    return {
        Detect = Detect
    }
end
