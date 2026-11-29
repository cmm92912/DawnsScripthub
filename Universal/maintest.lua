-- Dawn's Scriptbase
-- Universal/maintest.lua
-- Walks through every widget, primitive and system in the GUI framework.
-- Build errors and failed checks are logged, never fatal.

local BASE = "https://raw.githubusercontent.com/cmm92912/DawnsScripthub/refs/heads/main/"

local function Fetch(path)
    local ok, source = pcall(function()
        return game:HttpGet(BASE .. path, true)
    end)
    assert(ok, "Failed to download " .. path .. ": " .. tostring(source))

    local chunk, compileError = loadstring(source)
    assert(chunk, "Failed to compile " .. path .. ": " .. tostring(compileError))

    local ran, result = pcall(chunk)
    assert(ran, "Failed to run " .. path .. ": " .. tostring(result))

    return result
end

local SystemFiles = {
    "Component", "Event", "Cleanup", "Theme", "Animation", "Bounds",
    "Scale", "Layout", "Container", "Input", "Clipping", "State",
    "Focus", "Screen", "Manager", "Renderer"
}

local WidgetFiles = {
    "Button", "Checkbox", "Switch", "Label", "TextField", "Slider",
    "Dropdown", "ColorPicker", "ScrollPanel", "TabPanel", "ProgressBar",
    "Tooltip", "NumberField", "KeybindSelector", "Window", "Collapsible",
    "Notification", "Dialog", "ContextMenu"
}

local Dependencies = {}

for _, name in ipairs(SystemFiles) do
    Dependencies[name] = Fetch("Libraries/GUI/" .. name:lower() .. ".lua")
end

for _, name in ipairs(WidgetFiles) do
    local file = name == "KeybindSelector" and "keybind" or name:lower()
    Dependencies[name] = Fetch("Libraries/GUI/widgets/" .. file .. ".lua")
end

local GUI = Fetch("Libraries/GUI/init.lua")(Dependencies)

-- Main window

local screen = GUI.CreateScreen({Name = "DawnMainTest", ResetOnSpawn = false})

local window = GUI.CreateWindow(screen, {
    Title = "Dawn's Main Test",
    Size = UDim2.fromOffset(800, 560),
    Centered = true,
    DestroyOnClose = true
})

local content = window:GetContent()

local tabs = GUI.CreateTabPanel(content, {
    Size = UDim2.new(1, 0, 1, -44),
    TabWidth = 92,
    LayoutOrder = 1
})

local status = GUI.CreateLabel(content, {
    Text = "Ready",
    Size = UDim2.new(1, 0, 0, 28),
    LayoutOrder = 2
})

-- Harness

local W = {}                       -- widgets the automated checks use
local passed, failed = 0, 0
local summary, logScroll
local logLabels, logCount = {}, 0
local order = 0

local function updateSummary()
    if summary then
        summary:SetText(("Passed: %d | Failed: %d"):format(passed, failed))
    end
end

local function log(...)
    local parts = {}

    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end

    local line = table.concat(parts, " | ")

    print("[MainTest] " .. line)
    status:SetText(line)

    if logScroll then
        logCount += 1

        local label = GUI.CreateWidget("Label", logScroll:GetInstance(), {
            Text = line,
            TextSize = 14,
            LayoutOrder = logCount,
            Size = UDim2.new(1, -8, 0, 22),
            TextXAlignment = Enum.TextXAlignment.Left
        })

        table.insert(logLabels, label)

        if #logLabels > 120 then
            table.remove(logLabels, 1):Destroy()
        end

        logScroll:ScrollToBottom(true)
    end
end

local function fail(name, err)
    failed += 1
    warn("[MainTest] " .. name .. ": " .. tostring(err))
    log("FAIL", name, err)
    updateSummary()
end

-- Runs a build step; a thrown error is logged as a failure.
local function case(name, build)
    local ok, result = pcall(build)

    if ok then
        passed += 1
    else
        fail("build " .. name, result)
    end

    updateSummary()

    return result
end

local function expect(condition, message)
    if not condition then
        error(message or "expectation failed", 0)
    end
end

local function check(name, test)
    local ok, err = pcall(test)

    if ok then
        passed += 1
        log("PASS", name)
        updateSummary()
    else
        fail(name, err)
    end
end

local function watch(widget, event, name, callback)
    if widget and widget[event] then
        widget[event]:Connect(function(...)
            log(name .. "." .. event, ...)

            if callback then
                local args = table.pack(...)
                local ok, err = pcall(callback, table.unpack(args, 1, args.n))

                if not ok then
                    fail(name .. " callback", err)
                end
            end
        end)
    end
end

local function nextOrder()
    order += 1
    return order
end

local function make(kind, parent, options, height)
    options = options or {}
    options.LayoutOrder = nextOrder()
    options.Size = options.Size or UDim2.new(1, -8, 0, height or 34)

    return GUI.CreateWidget(kind, parent, options)
end

local function header(parent, text)
    return make("Label", parent, {
        Text = text,
        Font = Enum.Font.GothamBold
    }, 26)
end

local function button(parent, text, callback)
    local b = make("Button", parent, {Text = text})
    watch(b, "OnClick", text, callback)
    return b
end

