local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GUI = require(
    ReplicatedStorage.Libraries.GUI
)

local passed = 0
local failed = 0
local failures = {}

local function log(name, ...)
    print("[GUITest][" .. name .. "]", ...)
end

local function test(name, callback)
    local success, result = xpcall(
        callback,
        debug.traceback
    )

    if success then
        passed += 1

        print("[GUITest] PASS:", name)

        return result
    end

    failed += 1

    table.insert(failures, {
        Name = name,
        Error = result
    })

    warn("[GUITest] FAIL:", name, result)

    return nil
end

local screen = GUI.CreateScreen({
    Name = "DawnGUITest",
    DisplayOrder = 100,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
})

-- Independent test container.
-- A broken Window widget must not prevent
-- the remaining widgets from being tested.

local root = GUI.CreateRoundedBox(screen, {
    Name = "TestContainer",

    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),

    Size = UDim2.new(0.85, 0, 0.85, 0),

    BackgroundColor3 = Color3.fromRGB(20, 20, 24),
    BorderSizePixel = 0
}, 8)

GUI.CreateSizeConstraint(root, {
    MaxSize = Vector2.new(650, 800)
})

GUI.CreateText(root, {
    Name = "Title",

    Position = UDim2.fromOffset(12, 0),
    Size = UDim2.new(1, -24, 0, 42),

    BackgroundTransparency = 1,

    Text = "Dawn GUI - Integration Test",
    TextColor3 = Color3.fromRGB(240, 240, 245),

    TextSize = 18,
    Font = Enum.Font.GothamBold,

    TextXAlignment = Enum.TextXAlignment.Left
})

local status = GUI.CreateText(root, {
    Name = "Status",

    Position = UDim2.fromOffset(12, 42),
    Size = UDim2.new(1, -24, 0, 28),

    BackgroundTransparency = 1,

    Text = "Running tests...",
    TextColor3 = Color3.fromRGB(165, 165, 180),

    TextSize = 14,
    Font = Enum.Font.Gotham,

    TextXAlignment = Enum.TextXAlignment.Left
})

