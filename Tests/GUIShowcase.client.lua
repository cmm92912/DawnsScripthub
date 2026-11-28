local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GUI = require(ReplicatedStorage.Libraries.GUI)

local screen = GUI.CreateScreen({
    Name = "DawnGUIShowcase",
    ResetOnSpawn = false,
    DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
})

local window = GUI.CreateWindow(screen, {
    Title = "Dawn GUI | Component Showcase",

    Size = UDim2.fromOffset(640, 460),

    Centered = true,

    Draggable = true,
    Resizable = true,
    Minimizable = true,
    Maximizable = true,
    Closable = true,

    MinSize = Vector2.new(440, 320),

    Layout = "None"
})

local content = window:GetContent()

local tabs = GUI.CreateTabPanel(content, {
    Size = UDim2.fromScale(1, 1),

    TabWidth = 100,

    Tabs = {
        {
            Id = "General",
            Text = "General",
            Scrollable = true
        },
        {
            Id = "Inputs",
            Text = "Inputs",
            Scrollable = true
        },
        {
            Id = "Appearance",
            Text = "Appearance",
            Scrollable = true
        },
        {
            Id = "Containers",
            Text = "Containers",
            Scrollable = true
        },
        {
            Id = "Popups",
            Text = "Popups",
            Scrollable = true
        },
        {
            Id = "Windows",
            Text = "Windows",
            Scrollable = true
        }
    }
})

local function add(container, constructor, options)
    local widget = constructor(
        container:GetInstance(),
        options or {}
    )

    container:Add(widget)

    return widget
end

local function label(container, text, color)
    return add(container, GUI.CreateLabel, {
        Text = text,

        Size = UDim2.new(1, 0, 0, 28),

        TextColor = color
            or Color3.fromRGB(165, 165, 180)
    })
end

local function heading(container, text)
    return add(container, GUI.CreateLabel, {
        Text = text,

        Size = UDim2.new(1, 0, 0, 32),

        TextSize = 18,
        Font = Enum.Font.GothamBold,

        TextColor = Color3.fromRGB(240, 240, 245)
    })
end

local function button(container, text, callback)
    return add(container, GUI.CreateButton, {
        Text = text,

        Size = UDim2.new(1, 0, 0, 32),

        OnClick = callback
    })
end

local function spacer(container)
    return add(container, GUI.CreateLabel, {
        Text = "",
        Size = UDim2.new(1, 0, 0, 10)
    })
end

local function buildTab(id, callback)
    local container = tabs:GetTab(id)

    local success, message = xpcall(function()
        callback(container)
    end, debug.traceback)

    if not success then
        warn("[DawnGUI][" .. id .. "]", message)

        label(
            container,
            "Tab encountered an error. Check Output.",
            Color3.fromRGB(248, 113, 113)
        )
    end
end

-- GENERAL

buildTab("General", function(page)
    heading(page, "Buttons")

    local clicks = 0

    local clickStatus = label(page, "Clicks: 0")

    button(page, "Click me", function()
        clicks += 1

        clickStatus:SetText(
            "Clicks: " .. clicks
        )
    end)

    button(page, "Reset counter", function()
        clicks = 0

        clickStatus:SetText("Clicks: 0")
    end)

    add(page, GUI.CreateButton, {
        Text = "Disabled button",
        Enabled = false
    })

    spacer(page)

    heading(page, "Checkboxes")

    local checkboxStatus = label(
        page,
        "Checkbox: false"
    )

    add(page, GUI.CreateCheckbox, {
        Text = "Example checkbox",
        Checked = false,

        OnChanged = function(value)
            checkboxStatus:SetText(
                "Checkbox: " .. tostring(value)
            )
        end
    })

    add(page, GUI.CreateCheckbox, {
        Text = "Checked by default",
        Checked = true
    })

    add(page, GUI.CreateCheckbox, {
        Text = "Disabled checkbox",
        Enabled = false
    })

    spacer(page)

    heading(page, "Switches")

    local switchStatus = label(
        page,
        "Switch: false"
    )

    add(page, GUI.CreateSwitch, {
        Text = "Example switch",
        Value = false,

        OnChanged = function(value)
            switchStatus:SetText(
                "Switch: " .. tostring(value)
            )
        end
    })

    add(page, GUI.CreateSwitch, {
        Text = "Enabled by default",
        Value = true
    })

    add(page, GUI.CreateSwitch, {
        Text = "Disabled switch",
        Enabled = false
    })

    spacer(page)

    heading(page, "Labels")

    label(page, "Standard label")

    label(
        page,
        "Colored label",
        Color3.fromRGB(110, 125, 255)
    )

    add(page, GUI.CreateLabel, {
        Text = "<b>Bold</b>, <i>italic</i>, and rich text",

        RichText = true,

        Size = UDim2.new(1, 0, 0, 32)
    })
end)

-- INPUTS