local function section(id, build)
    tabs:AddTab(id, {Text = id, Scrollable = true})

    local ok, err = pcall(build, tabs:GetTabPage(id))

    if not ok then
        fail("section " .. id, err)
    end
end

local runChecks

-- Results

section("Results", function(p)
    summary = make("Label", p, {
        Text = "Passed: 0 | Failed: 0",
        Font = Enum.Font.GothamBold
    }, 28)

    button(p, "Run automated checks", function()
        runChecks()
    end)

    button(p, "Clear log", function()
        for _, label in ipairs(logLabels) do
            label:Destroy()
        end

        table.clear(logLabels)
    end)

    logScroll = make("ScrollPanel", p, {AutomaticCanvas = true}, 280)
end)

-- Basic: Label, Button, Checkbox, Switch

section("Basic", function(p)
    header(p, "Labels")

    case("Label plain", function()
        make("Label", p, {Text = "Plain label"})
    end)

    case("Label rich text", function()
        make("Label", p, {
            Text = "<b>Bold</b> <i>italic</i> <font color='#ff5555'>red</font>",
            RichText = true
        })
    end)

    case("Label wrapped long text", function()
        make("Label", p, {
            Text = string.rep("Long wrapped text. ", 12),
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left
        }, 70)
    end)

    case("Label truncated", function()
        make("Label", p, {
            Text = string.rep("Truncated ", 20),
            TextTruncate = Enum.TextTruncate.AtEnd
        })
    end)

    case("Label scaled", function()
        make("Label", p, {Text = "Scaled text", TextScaled = true}, 40)
    end)

    header(p, "Buttons")

    local count = 0
    local counter = make("Label", p, {Text = "Clicks: 0"})

    W.button = button(p, "Click me (right-click too)", function()
        count += 1
        counter:SetText("Clicks: " .. count)
    end)

    watch(W.button, "OnRightClick", "Button")

    case("Button disabled", function()
        make("Button", p, {Text = "Disabled button", Enabled = false})
    end)

    case("Button custom colors", function()
        make("Button", p, {
            Text = "Custom colors",
            BackgroundColor = Color3.fromRGB(150, 40, 60),
            HoverColor = Color3.fromRGB(190, 60, 80),
            PressedColor = Color3.fromRGB(110, 30, 45),
            CornerRadius = 12
        })
    end)

    button(p, "Toggle first button enabled", function()
        W.button:SetEnabled(not W.button.Enabled)
    end)

    header(p, "Checkbox")

    W.check = case("Checkbox", function()
        local c = make("Checkbox", p, {Text = "Checkbox", Checked = false})
        watch(c, "OnChanged", "Checkbox")
        return c
    end)

    case("Checkbox pre-checked", function()
        make("Checkbox", p, {Text = "Starts checked", Checked = true})
    end)

    case("Checkbox disabled", function()
        make("Checkbox", p, {Text = "Disabled", Enabled = false})
    end)

    button(p, "Checkbox: Check / Uncheck / Toggle", function()
        W.check:Check()
        W.check:Uncheck()
        W.check:Toggle()
    end)

    header(p, "Switch")

    W.switch = case("Switch", function()
        local s = make("Switch", p, {Text = "Switch", Value = true})
        watch(s, "OnChanged", "Switch")
        return s
    end)

    case("Switch disabled", function()
        make("Switch", p, {Text = "Disabled switch", Enabled = false})
    end)

    button(p, "Switch: TurnOff / TurnOn / Toggle", function()
        W.switch:TurnOff()
        W.switch:TurnOn()
        W.switch:Toggle()
    end)

    button(p, "Reset checkbox and switch", function()
        W.check:Reset()
        W.switch:Reset()
    end)
end)

-- Inputs: TextField, NumberField, Slider, ProgressBar

