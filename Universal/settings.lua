-- Dawn's Scriptbase
-- Universal/settings.lua
-- The gear button (bottom-left) and the Settings pages it opens. While Settings
-- is open the side tabs hide and the top tabs switch to Settings' own pages.
--
--   Settings > Main            menu opacity, keybinds (keybinds.lua fills that part)
--   Settings > Active Modules  activemodules.lua
--   Settings > Console           debugtab.lua
--   Settings > Danger Zone     destroy the menu

local SETTINGS_SIDE = "Settings"

-- The menu's normal look is 65% opacity (the panel fill is 35% transparent).
local BASE_OPACITY = 0.65
local MIN_OPACITY = 0.1

local GEAR_SIZE = 30
local GEAR_IMAGE = "rbxasset://textures/ui/Settings/MenuBarIcons/GameSettingsTab.png"
local RIGHT_GAP = 40

return function(GUI, GuiData, layout, Options)
    Options = Options or {}

    local style = Options.Style
    local panel = GuiData.Panel
    local group = Options.Group
    local restore = GuiData.Restore

    local opacity = math.clamp(Options.Opacity or BASE_OPACITY, MIN_OPACITY, 1)
    local isOpen = false
    local returnSide = nil

    -- Opacity
    -- Up to 65% the whole menu fades together (text and outlines too).
    -- Above 65% the fills get more solid until they're fully opaque at 100%.

    local function ApplyOpacity()
        local fade = math.min(1, opacity / BASE_OPACITY)
        local fill = opacity >= BASE_OPACITY and (1 - opacity) or (1 - BASE_OPACITY)

        if group then
            group.GroupTransparency = 1 - fade
        end

        panel.BackgroundTransparency = fill
        layout:SetFillTransparency(fill)

        if restore and restore.Icon then
            restore.Icon.BackgroundTransparency = 1 - (1 - fill) * fade
            restore.Icon.TextTransparency = 1 - BASE_OPACITY * fade

            if restore.Outline then
                restore.Outline.Transparency = 1 - BASE_OPACITY * fade
            end
        end
    end

    -- Pages

    layout:AddSide(SETTINGS_SIDE, "Settings", 2000, true)

    local mainPage = layout:AddTop(SETTINGS_SIDE, "Main", "Main")
    local activePage = layout:AddTop(SETTINGS_SIDE, "ActiveModules", "Active Modules")
    local debugPage = layout:AddTop(SETTINGS_SIDE, "Debug", "Console")
    local dangerPage = layout:AddTop(SETTINGS_SIDE, "DangerZone", "Danger Zone")

    local function NewLabel(parent, text, order, size, font)
        local label = Instance.new("TextLabel")

        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.Size = UDim2.new(1, -RIGHT_GAP, 0, size and size + 10 or 24)
        label.LayoutOrder = order
        label.Text = text
        label.TextSize = size or 15
        label.Font = font or Enum.Font.GothamMedium
        label.TextColor3 = style.Text
        label.TextWrapped = true
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Top
        label.Parent = parent

        return label
    end

    -- Settings > Main

    NewLabel(mainPage.Frame, "Menu", 1, 18, Enum.Font.GothamBold)

    local opacitySlider = GUI.CreateWidget("Slider", mainPage.Frame, {
        Name = "Opacity",
        Text = "Menu opacity",
        Min = MIN_OPACITY * 100,
        Max = 100,
        Step = 1,
        Value = math.floor(opacity * 100 + 0.5),
        Suffix = "%",
        Size = UDim2.new(1, -RIGHT_GAP, 0, 48),
        LayoutOrder = 2
    })

    opacitySlider.OnChanged:Connect(function(value)
        opacity = math.clamp(value / 100, MIN_OPACITY, 1)
        ApplyOpacity()

        if Options.OnOpacityChanged then
            Options.OnOpacityChanged(opacity)
        end
    end)

    NewLabel(mainPage.Frame, "Keybinds", 10, 18, Enum.Font.GothamBold)

    -- Settings > Danger Zone

    NewLabel(dangerPage.Frame, "Danger Zone", 1, 18, Enum.Font.GothamBold)

    local warning = NewLabel(dangerPage.Frame,
        "Destroying the menu turns off everything Dawn's Scripthub is running and removes it completely. "
        .. "Run the script again to bring it back. Anything that was on stays off.", 2, 14)

    warning.Size = UDim2.new(1, -RIGHT_GAP, 0, 44)
    warning.TextTransparency = 0.25

    local destroyButton = GUI.CreateWidget("Button", dangerPage.Frame, {
        Name = "DestroyMenu",
        Text = "Destroy menu",
        Size = UDim2.fromOffset(180, 36),
        LayoutOrder = 3,
        BackgroundColor = Color3.fromRGB(150, 40, 60),
        HoverColor = Color3.fromRGB(185, 55, 75),
        PressedColor = Color3.fromRGB(115, 30, 45)
    })

    local confirming = false

    destroyButton.OnClick:Connect(function()
        if confirming then
            return
        end

        confirming = true

        local dialog = GUI.Confirm(GuiData.Screen:GetInstance(), {
            Title = "Destroy the menu?",
            Text = "Everything Dawn's Scripthub is running gets turned off and the menu is removed. "
                .. "You can run the script again to get it back.",
            ConfirmText = "Destroy",
            CancelText = "Cancel",
            ConfirmStyle = "Danger",
            DestroyOnClose = true
        })

        dialog.OnResult:Connect(function(result)
            confirming = false

            if result == true and Options.OnDestroy then
                Options.OnDestroy()
            end
        end)

        if dialog.IsOpen and not dialog:IsOpen() then
            dialog:Open()
        end
    end)

    -- Gear button

    local gear = Instance.new("ImageButton")

    gear.Name = "SettingsButton"
    gear.AnchorPoint = Vector2.new(0, 1)
    gear.Position = UDim2.new(0, 12, 1, -12)
    gear.Size = UDim2.fromOffset(GEAR_SIZE, GEAR_SIZE)
    gear.BackgroundTransparency = 1
    gear.BorderSizePixel = 0
    gear.AutoButtonColor = false
    gear.Image = GEAR_IMAGE
    gear.ImageColor3 = style.Text
    gear.ImageTransparency = 0.35
    gear.ZIndex = 10
    gear.Parent = panel

    local function UpdateGear()
        gear.ImageColor3 = isOpen and style.Selected:Lerp(Color3.new(1, 1, 1), 0.35) or style.Text
        gear.ImageTransparency = isOpen and 0 or 0.35
    end

    local api = {
        MainPage = mainPage,
        ActivePage = activePage,
        DebugPage = debugPage,
        DangerPage = dangerPage,
        Gear = gear
    }

    function api.Open()
        if isOpen then
            return
        end

        isOpen = true
        returnSide = layout:GetCurrentSide()

        layout:SetSideTabsVisible(false)
        layout:SelectSide(SETTINGS_SIDE)
        UpdateGear()
    end

    function api.Close()
        if not isOpen then
            return
        end

        isOpen = false

        layout:SetSideTabsVisible(true)

        if returnSide and layout:HasSide(returnSide) then
            layout:SelectSide(returnSide)
        else
            layout:SelectSide("Universal")
        end

        UpdateGear()
    end

    function api.Toggle()
        if isOpen then
            api.Close()
        else
            api.Open()
        end
    end

    function api.IsOpen()
        return isOpen
    end

    -- The side to go back to (what an update should remember if Settings is open).
    function api.GetReturnSide()
        return isOpen and returnSide or layout:GetCurrentSide()
    end

    function api.GetOpacity()
        return opacity
    end

    function api.SetOpacity(value)
        opacitySlider:SetValue(math.floor(math.clamp(value, MIN_OPACITY, 1) * 100 + 0.5))
    end

    gear.Activated:Connect(api.Toggle)

    gear.MouseEnter:Connect(function()
        if not isOpen then
            gear.ImageTransparency = 0.1
        end
    end)

    gear.MouseLeave:Connect(UpdateGear)

    ApplyOpacity()
    UpdateGear()

    return api
end