buildTab("Inputs", function(page)
    heading(page, "Text field")

    local textStatus = label(page, "Value: ")

    add(page, GUI.CreateTextField, {
        Placeholder = "Enter some text...",

        MaxLength = 64,

        Size = UDim2.new(1, 0, 0, 32),

        OnChanged = function(value)
            textStatus:SetText(
                "Value: " .. value
            )
        end
    })

    spacer(page)

    heading(page, "Number field")

    local numberStatus = label(page, "Value: 10")

    add(page, GUI.CreateNumberField, {
        Value = 10,

        Min = -100,
        Max = 100,

        Step = 0.5,
        Precision = 2,

        OnChanged = function(value)
            numberStatus:SetText(
                "Value: " .. tostring(value)
            )
        end
    })

    spacer(page)

    heading(page, "Sliders")

    add(page, GUI.CreateSlider, {
        Text = "Volume",

        Min = 0,
        Max = 100,
        Value = 50,
        Step = 1,

        Suffix = "%",

        Size = UDim2.new(1, 0, 0, 48)
    })

    add(page, GUI.CreateSlider, {
        Text = "Decimal value",

        Min = 0,
        Max = 1,
        Value = 0.5,
        Step = 0.05,

        Size = UDim2.new(1, 0, 0, 48)
    })

    spacer(page)

    heading(page, "Keybind selector")

    local keyStatus = label(page, "Binding: K")

    local keybind

    keybind = add(page, GUI.CreateKeybindSelector, {
        Text = "Example keybind",

        Value = Enum.KeyCode.K,

        OnChanged = function()
            if keybind then
                keyStatus:SetText(
                    "Binding: "
                        .. keybind:GetDisplayText()
                )
            end
        end
    })

    spacer(page)

    heading(page, "Dropdown")

    local dropdownStatus = label(
        page,
        "Selected: Medium"
    )

    add(page, GUI.CreateDropdown, {
        Options = {
            "Low",
            "Medium",
            "High",
            "Ultra"
        },

        Value = "Medium",

        OnChanged = function(value)
            dropdownStatus:SetText(
                "Selected: " .. tostring(value)
            )
        end
    })

    -- Reserve room for the expanded dropdown.
    add(page, GUI.CreateLabel, {
        Text = "",
        Size = UDim2.new(1, 0, 0, 160)
    })
end)

-- APPEARANCE

buildTab("Appearance", function(page)
    heading(page, "Progress bar")

    local progress = add(page, GUI.CreateProgressBar, {
        Value = 35,

        Min = 0,
        Max = 100,

        Size = UDim2.new(1, 0, 0, 24)
    })

    button(page, "Increase by 10%", function()
        progress:Increment(10)
    end)

    button(page, "Decrease by 10%", function()
        progress:Decrement(10)
    end)

    button(page, "Toggle indeterminate mode", function()
        progress:SetIndeterminate(
            not progress:IsIndeterminate()
        )
    end)

    button(page, "Reset progress", function()
        progress:SetIndeterminate(false)

        progress:SetValue(35)
    end)

    spacer(page)

    heading(page, "Tooltip")

    local tooltipTarget = button(
        page,
        "Hover over this button",
        function() end
    )

    GUI.CreateTooltip(tooltipTarget, {
        Text = "This tooltip follows your cursor.",
        Delay = 0.4,
        FollowCursor = true
    })

    spacer(page)

    heading(page, "Color picker")

    local colorStatus = label(
        page,
        "Selected color"
    )

    local picker

    picker = add(page, GUI.CreateColorPicker, {
        Text = "Accent color",

        Value = Color3.fromRGB(110, 125, 255),

        OnChanged = function(value)
            colorStatus:SetTextColor(value)

            if picker then
                colorStatus:SetText(
                    "Color: " .. picker:GetHex()
                )
            end
        end
    })

    add(page, GUI.CreateLabel, {
        Text = "",
        Size = UDim2.new(1, 0, 0, 240)
    })
end)

-- CONTAINERS

buildTab("Containers", function(page)
    heading(page, "Collapsible section")

    local collapsible = add(
        page,
        GUI.CreateCollapsible,
        {
            Text = "Expandable settings",
            Expanded = true
        }
    )

    local nested = collapsible:GetContainer()

    label(nested, "These controls retain their state.")

    add(nested, GUI.CreateSwitch, {
        Text = "Nested switch"
    })

    add(nested, GUI.CreateCheckbox, {
        Text = "Nested checkbox"
    })

    add(nested, GUI.CreateSlider, {
        Text = "Nested slider",

        Min = 0,
        Max = 100,
        Value = 50
    })

    spacer(page)

    heading(page, "Scroll panel")

    local scroll = add(page, GUI.CreateScrollPanel, {
        Size = UDim2.new(1, 0, 0, 160),
        Layout = "Vertical"
    })

    for index = 1, 20 do
        label(
            scroll:GetContainer(),
            "Scrollable item " .. index
        )
    end

    button(page, "Scroll to top", function()
        scroll:ScrollToTop()
    end)

    button(page, "Scroll to bottom", function()
        scroll:ScrollToBottom()
    end)

    spacer(page)

    heading(page, "Nested tabs")

    local nestedTabs = add(page, GUI.CreateTabPanel, {
        Size = UDim2.new(1, 0, 0, 150),

        Tabs = {
            "First",
            "Second",
            "Third"
        }
    })

    for _, id in ipairs({
        "First",
        "Second",
        "Third"
    }) do
        local tab = nestedTabs:GetTab(id)

        label(tab, id .. " tab content")

        add(tab, GUI.CreateSwitch, {
            Text = "Independent setting"
        })
    end
end)