section("Inputs", function(p)
    header(p, "TextField")

    W.text = case("TextField", function()
        local t = make("TextField", p, {
            Placeholder = "Max 20 chars, Enter submits",
            MaxLength = 20
        })
        watch(t, "OnChanged", "TextField")
        watch(t, "OnSubmitted", "TextField")
        return t
    end)

    case("TextField read-only", function()
        make("TextField", p, {Text = "Read-only text", ReadOnly = true})
    end)

    case("TextField disabled", function()
        make("TextField", p, {Text = "Disabled", Enabled = false})
    end)

    case("TextField validator", function()
        local t = make("TextField", p, {
            Placeholder = "Letters only, 3+ chars",
            Validator = function(value)
                return value:match("^%a%a%a+$") ~= nil, "Letters only, 3+ chars"
            end
        })
        watch(t, "OnValidationFailed", "TextField validator")
    end)

    case("TextField multiline", function()
        make("TextField", p, {
            Placeholder = "Multi-line text",
            MultiLine = true,
            TextWrapped = true
        }, 80)
    end)

    button(p, "TextField: set / append / clear", function()
        W.text:SetText("hello")
        W.text:AppendText(" world")
        log("TextField text", W.text:GetText())
        W.text:Clear()
    end)

    header(p, "NumberField")

    W.number = case("NumberField", function()
        local n = make("NumberField", p, {
            Min = -10, Max = 10, Step = 0.5, Precision = 1,
            Value = 0, ShowButtons = true
        })
        watch(n, "OnChanged", "NumberField")
        watch(n, "OnValidationFailed", "NumberField")
        return n
    end)

    case("NumberField integers", function()
        make("NumberField", p, {
            Min = 0, Max = 100, Step = 1, Precision = 0,
            Value = 50, SnapToStep = true, ShowButtons = true
        })
    end)

    case("NumberField validator (even only)", function()
        local n = make("NumberField", p, {
            Value = 2,
            Validator = function(value)
                return value % 2 == 0, "Must be even"
            end
        })
        watch(n, "OnValidationFailed", "NumberField even")
    end)

    case("NumberField read-only / disabled", function()
        make("NumberField", p, {Value = 7, ReadOnly = true})
        make("NumberField", p, {Value = 7, Enabled = false})
    end)

    button(p, "NumberField: Increment / Decrement", function()
        W.number:Increment()
        W.number:Increment()
        W.number:Decrement()
    end)

    button(p, "NumberField: SetRange(-5, 5)", function()
        W.number:SetRange(-5, 5)
    end)

    header(p, "Slider and ProgressBar")

    W.slider = case("Slider", function()
        local s = make("Slider", p, {
            Text = "Progress", Min = 0, Max = 100, Value = 50,
            Step = 5, Suffix = "%"
        }, 48)
        return s
    end)

    case("Slider with formatter", function()
        make("Slider", p, {
            Text = "Volume", Min = -60, Max = 0, Value = -12, Step = 0.5,
            Formatter = function(value)
                return ("%.1f dB"):format(value)
            end
        }, 48)
    end)

    case("Slider hidden value / disabled", function()
        make("Slider", p, {Text = "No value shown", ShowValue = false}, 48)
        make("Slider", p, {Text = "Disabled", Enabled = false}, 48)
    end)

    W.progress = case("ProgressBar", function()
        return make("ProgressBar", p, {Min = 0, Max = 100, Value = 50})
    end)

    watch(W.slider, "OnChanged", "Slider", function()
        W.progress:SetValue(W.slider:GetValue())
    end)

    case("ProgressBar indeterminate", function()
        make("ProgressBar", p, {Indeterminate = true})
    end)

    case("ProgressBar percentage text", function()
        make("ProgressBar", p, {Value = 30, ShowPercentage = true}, 28)
    end)

    button(p, "Progress: +10 / -10", function()
        W.progress:Increment(10)
        W.progress:Decrement(5)
    end)

    button(p, "Progress: Complete / Empty", function()
        W.progress:Complete()
        W.progress:Empty()
    end)

    button(p, "Progress: toggle indeterminate", function()
        W.progress:SetIndeterminate(not W.progress:IsIndeterminate())
    end)
end)

-- Choices: Dropdown, ColorPicker, KeybindSelector

section("Choices", function(p)
    header(p, "Dropdown")

    W.drop = case("Dropdown", function()
        local d = make("Dropdown", p, {
            Options = {
                {Text = "Alpha", Value = "a"},
                {Text = "Beta", Value = "b"},
                {Text = "Disabled", Value = "c", Enabled = false}
            },
            Value = "a"
        })
        watch(d, "OnChanged", "Dropdown")
        watch(d, "OnOpened", "Dropdown")
        watch(d, "OnClosed", "Dropdown")
        return d
    end)

    case("Dropdown with 20 options (scrolls)", function()
        local options = {}

        for i = 1, 20 do
            options[i] = {Text = "Option " .. i, Value = i}
        end

        make("Dropdown", p, {
            Options = options,
            MaxVisibleOptions = 5,
            Placeholder = "Pick one of 20"
        })
    end)

    case("Dropdown empty", function()
        make("Dropdown", p, {Options = {}, EmptyText = "Nothing here"})
    end)

    case("Dropdown disabled", function()
        make("Dropdown", p, {
            Options = {{Text = "Locked", Value = 1}},
            Value = 1,
            Enabled = false
        })
    end)

    local extra = 0

    button(p, "Dropdown: add option", function()
        extra += 1
        W.drop:AddOption({Text = "Extra " .. extra, Value = "x" .. extra})
    end)

    button(p, "Dropdown: remove last extra", function()
        if extra > 0 then
            W.drop:RemoveOption("x" .. extra)
            extra -= 1
        end
    end)

    button(p, "Dropdown: enable the disabled option", function()
        W.drop:SetOptionEnabled("c", true)
    end)

    button(p, "Dropdown: clear selection / select Beta", function()
        W.drop:ClearSelection()
        W.drop:SetValue("b")
    end)

    header(p, "ColorPicker")

    W.color = case("ColorPicker", function()
        local c = make("ColorPicker", p, {
            Text = "Pick a color",
            Value = Color3.fromRGB(90, 140, 230)
        })
        watch(c, "OnChanged", "ColorPicker")
        watch(c, "OnOpened", "ColorPicker")
        watch(c, "OnClosed", "ColorPicker")
        return c
    end)

    case("ColorPicker disabled", function()
        make("ColorPicker", p, {Text = "Disabled", Enabled = false})
    end)

    button(p, "ColorPicker: set red / open", function()
        W.color:SetColor(Color3.fromRGB(255, 0, 0))
        W.color:Open()
    end)

    header(p, "KeybindSelector")

    W.key = case("Keybind (modifiers)", function()
        local k = make("KeybindSelector", p, {
            Text = "Key + modifiers",
            AllowModifiers = true
        })
        watch(k, "OnChanged", "Keybind")
        watch(k, "OnCleared", "Keybind")
        watch(k, "OnCaptureStarted", "Keybind")
        watch(k, "OnCaptureCancelled", "Keybind")
        return k
    end)

    case("Keybind keyboard only", function()
        make("KeybindSelector", p, {
            Text = "Keyboard only",
            AllowMouse = false,
            AllowModifiers = false
        })
    end)

    case("Keybind mouse + right-click clears", function()
        make("KeybindSelector", p, {
            Text = "Mouse allowed",
            AllowMouse = true,
            AllowClear = true,
            RightClickClears = true
        })
    end)

    button(p, "Keybind: start capture", function()
        W.key:StartCapture()
    end)

    button(p, "Keybind: cancel / clear", function()
        W.key:CancelCapture()
        W.key:Clear()
    end)
end)

