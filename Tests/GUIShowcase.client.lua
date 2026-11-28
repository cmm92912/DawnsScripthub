local function Showcase(GUI)
    local screen = GUI.CreateScreen({
        Name = "DawnGUIShowcase",
        ResetOnSpawn = false
    })

    local window = GUI.CreateWindow(screen, {
        Title = "Dawn GUI - Showcase",
        Size = UDim2.fromOffset(720, 480),
        Centered = true,
        Draggable = true,
        Resizable = true
    })

    local content = window:GetContent()

    local sidebar = GUI.CreateBox(content, {
        Size = UDim2.new(0, 160, 1, 0),
        BackgroundColor3 = Color3.fromRGB(30, 30, 36),
        BorderSizePixel = 0
    })

    local navigation = GUI.CreateScroll(sidebar, {
        Size = UDim2.new(1, 0, 1, -48),
        BackgroundTransparency = 1,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4
    })

    GUI.Layout.Vertical(navigation, {
        Spacing = 6
    })

    GUI.Layout.Padding(navigation, 8)

    local main = GUI.CreateBox(content, {
        Position = UDim2.fromOffset(168, 0),
        Size = UDim2.new(1, -168, 1, 0),
        BackgroundTransparency = 1
    })

    local pages = {}
    local navigationButtons = {}

    local function SelectTab(name)
        for pageName, page in pairs(pages) do
            page.Visible = pageName == name
        end

        for buttonName, button in pairs(navigationButtons) do
            button:SetBackgroundColor(
                buttonName == name
                    and Color3.fromRGB(75, 85, 160)
                    or Color3.fromRGB(42, 42, 50)
            )
        end
    end

    local function CreateTab(name)
        local page = GUI.CreateScroll(main, {
            Name = name,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.new(),
            ScrollBarThickness = 4,
            Visible = false
        })

        GUI.Layout.Vertical(page, {
            Spacing = 10
        })

        GUI.Layout.Padding(page, 12)

        pages[name] = page

        navigationButtons[name] = GUI.CreateButton(
            navigation,
            {
                Text = name,
                Size = UDim2.new(1, -16, 0, 34),

                OnClick = function()
                    SelectTab(name)
                end
            }
        )

        GUI.CreateLabel(page, {
            Text = name,
            TextSize = 22,
            Size = UDim2.new(1, 0, 0, 36)
        })

        return page
    end

    -- Buttons

    local buttons = CreateTab("Buttons")

    local status = GUI.CreateLabel(buttons, {
        Text = "Last action: None"
    })

    GUI.CreateButton(buttons, {
        Text = "Click me",

        OnClick = function()
            status:SetText("Last action: Button clicked")
        end
    })

    GUI.CreateButton(buttons, {
        Text = "Right-click me",

        OnRightClick = function()
            status:SetText("Last action: Right-click")
        end
    })

    GUI.CreateCheckbox(buttons, {
        Text = "Example checkbox",
        Checked = false
    })

    GUI.CreateSwitch(buttons, {
        Text = "Example switch",
        Value = true
    })

    -- Inputs

    local inputs = CreateTab("Inputs")

    GUI.CreateTextField(inputs, {
        Placeholder = "Enter some text...",
        MaxLength = 100
    })

    GUI.CreateNumberField(inputs, {
        Value = 10,
        Min = -100,
        Max = 100,
        Step = 0.5
    })

    GUI.CreateSlider(inputs, {
        Text = "Example slider",
        Min = 0,
        Max = 100,
        Step = 1,
        Value = 50
    })

    GUI.CreateKeybindSelector(inputs, {
        Text = "Example keybind",
        Value = Enum.KeyCode.K
    })

    -- Selection

    local selection = CreateTab("Selection")

    GUI.CreateDropdown(selection, {
        Options = {
            "Low",
            "Medium",
            "High",
            "Ultra"
        },

        Value = "Medium"
    })

    GUI.CreateColorPicker(selection, {
        Text = "Example color",
        Value = Color3.fromRGB(110, 125, 255)
    })

    -- Display

    local display = CreateTab("Display")

    GUI.CreateLabel(display, {
        Text = "This is a normal text label."
    })

    GUI.CreateLabel(display, {
        Text = "Colored text",
        TextColor3 = Color3.fromRGB(110, 125, 255)
    })

    local progress = GUI.CreateProgressBar(display, {
        Min = 0,
        Max = 100,
        Value = 35
    })

    GUI.CreateButton(display, {
        Text = "Increase progress",

        OnClick = function()
            progress:Increment(10)
        end
    })

    GUI.CreateButton(display, {
        Text = "Reset progress",

        OnClick = function()
            progress:Reset()
        end
    })

    -- Containers

    local containers = CreateTab("Containers")

    local collapsible = GUI.CreateCollapsible(containers, {
        Text = "Expandable section",
        Expanded = true
    })

    collapsible:Add(GUI.CreateLabel(nil, {
        Text = "Content inside a collapsible section."
    }))

    collapsible:Add(GUI.CreateButton(nil, {
        Text = "Nested button"
    }))

    local scrollPanel = GUI.CreateScrollPanel(containers, {
        Size = UDim2.new(1, 0, 0, 160)
    })

    for index = 1, 15 do
        scrollPanel:Add(GUI.CreateLabel(nil, {
            Text = "Scrollable item " .. index
        }))
    end

    local tabPanel = GUI.CreateTabPanel(containers, {
        Size = UDim2.new(1, 0, 0, 180),

        Tabs = {
            "First",
            "Second",
            "Third"
        }
    })

    for _, name in ipairs({"First", "Second", "Third"}) do
        tabPanel:AddToTab(name, GUI.CreateLabel(nil, {
            Text = name .. " tab content"
        }))
    end

    -- Overlays

    local overlays = CreateTab("Overlays")

    local tooltipButton = GUI.CreateButton(overlays, {
        Text = "Hover over me"
    })

    GUI.CreateTooltip(tooltipButton:GetInstance(), {
        Text = "This is a tooltip!",
        FollowCursor = true,
        Delay = 0.4
    })

    GUI.CreateButton(overlays, {
        Text = "Show notification",

        OnClick = function()
            GUI.Notify(screen, {
                Title = "Test notification",
                Text = "Notifications are working!",
                Type = "Success",
                Duration = 5
            })
        end
    })

    GUI.CreateButton(overlays, {
        Text = "Open dialog",

        OnClick = function()
            GUI.Confirm(screen, {
                Title = "Test dialog",
                Text = "This is a confirmation dialog."
            })
        end
    })

    local contextButton = GUI.CreateButton(overlays, {
        Text = "Right-click for menu"
    })

    GUI.CreateContextMenu(contextButton:GetInstance(), {
        Items = {
            {
                Id = "example",
                Text = "Example action"
            },
            {
                Id = "checked",
                Type = "Checkbox",
                Text = "Checkbox item",
                Checked = true
            },
            {
                Type = "Separator"
            },
            {
                Id = "disabled",
                Text = "Disabled action",
                Enabled = false
            }
        }
    })

    -- Settings window

    local settings = GUI.CreateWindow(screen, {
        Title = "Settings",
        Size = UDim2.fromOffset(360, 260),
        Centered = true,
        Visible = false,
        DestroyOnClose = false
    })

    settings:Add(GUI.CreateLabel(nil, {
        Text = "Settings panel - demonstration only."
    }))

    GUI.CreateButton(sidebar, {
        Text = "Settings",
        Position = UDim2.new(0, 8, 1, -40),
        Size = UDim2.new(1, -16, 0, 32),

        OnClick = function()
            settings:Show()
            settings:Center()
            settings:BringToFront()
        end
    })

    -- Default tab

    SelectTab("Buttons")

    return screen
end

return Showcase