-- POPUPS

buildTab("Popups", function(page)
    heading(page, "Notifications")

    for _, notificationType in ipairs({
        "Info",
        "Success",
        "Warning",
        "Error"
    }) do
        local kind = notificationType

        button(page, "Send " .. kind, function()
            GUI.Notify(screen, {
                Title = kind,

                Text = "Example " .. kind
                    .. " notification.",

                Type = kind,

                Duration = 5
            })
        end)
    end

    button(page, "Persistent notification", function()
        GUI.Notify(screen, {
            Title = "Persistent",

            Text = "This notification stays until dismissed.",

            Duration = 0,

            Type = "Info"
        })
    end)

    button(page, "Dismiss all notifications", function()
        GUI.DismissNotifications(screen)
    end)

    spacer(page)

    heading(page, "Dialogs")

    local dialogStatus = label(
        page,
        "Result: None"
    )

    button(page, "Open alert", function()
        GUI.Alert(screen, {
            Title = "Example alert",

            Text = "This is an alert dialog.",

            DestroyOnClose = true
        })
    end)

    button(page, "Open confirmation", function()
        GUI.Confirm(screen, {
            Title = "Confirmation",

            Text = "Would you like to confirm this test?",

            DestroyOnClose = true,

            OnResult = function(value, reason)
                dialogStatus:SetText(
                    "Result: "
                        .. tostring(value)
                        .. " (" .. tostring(reason) .. ")"
                )
            end
        })
    end)

    spacer(page)

    heading(page, "Context menu")

    local menuStatus = label(
        page,
        "Selected: None"
    )

    local target = button(
        page,
        "Right-click to open menu",
        function() end
    )

    local menu = GUI.CreateContextMenu(target, {
        Items = {
            {
                Id = "Action1",
                Text = "First action"
            },
            {
                Id = "Action2",
                Text = "Second action"
            },
            {
                Id = "Disabled",
                Text = "Disabled action",
                Enabled = false
            },
            {
                Type = "Separator"
            },
            {
                Id = "Checkable",
                Type = "Checkbox",
                Text = "Checkable option",
                Checked = true,
                CloseOnSelect = false
            },
            {
                Id = "Submenu",
                Type = "Submenu",
                Text = "More options",

                Items = {
                    {
                        Id = "Nested1",
                        Text = "Nested action 1"
                    },
                    {
                        Id = "Nested2",
                        Text = "Nested action 2"
                    }
                }
            }
        },

        OnItemSelected = function(id)
            menuStatus:SetText(
                "Selected: " .. id
            )
        end
    })

    button(page, "Open context menu", function()
        menu:OpenAtCursor()
    end)
end)

-- WINDOWS

buildTab("Windows", function(page)
    heading(page, "Window management")

    label(page, "Test independent windows and their controls.")

    local testWindow = GUI.CreateWindow(screen, {
        Title = "Secondary window",

        Size = UDim2.fromOffset(320, 240),

        Centered = true,

        Visible = false,

        Draggable = true,
        Resizable = true,
        Minimizable = true,
        Maximizable = true,
        Closable = true
    })

    local secondary = testWindow:GetContainer()

    label(secondary, "Independent window content")

    add(secondary, GUI.CreateSwitch, {
        Text = "Example setting"
    })

    button(secondary, "Close window", function()
        testWindow:Hide()
    end)

    button(page, "Open secondary window", function()
        testWindow:Show()
        testWindow:Center()
        testWindow:BringToFront()
    end)

    button(page, "Minimize secondary window", function()
        testWindow:Minimize()
    end)

    button(page, "Maximize secondary window", function()
        testWindow:Show()
        testWindow:Maximize()
    end)

    button(page, "Restore secondary window", function()
        testWindow:Restore()
    end)

    button(page, "Hide secondary window", function()
        testWindow:Hide()
    end)

    spacer(page)

    heading(page, "Animation settings")

    add(page, GUI.CreateSwitch, {
        Text = "Enable animations",

        Value = GUI.AreAnimationsEnabled(),

        OnChanged = function(value)
            GUI.SetAnimationsEnabled(value)
        end
    })

    add(page, GUI.CreateSlider, {
        Text = "Animation speed",

        Min = 0.25,
        Max = 3,

        Step = 0.25,
        Value = 1,

        OnChanged = function(value)
            GUI.SetAnimationSpeed(value)
        end
    })
end)

tabs:SelectTab("General", true)

window:Center()

print("[DawnGUI] Showcase initialized")