-- Containers: Collapsible, ScrollPanel, nested TabPanel, Window

local lastWindow

section("Containers", function(p)
    header(p, "Collapsible")

    W.collapse = case("Collapsible", function()
        local c = make("Collapsible", p, {
            Text = "Expanded section",
            Expanded = true,
            AutomaticHeight = true
        })
        make("Label", c:GetContent(), {Text = "Nested label"})
        make("Button", c:GetContent(), {Text = "Nested button"})
        watch(c, "OnExpanded", "Collapsible")
        watch(c, "OnCollapsed", "Collapsible")
        return c
    end)

    case("Collapsible starts collapsed", function()
        local c = make("Collapsible", p, {
            Text = "Collapsed section",
            Expanded = false,
            AutomaticHeight = true
        })
        make("Label", c:GetContent(), {Text = "Hidden until expanded"})
    end)

    case("Collapsible nested", function()
        local outer = make("Collapsible", p, {
            Text = "Outer",
            Expanded = true,
            AutomaticHeight = true
        })
        local inner = make("Collapsible", outer:GetContent(), {
            Text = "Inner",
            Expanded = true,
            AutomaticHeight = true
        })
        make("Label", inner:GetContent(), {Text = "Two levels deep"})
    end)

    button(p, "Collapsible: Collapse / Expand / Toggle", function()
        W.collapse:Collapse()
        W.collapse:Expand()
        W.collapse:Toggle()
    end)

    header(p, "ScrollPanel")

    W.scroll = case("ScrollPanel", function()
        local s = make("ScrollPanel", p, {AutomaticCanvas = true}, 150)

        for i = 1, 20 do
            make("Label", s:GetInstance(), {Text = "Scroll item " .. i}, 24)
        end

        return s
    end)

    local added = 0

    button(p, "Scroll: top / middle / bottom", function()
        W.scroll:ScrollToTop(true)
        W.scroll:ScrollToPercentage(0.5, true)
        W.scroll:ScrollToBottom(true)
    end)

    button(p, "Scroll: add item", function()
        added += 1
        make("Label", W.scroll:GetInstance(), {Text = "Added item " .. added}, 24)
    end)

    button(p, "Scroll: clear all", function()
        W.scroll:Clear()
    end)

    header(p, "Nested TabPanel")

    W.nested = case("Nested TabPanel", function()
        local t = make("TabPanel", p, {TabWidth = 90}, 150)

        for _, id in ipairs({"One", "Two", "Three"}) do
            t:AddTab(id, {Text = id})
            make("Label", t:GetTabPage(id), {Text = "Nested tab " .. id})
        end

        t:SelectTab("One")
        watch(t, "OnTabAdded", "TabPanel")
        watch(t, "OnTabRemoved", "TabPanel")
        return t
    end)

    local tabCount = 0

    button(p, "Tabs: add tab", function()
        tabCount += 1
        local id = "Extra" .. tabCount
        W.nested:AddTab(id, {Text = id})
        make("Label", W.nested:GetTabPage(id), {Text = "Added at runtime"})
    end)

    button(p, "Tabs: remove last added", function()
        if tabCount > 0 then
            W.nested:RemoveTab("Extra" .. tabCount)
            tabCount -= 1
        end
    end)

    button(p, "Tabs: toggle tab Two enabled", function()
        W.nested:SetTabEnabled("Two", not W.nested:IsTabEnabled("Two"))
    end)

    button(p, "Tabs: next (wrap) / previous / select One", function()
        W.nested:NextTab(true)
        W.nested:PreviousTab()
        W.nested:SelectTab("One")
    end)

    header(p, "Window")

    button(p, "Open full-feature window", function()
        lastWindow = GUI.CreateWindow(screen, {
            Title = "Feature window",
            Size = UDim2.fromOffset(340, 240),
            MinSize = Vector2.new(260, 180),
            Draggable = true,
            Resizable = true,
            Minimizable = true,
            Maximizable = true,
            Centered = true,
            DestroyOnClose = true
        })
        make("Label", lastWindow:GetContent(), {Text = "Drag, resize, minimize, maximize."})
        watch(lastWindow, "OnMinimized", "Window")
        watch(lastWindow, "OnMaximized", "Window")
        watch(lastWindow, "OnRestored", "Window")
        watch(lastWindow, "OnClosed", "Window")
    end)

    button(p, "Open locked window (no close/resize/drag)", function()
        local w = GUI.CreateWindow(screen, {
            Title = "Locked window",
            Size = UDim2.fromOffset(300, 160),
            Closable = false,
            Resizable = false,
            Draggable = false,
            Centered = true,
            DestroyOnClose = true
        })
        local b = make("Button", w:GetContent(), {Text = "Close me from inside"})
        watch(b, "OnClick", "Locked window", function() w:Destroy() end)
    end)

    button(p, "Window: minimize / maximize / restore", function()
        lastWindow:Minimize()
        lastWindow:Restore()
        lastWindow:Maximize()
        lastWindow:Restore()
    end)

    button(p, "Window: bring to front / close", function()
        lastWindow:BringToFront()
        lastWindow:Close()
    end)
end)

