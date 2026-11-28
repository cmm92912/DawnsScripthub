local Theme = {}

local themes = {}
local activeTheme = "Dark"

local function deepCopy(source)
    local result = {}

    for key, value in pairs(source) do
        if type(value) == "table" then
            result[key] = deepCopy(value)
        else
            result[key] = value
        end
    end

    return result
end

local function merge(base, overrides)
    local result = deepCopy(base)

    for key, value in pairs(overrides or {}) do
        if type(value) == "table"
            and type(result[key]) == "table" then

            result[key] = merge(result[key], value)
        else
            result[key] = value
        end
    end

    return result
end

themes.Dark = {
    Colors = {
        Background = Color3.fromRGB(20, 20, 24),
        Surface = Color3.fromRGB(30, 30, 36),
        SurfaceHover = Color3.fromRGB(42, 42, 50),
        SurfacePressed = Color3.fromRGB(50, 50, 60),

        Accent = Color3.fromRGB(110, 125, 255),
        AccentHover = Color3.fromRGB(135, 145, 255),

        Text = Color3.fromRGB(240, 240, 245),
        TextSecondary = Color3.fromRGB(165, 165, 180),
        TextDisabled = Color3.fromRGB(100, 100, 115),

        Border = Color3.fromRGB(60, 60, 72),

        Success = Color3.fromRGB(75, 200, 120),
        Warning = Color3.fromRGB(245, 185, 65),
        Error = Color3.fromRGB(235, 80, 80)
    },

    Typography = {
        Font = Enum.Font.Gotham,
        BoldFont = Enum.Font.GothamBold,

        Small = 12,
        Normal = 14,
        Large = 18,
        Title = 22
    },

    Dimensions = {
        CornerRadius = 6,
        BorderThickness = 1,
        Padding = 8,
        Spacing = 6,
        WidgetHeight = 32,
        TitleBarHeight = 36,
        ScrollbarThickness = 4
    },

    Animation = {
        Enabled = true,

        Fast = 0.1,
        Normal = 0.2,
        Slow = 0.35,

        EasingStyle = Enum.EasingStyle.Quad,
        EasingDirection = Enum.EasingDirection.Out
    },

    Widgets = {}
}

function Theme.Register(name, properties, baseName)
    assert(type(name) == "string", "Expected theme name")
    assert(type(properties) == "table", "Expected properties")

    local base = themes[baseName or "Dark"]

    assert(base, "Base theme does not exist")

    themes[name] = merge(base, properties)

    return Theme.Get(name)
end

function Theme.Exists(name)
    return themes[name] ~= nil
end

function Theme.Get(name)
    local selected = themes[name or activeTheme]

    assert(selected, "Theme does not exist")

    return deepCopy(selected)
end

function Theme.SetActive(name)
    assert(themes[name], "Theme does not exist")

    activeTheme = name
end

function Theme.GetActive()
    return activeTheme
end

function Theme.GetNames()
    local names = {}

    for name in pairs(themes) do
        table.insert(names, name)
    end

    table.sort(names)

    return names
end

function Theme.Remove(name)
    if name == "Dark" then
        return false
    end

    if not themes[name] then
        return false
    end

    themes[name] = nil

    if activeTheme == name then
        activeTheme = "Dark"
    end

    return true
end

function Theme.Resolve(widgetType, overrides, themeName)
    local resolved = Theme.Get(themeName)

    local widgetOverrides = resolved.Widgets[widgetType]

    resolved.Widgets = nil

    if widgetOverrides then
        resolved = merge(resolved, widgetOverrides)
    end

    return merge(resolved, overrides)
end

return Theme