local body = GUI.CreateScroll(root, {
    Name = "TestBody",

    Position = UDim2.fromOffset(12, 78),
    Size = UDim2.new(1, -24, 1, -90),

    BackgroundTransparency = 1,
    BorderSizePixel = 0,

    CanvasSize = UDim2.fromOffset(0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,

    ScrollingDirection = Enum.ScrollingDirection.Y,

    ScrollBarThickness = 4
})

GUI.Layout.Vertical(body, {
    Spacing = 12
})

local sectionOrder = 0

local function section(name, height)
    sectionOrder += 1

    local frame = GUI.CreateRoundedBox(body, {
        Name = name,

        Size = UDim2.new(
            1, -8,
            0, height or 90
        ),

        BackgroundColor3 =
            Color3.fromRGB(30, 30, 36),

        BorderSizePixel = 0,

        LayoutOrder = sectionOrder
    }, 6)

    GUI.CreateText(frame, {
        Position = UDim2.fromOffset(8, 0),

        Size = UDim2.new(
            1, -16,
            0, 28
        ),

        BackgroundTransparency = 1,

        Text = name,

        TextColor3 =
            Color3.fromRGB(165, 165, 180),

        TextSize = 12,
        Font = Enum.Font.GothamBold,

        TextXAlignment =
            Enum.TextXAlignment.Left
    })

    return GUI.CreateBox(frame, {
        Name = "Content",

        Position = UDim2.fromOffset(8, 32),

        Size = UDim2.new(
            1, -16,
            1, -40
        ),

        BackgroundTransparency = 1
    })
end

-- 01: Button

local button = test("01 Button", function()
    return GUI.CreateButton(section("01 - Button"), {
        Text = "Click me",

        OnClick = function()
            log("Button", "Clicked")
        end,

        OnRightClick = function()
            log("Button", "Right-clicked")
        end
    })
end)

-- 02: Checkbox

test("02 Checkbox", function()
    local widget = GUI.CreateCheckbox(
        section("02 - Checkbox"),
        {
            Text = "Enable option",
            Checked = true,

            OnChanged = function(value)
                log("Checkbox", value)
            end
        }
    )

    assert(widget:GetChecked() == true)

    widget:SetChecked(false, true)

    assert(widget:GetChecked() == false)

    widget:Reset(true)

    assert(widget:GetChecked() == true)

    return widget
end)

-- 03: Switch

test("03 Switch", function()
    local widget = GUI.CreateSwitch(
        section("03 - Switch"),
        {
            Text = "Toggle setting",
            Value = false,

            OnChanged = function(value)
                log("Switch", value)
            end
        }
    )

    widget:SetValue(true, true)

    assert(widget:GetValue() == true)

    widget:Reset(true)

    assert(widget:GetValue() == false)

    return widget
end)

-- 04: Label

test("04 Label", function()
    local widget = GUI.CreateLabel(
        section("04 - Label"),
        {
            Text = "Dawn GUI label",

            Size = UDim2.new(1, 0, 0, 32)
        }
    )

    widget:SetText("Modified label")

    assert(widget:GetText() == "Modified label")

    widget:Reset()

    assert(widget:GetText() == "Dawn GUI label")

    return widget
end)

-- 05: Text field

test("05 TextField", function()
    local widget = GUI.CreateTextField(
        section("05 - Text field"),
        {
            Text = "",
            Placeholder = "Type something...",
            MaxLength = 32,

            OnChanged = function(value)
                log("TextField", value)
            end,

            OnSubmitted = function(value)
                log("TextField", "Submitted", value)
            end
        }
    )

    widget:SetText("Test", true)

    assert(widget:GetText() == "Test")

    widget:Reset(true)

    return widget
end)

-- 06: Slider

test("06 Slider", function()
    local widget = GUI.CreateSlider(
        section("06 - Slider", 105),
        {
            Text = "Volume",

            Min = 0,
            Max = 100,
            Step = 5,
            Value = 50,

            Suffix = "%",

            OnChanged = function(value)
                log("Slider", value)
            end
        }
    )

    widget:SetValue(75, true)

    assert(widget:GetValue() == 75)

    widget:Reset(true)

    assert(widget:GetValue() == 50)

    return widget
end)

-- 07: Dropdown

test("07 Dropdown", function()
    local widget = GUI.CreateDropdown(
        section("07 - Dropdown", 220),
        {
            Options = {
                "Low",
                "Medium",
                "High",
                "Ultra"
            },

            Value = "Medium",

            OnChanged = function(value)
                log("Dropdown", value)
            end
        }
    )

    widget:SetValue("High", true)

    assert(widget:GetValue() == "High")

    widget:Reset(true)

    return widget
end)

-- 08: Color picker

test("08 ColorPicker", function()
    local widget = GUI.CreateColorPicker(
        section("08 - Color picker", 310),
        {
            Text = "Accent color",

            Value = Color3.fromRGB(110, 125, 255),

            OnChanged = function(value)
                log("ColorPicker", value)
            end
        }
    )

    widget:SetRGB(255, 0, 0, true)

    assert(
        widget:GetColor() == Color3.fromRGB(255, 0, 0)
    )

    widget:Reset(true)

    return widget
end)

-- 09: Scroll panel

test("09 ScrollPanel", function()
    local widget = GUI.CreateScrollPanel(
        section("09 - Scroll panel", 210),
        {
            Size = UDim2.new(1, 0, 0, 160),

            Layout = "Vertical",

            OnScrolled = function(position)
                log("ScrollPanel", position)
            end
        }
    )

    for index = 1, 12 do
        local label = GUI.CreateLabel(nil, {
            Text = "Scrollable item " .. index,

            Size = UDim2.new(1, 0, 0, 28)
        })

        widget:Add(label, "Item" .. index)
    end

    assert(widget:Count() == 12)

    return widget
end)

-- 10: Tab panel

test("10 TabPanel", function()
    local widget = GUI.CreateTabPanel(
        section("10 - Tab panel", 240),
        {
            Size = UDim2.new(1, 0, 0, 190),

            Tabs = {
                "General",
                "Appearance",
                "Advanced"
            },

            OnChanged = function(value)
                log("TabPanel", value)
            end
        }
    )

    for _, id in ipairs({
        "General",
        "Appearance",
        "Advanced"
    }) do
        local label = GUI.CreateLabel(nil, {
            Text = id .. " settings"
        })

        widget:AddToTab(id, label)
    end

    widget:SelectTab("Appearance", true)

    assert(
        widget:GetSelectedTab() == "Appearance"
    )

    widget:SelectTab("General", true)

    return widget
end)

-- 11: Progress bar

test("11 ProgressBar", function()
    local parent = section("11 - Progress bar", 125)

    local widget = GUI.CreateProgressBar(parent, {
        Min = 0,
        Max = 100,
        Value = 35,

        Size = UDim2.new(1, 0, 0, 24),

        OnCompleted = function()
            log("ProgressBar", "Completed")
        end
    })

    widget:SetValue(60, true, true)

    assert(widget:GetValue() == 60)

    GUI.CreateButton(parent, {
        Text = "Increment",

        Position = UDim2.fromOffset(0, 34),

        OnClick = function()
            widget:Increment(10)
        end
    })

    return widget
end)

-- 12: Tooltip

test("12 Tooltip", function()
    local parent = section("12 - Tooltip")

    local target = GUI.CreateButton(parent, {
        Text = "Hover over me"
    })

    return GUI.CreateTooltip(target, {
        Text = "This is a Dawn GUI tooltip.",

        Delay = 0.4,
        FollowCursor = true
    })
end)

-- 13: Number field

test("13 NumberField", function()
    local widget = GUI.CreateNumberField(
        section("13 - Number field"),
        {
            Min = -100,
            Max = 100,

            Step = 0.5,
            Precision = 2,
            Value = 10,

            OnChanged = function(value)
                log("NumberField", value)
            end
        }
    )

    widget:SetValue(25.5, true)

    assert(widget:GetValue() == 25.5)

    widget:Reset(true)

    assert(widget:GetValue() == 10)

    return widget
end)

-- 14: Keybind selector

test("14 KeybindSelector", function()
    local widget = GUI.CreateKeybindSelector(
        section("14 - Keybind selector"),
        {
            Text = "Example binding",

            Value = Enum.KeyCode.K,

            OnChanged = function(value)
                log("KeybindSelector", value)
            end
        }
    )

    assert(widget:GetKey() == Enum.KeyCode.K)

    widget:SetKey(Enum.KeyCode.P)

    assert(widget:GetKey() == Enum.KeyCode.P)

    widget:Reset(true)

    return widget
end)

-- 15: Window

test("15 Window", function()
    local parent = section("15 - Window")

    local widget = GUI.CreateWindow(screen, {
        Title = "Window test",

        Size = UDim2.fromOffset(340, 240),

        Centered = true,
        Visible = false,

        OnMoved = function(position)
            log("Window", "Moved", position)
        end,

        OnResized = function(size)
            log("Window", "Resized", size)
        end
    })

    widget:Add(
        GUI.CreateLabel(nil, {
            Text = "Drag, resize, or minimize this window."
        })
    )

    widget:Minimize()

    assert(widget:IsMinimized())

    widget:Restore()

    assert(not widget:IsMinimized())

    widget:Maximize()

    assert(widget:IsMaximized())

    widget:Restore()

    GUI.CreateButton(parent, {
        Text = "Open window",

        OnClick = function()
            widget:Show()
            widget:Center()
            widget:BringToFront()
        end
    })

    return widget
end)

-- 16: Collapsible section

test("16 Collapsible", function()
    local widget = GUI.CreateCollapsible(
        section("16 - Collapsible section", 230),
        {
            Text = "Expandable settings",
            Expanded = true,

            OnChanged = function(value)
                log("Collapsible", value)
            end
        }
    )

    widget:Add(
        GUI.CreateLabel(nil, {
            Text = "Section content"
        })
    )

    widget:Add(
        GUI.CreateCheckbox(nil, {
            Text = "Persistent checkbox",
            Checked = true
        })
    )

    widget:Add(
        GUI.CreateButton(nil, {
            Text = "Nested button",

            OnClick = function()
                log("Collapsible", "Nested button clicked")
            end
        })
    )

    widget:Collapse(true, true)

    assert(widget:IsCollapsed())

    widget:Expand(true, true)

    assert(widget:IsExpanded())

    return widget
end)

-- 17: Notification

test("17 Notification", function()
    local parent = section("17 - Notification", 125)

    local widget = GUI.CreateNotification(screen, {
        Title = "Notification test",
        Text = "Notification constructor succeeded.",

        Type = "Success",
        Duration = 0,
        Visible = false
    })

    assert(widget:GetType() == "Success")

    widget:Destroy()

    GUI.CreateButton(parent, {
        Text = "Send notification",

        OnClick = function()
            test("Notification interaction", function()
                return GUI.Notify(screen, {
                    Title = "Dawn GUI",
                    Text = "Notification test successful.",

                    Type = "Success",
                    Duration = 5,

                    OnDismissed = function(reason)
                        log("Notification", reason)
                    end
                })
            end)
        end
    })

    GUI.CreateButton(parent, {
        Text = "Dismiss all",

        Position = UDim2.fromOffset(0, 38),

        OnClick = function()
            GUI.DismissNotifications(screen)
        end
    })

    return true
end)

-- 18: Dialog

test("18 Dialog", function()
    local parent = section("18 - Dialog")

    local widget = GUI.Confirm(screen, {
        Title = "Confirmation test",
        Text = "Does this dialog work correctly?",

        Visible = false,

        OnResult = function(value, reason)
            log("Dialog", value, reason)
        end
    })

    assert(not widget:IsOpen())

    GUI.CreateButton(parent, {
        Text = "Open dialog",

        OnClick = function()
            widget:Open()
        end
    })

    return widget
end)

-- 19: Context menu

test("19 ContextMenu", function()
    local parent = section("19 - Context menu")

    local target = GUI.CreateButton(parent, {
        Text = "Right-click me"
    })

    local widget = GUI.CreateContextMenu(target, {
        Items = {
            {
                Id = "Copy",
                Text = "Copy",
                Shortcut = "Ctrl+C",

                Callback = function()
                    log("ContextMenu", "Copy")
                end
            },
            {
                Id = "Paste",
                Text = "Paste",
                Enabled = false
            },
            {
                Type = "Separator"
            },
            {
                Id = "Details",
                Type = "Checkbox",
                Text = "Show details",
                Checked = true,
                CloseOnSelect = false
            },
            {
                Id = "Options",
                Type = "Submenu",
                Text = "Options",

                Items = {
                    {
                        Id = "Appearance",
                        Text = "Appearance"
                    },
                    {
                        Id = "Properties",
                        Text = "Properties"
                    }
                }
            }
        },

        OnItemSelected = function(id, value, checked)
            log("ContextMenu", id, value, checked)
        end
    })

    assert(widget:HasItem("Appearance"))

    widget:SetItemChecked("Details", false, true)

    assert(not widget:IsItemChecked("Details"))

    widget:Reset()

    assert(widget:IsItemChecked("Details"))

    return widget
end)

-- Initial test results

status.Text = string.format(
    "%d / 19 passed | %d failed",
    passed,
    failed
)

status.TextColor3 = failed == 0
    and Color3.fromRGB(74, 222, 128)
    or Color3.fromRGB(248, 113, 113)

print("========================================")
print("DAWN GUI INTEGRATION TEST")
print("Passed:", passed)
print("Failed:", failed)
print("========================================")

for _, failure in ipairs(failures) do
    warn(
        "[GUITest] Failure:",
        failure.Name,
        failure.Error
    )
end