-- Overlays: Tooltip, Notification, Dialog, ContextMenu

section("Overlays", function(p)
    header(p, "Tooltips")

    for _, placement in ipairs({"Top", "Bottom", "Left", "Right"}) do
        case("Tooltip " .. placement, function()
            local target = make("Button", p, {Text = "Hover: tooltip " .. placement})
            GUI.CreateTooltip(screen, {
                Target = target,
                Text = "Placement: " .. placement,
                Placement = placement,
                Delay = 0.3
            })
        end)
    end

    case("Tooltip follows cursor", function()
        local target = make("Button", p, {Text = "Hover: follows cursor"})
        GUI.CreateTooltip(screen, {
            Target = target,
            Text = "I follow the mouse",
            FollowCursor = true
        })
    end)

    header(p, "Notifications")

    W.placement = case("Placement dropdown", function()
        local options = {}

        for _, name in ipairs({"TopRight", "TopLeft", "TopCenter", "BottomRight", "BottomLeft", "BottomCenter"}) do
            table.insert(options, {Text = name, Value = name})
        end

        return make("Dropdown", p, {Options = options, Value = "TopRight"})
    end)

    local function placement()
        return W.placement and W.placement:GetValue() or "TopRight"
    end

    for _, kind in ipairs({"Info", "Success", "Warning", "Error"}) do
        button(p, "Notify: " .. kind, function()
            GUI.Notify(screen, {
                Title = kind .. " notification",
                Text = "Placement: " .. placement(),
                Type = kind,
                Placement = placement(),
                Duration = 5,
                ShowProgress = true
            })
        end)
    end

    button(p, "Notify: sticky + dismissible", function()
        GUI.Notify(screen, {
            Title = "Sticky",
            Text = "Won't auto-dismiss",
            AutoDismiss = false,
            Dismissible = true,
            Placement = placement()
        })
    end)

    button(p, "Notify: with action button", function()
        GUI.Notify(screen, {
            Title = "Action",
            Text = "Press the button",
            ActionText = "Do it",
            Action = function() log("Notification action fired") end,
            Duration = 8,
            Placement = placement()
        })
    end)

    button(p, "Notifications: pause / resume / count / dismiss all", function()
        GUI.PauseNotifications(screen, placement())
        GUI.ResumeNotifications(screen, placement())
        log("Notification count", GUI.CountNotifications(screen, placement()))
        GUI.DismissNotifications(screen, placement())
    end)

    header(p, "Dialogs")

    button(p, "Alert", function()
        GUI.Alert(screen, {Title = "Alert", Text = "Press OK", DestroyOnClose = true})
    end)

    button(p, "Confirm", function()
        local d = GUI.Confirm(screen, {
            Title = "Confirm",
            Text = "Choose a response",
            DestroyOnClose = true
        })
        watch(d, "OnResult", "Confirm")
        watch(d, "OnClosed", "Confirm")
    end)

    button(p, "Confirm (danger style, custom text)", function()
        local d = GUI.Confirm(screen, {
            Title = "Delete everything?",
            Text = "This is a danger-styled confirmation.",
            ConfirmText = "Delete",
            CancelText = "Keep",
            ConfirmStyle = "Danger",
            DestroyOnClose = true
        })
        watch(d, "OnResult", "Danger confirm")
    end)

    button(p, "Custom dialog (3 buttons + content)", function()
        local d = GUI.CreateDialog(screen, {
            Title = "Save changes?",
            Text = "Three custom buttons below.",
            Buttons = {
                {Id = "save", Text = "Save", Value = "save", Style = "Primary", Default = true, Confirm = true},
                {Id = "dont", Text = "Don't save", Value = "dont"},
                {Id = "cancel", Text = "Cancel", Value = false}
            },
            DestroyOnClose = true
        })
        make("Label", d:GetContent(), {Text = "Extra content inside the dialog"})
        watch(d, "OnResult", "Custom dialog")

        if not d:IsOpen() then
            d:Open()
        end
    end)

    button(p, "Non-modal dialog (outside click ignored)", function()
        GUI.Alert(screen, {
            Title = "Non-modal",
            Text = "Clicking outside shouldn't dismiss this.",
            Modal = false,
            DismissOnOutsideClick = false,
            DestroyOnClose = true
        })
    end)

    button(p, "Stack two dialogs / close all", function()
        GUI.Alert(screen, {Title = "First", Text = "Bottom dialog", DestroyOnClose = true})
        GUI.Alert(screen, {Title = "Second", Text = "Top dialog", DestroyOnClose = true})
        log("Dialog count", GUI.CountDialogs(screen))
    end)

    button(p, "Close all dialogs", function()
        GUI.CloseDialogs(screen)
    end)

    header(p, "Context menu")

    local menuTarget = button(p, "Click or right-click for menu", function() end)

    W.menu = case("ContextMenu", function()
        local m = GUI.CreateContextMenu(screen, {
            Target = menuTarget,
            Items = {
                {Id = "first", Text = "First action", Callback = function() log("First action") end},
                {Id = "shortcut", Text = "With shortcut", Shortcut = "Ctrl+S"},
                {Id = "disabled", Text = "Disabled item", Enabled = false},
                {Type = "Separator"},
                {Id = "check", Text = "Checkable item", Type = "Checkbox", Checked = true},
                {Id = "sub", Text = "Submenu", Type = "Submenu", Items = {
                    {Id = "sub1", Text = "Sub item 1"},
                    {Id = "sub2", Text = "Sub item 2"}
                }}
            }
        })
        watch(m, "OnItemSelected", "ContextMenu")
        watch(m, "OnItemChecked", "ContextMenu")
        watch(m, "OnOpened", "ContextMenu")
        watch(m, "OnClosed", "ContextMenu")
        return m
    end)

    watch(menuTarget, "OnClick", "Context target", function()
        W.menu:OpenAtCursor()
    end)

    watch(menuTarget, "OnRightClick", "Context target", function()
        W.menu:OpenAtCursor()
    end)
end)

