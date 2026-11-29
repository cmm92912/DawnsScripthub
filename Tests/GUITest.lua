-- Dawn's Scriptbase | Tests/GUITest.lua
-- GUI showcase. Supply the modules from a trusted, authorized test harness.
-- This file returns a function accepting the flat dependency table and initializer.
-- Dawn's Scriptbase | Tests/GUITest.lua

local root = script.Parent.Parent
local folder = root.Libraries.GUI

local Dependencies = {}

local function registerModules(directory)
    for _, module in ipairs(directory:GetChildren()) do
        if module:IsA("ModuleScript") and module.Name ~= "init" then
            Dependencies[module.Name] = require(module)
        elseif module:IsA("Folder") then
            registerModules(module)
        end
    end
end

registerModules(folder)

local Initialize = require(folder.init)
    local GUI = Initialize(Dependencies)
    local screen = GUI.CreateScreen({Name = "DawnGUITest", ResetOnSpawn = false})
    local window = GUI.CreateWindow(screen, {
        Title = "Dawn's GUI Test", Size = UDim2.fromOffset(620, 510),
        Centered = true, DestroyOnClose = true
    })
    local content = window:GetContent()
    local tabs = GUI.CreateTabPanel(content, {
        Size = UDim2.new(1, 0, 1, -44), TabWidth = 100, LayoutOrder = 1
    })
    local status = GUI.CreateLabel(content, {
        Text = "Ready", Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 2
    })
    local function log(message, ...)
        local parts = {message}
        for i = 1, select('#', ...) do
            parts[#parts + 1] = tostring(select(i, ...))
        end
        local line = table.concat(parts, " | ")
        print("[Dawn GUI Test] " .. line)
        status:SetText(line)
    end
    local function attempt(name, callback)
        local ok, result = pcall(callback)
        if not ok then warn("[Dawn GUI Test] " .. name .. ": " .. tostring(result)) end
        return ok, result
    end
    local function watch(widget, event, name, callback)
        if widget[event] then
            widget[event]:Connect(function(...)
                log(name .. "." .. event, ...)
                if callback then attempt(name, function() callback() end) end
            end)
        end
    end
    local order = 0
    local function make(kind, parent, options, height)
        order += 1
        options = options or {}
        options.LayoutOrder = order
        options.Size = options.Size or UDim2.new(1, -8, 0, height or 34)
        return GUI.CreateWidget(kind, parent, options)
    end
    local function button(parent, text, callback)
        local b = make("Button", parent, {Text = text})
        watch(b, "OnClick", text, callback)
        return b
    end
    local function section(id, build)
        tabs:AddTab(id, {Text = id, Scrollable = true})
        attempt(id, function() build(tabs:GetTabPage(id)) end)
    end
    section("Basic", function(p)
        local label = make("Label", p, {Text = "Click counter: 0"})
        local count = 0
        local b = button(p, "Click me (right-click also works)", function()
            count += 1
            label:SetText("Click counter: " .. count)
        end)
        watch(b, "OnRightClick", "Button")
        local check = make("Checkbox", p, {Text = "Checkbox", Checked = false})
        watch(check, "OnChanged", "Checkbox")
        local switch = make("Switch", p, {Text = "Switch", Value = true})
        watch(switch, "OnChanged", "Switch")
        button(p, "Toggle button enabled", function() b:SetEnabled(not b.Enabled) end)
        button(p, "Reset controls", function() count = 0; label:SetText("Click counter: 0"); check:Reset(); switch:Reset() end)
    end)
    section("Inputs", function(p)
        local text = make("TextField", p, {Placeholder = "Type here and press Enter", MaxLength = 40})
        watch(text, "OnChanged", "TextField"); watch(text, "OnSubmitted", "TextField")
        local number = make("NumberField", p, {Min = -10, Max = 10, Step = 0.5, Precision = 1, Value = 0, ShowButtons = true})
        watch(number, "OnChanged", "NumberField")
        local slider = make("Slider", p, {Text = "Progress", Min = 0, Max = 100, Value = 50, Step = 5, Suffix = "%"}, 48)
        local progress = make("ProgressBar", p, {Min = 0, Max = 100, Value = 50})
        watch(slider, "OnChanged", "Slider", function() progress:SetValue(slider:GetValue()) end)
        button(p, "Toggle indeterminate progress", function() progress:SetIndeterminate(not progress:IsIndeterminate()) end)
        local drop = make("Dropdown", p, {Options = {{Text = "Alpha", Value = "a"}, {Text = "Beta", Value = "b"}, {Text = "Disabled", Value = "c", Enabled = false}}, Value = "a"})
        watch(drop, "OnChanged", "Dropdown")
        local color = make("ColorPicker", p, {Text = "Pick a color", Value = Color3.fromRGB(90, 140, 230)})
        watch(color, "OnChanged", "ColorPicker")
        local key = make("KeybindSelector", p, {Text = "Choose a key", AllowModifiers = true})
        watch(key, "OnChanged", "KeybindSelector")
        button(p, "Reset inputs", function() text:Reset(); number:Reset(); slider:Reset(); drop:Reset(); color:Reset(); key:Reset() end)
    end)
    section("Containers", function(p)
        local collapse = make("Collapsible", p, {Text = "Expand / collapse", Expanded = true, AutomaticHeight = true})
        make("Label", collapse:GetContent(), {Text = "Nested label"})
        button(collapse:GetContent(), "Nested button", function() log("Nested button works") end)
        watch(collapse, "OnChanged", "Collapsible")
        local scroll = make("ScrollPanel", p, {AutomaticCanvas = true}, 160)
        for i = 1, 15 do make("Label", scroll:GetInstance(), {Text = "Scroll item " .. i}, 25) end
        button(p, "Scroll to bottom", function() scroll:ScrollToBottom(true) end)
        button(p, "Scroll to top", function() scroll:ScrollToTop(true) end)
        button(p, "Open second window", function()
            local w = GUI.CreateWindow(screen, {Title = "Window test", Size = UDim2.fromOffset(320, 220), Centered = true, DestroyOnClose = true})
            make("Label", w:GetContent(), {Text = "Drag, resize, minimize or maximize."})
            watch(w, "OnResizeEnded", "Window"); watch(w, "OnDragEnded", "Window")
        end)
    end)
    section("Overlays", function(p)
        local target = button(p, "Hover here for tooltip", function() end)
        GUI.CreateTooltip(screen, {Target = target, Text = "Tooltip test", Delay = 0.4})
        button(p, "Show notification", function() GUI.Notify(screen, {Title = "Test notification", Text = "Hover to pause", Duration = 5, ShowProgress = true}) end)
        button(p, "Show alert", function() GUI.Alert(screen, {Title = "Alert test", Text = "Press OK", DestroyOnClose = true}) end)
        button(p, "Show confirmation", function()
            local d = GUI.Confirm(screen, {Title = "Confirmation test", Text = "Choose either response", DestroyOnClose = true})
            watch(d, "OnClosed", "Dialog")
        end)
        local menuTarget = button(p, "Open context menu", function() end)
        local menu = GUI.CreateContextMenu(screen, {Target = menuTarget, Items = {{Id = "first", Text = "First action", Callback = function() log("First action") end}, {Id = "second", Text = "Second action", Callback = function() log("Second action") end}}})
        watch(menuTarget, "OnClick", "Context menu", function() menu:OpenAtCursor() end)
        watch(menu, "OnItemSelected", "ContextMenu")
    end)
    section("Systems", function(p)
        button(p, "Toggle animations", function() GUI.SetAnimationsEnabled(not GUI.AreAnimationsEnabled()); log("Animations", GUI.AreAnimationsEnabled()) end)
        button(p, "Test state", function()
            local state = GUI.CreateState(0)
            state:Set(42); assert(state:Get() == 42); state:Reset(); assert(state:Get() == 0); state:Destroy(); log("State PASS")
        end)
        button(p, "Test event", function()
            local event = GUI.CreateEvent()
            event:Once(function(value) log("Event received", value); event:Destroy() end)
            event:Fire(42)
        end)
        button(p, "Test cleanup", function()
            local cleanup = GUI.CreateCleanup()
            local frame = Instance.new("Frame")
            frame.Parent = screen; cleanup:Add(frame); cleanup:Destroy(); assert(frame.Parent == nil); log("Cleanup PASS")
        end)
        button(p, "Cycle theme", function()
            local names = GUI.GetThemeNames()
            local name = names[1]
            for i, n in ipairs(names) do if n == GUI.GetActiveTheme() then name = names[i % #names + 1]; break end end
            if name then GUI.SetTheme(name); log("Theme for new widgets", name) end
        end)
    end)
    tabs:SelectTab("Basic")
    log("Showcase ready; see console for any construction errors")
    return GUI, screen, window