-- Primitives: the raw Create* constructors

section("Primitives", function(p)
    header(p, "Boxes, strokes, gradients, padding, layouts")

    case("Row of primitives", function()
        local row = GUI.CreateBox(p, {
            Size = UDim2.new(1, -8, 0, 90),
            BackgroundTransparency = 1,
            LayoutOrder = nextOrder()
        })

        GUI.CreateListLayout(row, {
            FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0, 10)
        })

        local rounded = GUI.CreateRoundedBox(row, {
            Size = UDim2.fromOffset(80, 80),
            BackgroundColor3 = Color3.fromRGB(60, 90, 200),
            BorderSizePixel = 0
        }, 16)
        GUI.CreateStroke(rounded, {Color = Color3.new(1, 1, 1), Thickness = 2})

        local gradient = GUI.CreateBox(row, {
            Size = UDim2.fromOffset(80, 80),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0
        })
        GUI.CreateCorner(gradient, 8)
        GUI.CreateGradient(gradient, {
            Color = ColorSequence.new(
                Color3.fromRGB(255, 120, 80),
                Color3.fromRGB(120, 80, 255)
            ),
            Rotation = 45
        })

        local padded = GUI.CreateBox(row, {
            Size = UDim2.fromOffset(120, 80),
            BackgroundColor3 = Color3.fromRGB(40, 40, 70),
            BorderSizePixel = 0
        })
        GUI.CreatePadding(padded, {
            PaddingLeft = UDim.new(0, 10),
            PaddingTop = UDim.new(0, 10)
        })
        GUI.CreateText(padded, {
            Text = "Padded text",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            TextColor3 = Color3.new(1, 1, 1),
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top
        })
    end)

    case("Grid layout", function()
        local grid = GUI.CreateBox(p, {
            Size = UDim2.new(1, -8, 0, 100),
            BackgroundTransparency = 1,
            LayoutOrder = nextOrder()
        })

        GUI.CreateGridLayout(grid, {
            CellSize = UDim2.fromOffset(36, 36),
            CellPadding = UDim2.fromOffset(6, 6)
        })

        for i = 1, 14 do
            GUI.CreateRoundedBox(grid, {
                BackgroundColor3 = Color3.fromHSV(i / 14, 0.6, 0.9),
                BorderSizePixel = 0
            }, 8)
        end
    end)

    case("Aspect ratio + size constraint", function()
        local box = GUI.CreateRoundedBox(p, {
            Size = UDim2.new(0.5, 0, 0, 40),
            BackgroundColor3 = Color3.fromRGB(70, 160, 110),
            BorderSizePixel = 0,
            LayoutOrder = nextOrder()
        }, 10)
        GUI.CreateAspectRatio(box, {AspectRatio = 2})
        GUI.CreateSizeConstraint(box, {
            MinSize = Vector2.new(50, 20),
            MaxSize = Vector2.new(160, 80)
        })
    end)

    case("Raw TextButton", function()
        local raw = GUI.CreateTextButton(p, {
            Text = "Raw TextButton (click me)",
            Size = UDim2.new(1, -8, 0, 34),
            LayoutOrder = nextOrder()
        })
        raw.Activated:Connect(function() log("Raw TextButton clicked") end)
    end)

    case("Raw TextBox", function()
        GUI.CreateTextBox(p, {
            PlaceholderText = "Raw TextBox",
            Text = "",
            Size = UDim2.new(1, -8, 0, 34),
            LayoutOrder = nextOrder()
        })
    end)

    case("Raw Scroll", function()
        local scroll = GUI.CreateScroll(p, {
            Size = UDim2.new(1, -8, 0, 90),
            CanvasSize = UDim2.fromOffset(0, 400),
            LayoutOrder = nextOrder()
        })

        for i = 1, 12 do
            GUI.CreateText(scroll, {
                Text = "Raw scroll row " .. i,
                Size = UDim2.new(1, 0, 0, 24),
                Position = UDim2.fromOffset(0, (i - 1) * 28),
                BackgroundTransparency = 1,
                TextColor3 = Color3.new(1, 1, 1)
            })
        end
    end)
end)

-- Systems: animation, themes, state, event, cleanup, registry, bounds

section("Systems", function(p)
    header(p, "Animation")

    local demo = case("Demo box", function()
        return GUI.CreateRoundedBox(p, {
            Size = UDim2.fromOffset(80, 40),
            BackgroundColor3 = Color3.fromRGB(60, 90, 200),
            BorderSizePixel = 0,
            LayoutOrder = nextOrder()
        }, 10)
    end)

    local big = false

    button(p, "Animate demo box", function()
        big = not big
        GUI.Animate(demo, {
            Size = big and UDim2.fromOffset(220, 40) or UDim2.fromOffset(80, 40),
            BackgroundColor3 = big and Color3.fromRGB(200, 90, 90) or Color3.fromRGB(60, 90, 200)
        }, {Duration = 0.5})
    end)

    button(p, "Toggle animations enabled", function()
        GUI.SetAnimationsEnabled(not GUI.AreAnimationsEnabled())
        log("Animations enabled", GUI.AreAnimationsEnabled())
    end)

    local speeds = {0.25, 1, 2}
    local speedIndex = 2

    button(p, "Cycle animation speed", function()
        speedIndex = speedIndex % #speeds + 1
        GUI.SetAnimationSpeed(speeds[speedIndex])
        log("Animation speed", GUI.GetAnimationSpeed())
    end)

    header(p, "Themes")

    button(p, "Cycle theme (affects new widgets)", function()
        local names = GUI.GetThemeNames()
        local nextName = names[1]

        for i, name in ipairs(names) do
            if name == GUI.GetActiveTheme() then
                nextName = names[i % #names + 1]
                break
            end
        end

        GUI.SetTheme(nextName)
        log("Theme", nextName)
    end)

    button(p, "Register + apply custom theme", function()
        GUI.RegisterTheme("MainTestTheme", {}, "Dark")
        GUI.SetTheme("MainTestTheme")
        log("Themes", table.concat(GUI.GetThemeNames(), ", "))
    end)

    button(p, "Back to Dark + remove custom theme", function()
        GUI.SetTheme("Dark")
        GUI.RemoveTheme("MainTestTheme")
        log("Themes", table.concat(GUI.GetThemeNames(), ", "))
    end)

    header(p, "State, Event, Cleanup")

    button(p, "Test State", function()
        check("State set/get/reset", function()
            local state = GUI.CreateState(0)
            state:Set(42)
            expect(state:Get() == 42, "Set/Get failed")
            state:Reset()
            expect(state:Get() == 0, "Reset failed")
            state:Destroy()
        end)
    end)

    button(p, "Test Event", function()
        check("Event fire/once", function()
            local event = GUI.CreateEvent()
            local received

            event:Once(function(value) received = value end)
            event:Fire(42)
            event:Fire(99)

            expect(received == 42, "Once should fire only the first time")
            event:Destroy()
        end)
    end)

    button(p, "Test Cleanup", function()
        check("Cleanup destroys instances", function()
            local cleanup = GUI.CreateCleanup()
            local frame = Instance.new("Frame")

            frame.Parent = screen
            cleanup:Add(frame)
            cleanup:Destroy()

            expect(frame.Parent == nil, "Frame still parented")
        end)
    end)

    header(p, "Registry and bounds")

    button(p, "Test registry (Register/Show/Hide/Remove)", function()
        check("Registry round trip", function()
            local extra = GUI.CreateManagedScreen({
                Name = "DawnMainTestRegistry",
                ResetOnSpawn = false
            })

            GUI.Register("MainTestScreen", extra, true)
            expect(GUI.Exists("MainTestScreen"), "Exists after Register")

            GUI.Hide("MainTestScreen")
            expect(not extra:IsVisible(), "Hide failed")

            GUI.Show("MainTestScreen")
            expect(extra:IsVisible(), "Show failed")

            GUI.Toggle("MainTestScreen")
            expect(not extra:IsVisible(), "Toggle failed")

            GUI.Remove("MainTestScreen", true)
            expect(not GUI.Exists("MainTestScreen"), "Remove failed")
        end)
    end)

    button(p, "Test bounds and clipping", function()
        check("GetBounds / SetClipping", function()
            local bounds = GUI.GetBounds(demo)
            expect(bounds ~= nil, "GetBounds returned nil")
            log("Bounds", tostring(bounds))
            GUI.SetClipping(demo, true)
            GUI.SetClipping(demo, false)
        end)
    end)
end)

-- Automated checks (Results tab button)

runChecks = function()
    log("Running automated checks...")

    check("Checkbox set/toggle", function()
        W.check:SetChecked(true)
        expect(W.check:GetChecked() == true, "SetChecked(true)")
        W.check:Uncheck()
        expect(W.check:GetChecked() == false, "Uncheck")
        W.check:Toggle()
        expect(W.check:GetChecked() == true, "Toggle")
    end)

    check("Switch on/off/toggle", function()
        W.switch:TurnOn()
        expect(W.switch:IsOn(), "TurnOn")
        W.switch:TurnOff()
        expect(not W.switch:IsOn(), "TurnOff")
        W.switch:Toggle()
        expect(W.switch:IsOn(), "Toggle")
    end)

    check("TextField set/clear/MaxLength", function()
        W.text:SetText("hello")
        expect(W.text:GetText() == "hello", "SetText")
        W.text:Clear()
        expect(W.text:GetText() == "", "Clear")
        W.text:SetText(string.rep("x", 30))
        expect(#W.text:GetText() <= 20, "MaxLength not enforced")
        W.text:Clear()
    end)

    check("NumberField clamps to range", function()
        W.number:SetRange(-10, 10)
        W.number:SetValue(999)
        expect(W.number:GetValue() == 10, "Max clamp")
        W.number:SetValue(-999)
        expect(W.number:GetValue() == -10, "Min clamp")
        W.number:SetValue(0)
        W.number:Increment()
        expect(W.number:GetValue() > 0, "Increment")
    end)

    check("Slider clamps and steps", function()
        W.slider:SetValue(500)
        expect(W.slider:GetValue() == 100, "Max clamp")
        W.slider:SetValue(25)
        expect(W.slider:GetValue() == 25, "SetValue")
    end)

    check("ProgressBar value/complete/empty/indeterminate", function()
        W.progress:SetValue(40)
        expect(W.progress:GetValue() == 40, "SetValue")
        W.progress:Complete()
        expect(W.progress:IsComplete(), "Complete")
        W.progress:Empty()
        expect(W.progress:IsEmpty(), "Empty")
        W.progress:SetIndeterminate(true)
        expect(W.progress:IsIndeterminate(), "Indeterminate on")
        W.progress:SetIndeterminate(false)
        expect(not W.progress:IsIndeterminate(), "Indeterminate off")
    end)

    check("Dropdown options and selection", function()
        W.drop:SetValue("b")
        expect(W.drop:GetValue() == "b", "SetValue")
        W.drop:ClearSelection()
        expect(W.drop:GetValue() == nil, "ClearSelection")
        W.drop:AddOption({Text = "Gamma", Value = "g"})
        expect(W.drop:HasOption("g"), "AddOption")
        W.drop:RemoveOption("g")
        expect(not W.drop:HasOption("g"), "RemoveOption")
    end)

    check("ColorPicker set/get", function()
        W.color:SetColor(Color3.fromRGB(255, 0, 0))
        local c = W.color:GetColor()
        expect(c.R > 0.99 and c.G < 0.01 and c.B < 0.01, "Color mismatch")
    end)

    check("Collapsible expand/collapse/toggle", function()
        W.collapse:Collapse()
        expect(W.collapse:IsCollapsed(), "Collapse")
        W.collapse:Expand()
        expect(W.collapse:IsExpanded(), "Expand")
        W.collapse:Toggle()
        expect(W.collapse:IsCollapsed(), "Toggle")
        W.collapse:Expand()
    end)

    check("TabPanel add/select/remove", function()
        W.nested:AddTab("Temp", {Text = "Temp"})
        expect(W.nested:HasTab("Temp"), "AddTab")
        W.nested:SelectTab("Temp")
        expect(W.nested:GetSelectedTab() == "Temp", "SelectTab (returns id?)")
        W.nested:RemoveTab("Temp")
        expect(not W.nested:HasTab("Temp"), "RemoveTab")
        W.nested:SelectTab("One")
    end)

    check("Keybind clear", function()
        W.key:Clear()
        expect(not W.key:HasBinding(), "Clear should remove the binding")
    end)

    check("ContextMenu has items", function()
        expect(W.menu:HasItem("first"), "HasItem first")
        expect(W.menu:HasItem("sub1"), "HasItem sub1 (submenu child)")
    end)

    check("Notifications count and dismiss", function()
        GUI.Notify(screen, {
            Title = "Check",
            Text = "Counting",
            Duration = 60,
            Placement = "TopRight"
        })
        expect(GUI.CountNotifications(screen, "TopRight") >= 1, "Count after Notify")
        GUI.DismissNotifications(screen, "TopRight", true)
    end)

    check("Dialogs count and close", function()
        GUI.Alert(screen, {Title = "Check", Text = "Counting", DestroyOnClose = true})
        expect(GUI.CountDialogs(screen) >= 1, "Count after Alert")
        GUI.CloseDialogs(screen, true)
        expect(GUI.CountDialogs(screen) == 0, "Count after CloseDialogs")
    end)

    check("Themes exist", function()
        local names = GUI.GetThemeNames()
        expect(#names > 0, "No themes")
        expect(type(GUI.GetTheme(GUI.GetActiveTheme())) == "table", "GetTheme")
    end)

    log("Automated checks finished")
end

watch(window, "OnClosed", "Main window", function()
    pcall(GUI.DestroyAll)
    pcall(function() screen:Destroy() end)
end)

tabs:SelectTab("Basic")
log("Main test ready: go through each tab, then run the automated checks on Results")

return GUI, screen, window
