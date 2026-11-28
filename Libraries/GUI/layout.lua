local Layout = {}

local function unwrap(instance)
    if type(instance) == "table" then
        return instance:GetInstance()
    end

    return instance
end

local function toUDim(value)
    if typeof(value) == "UDim" then
        return value
    end

    return UDim.new(0, value or 0)
end

local function toUDim2(value)
    if typeof(value) == "UDim2" then
        return value
    end

    if typeof(value) == "Vector2" then
        return UDim2.fromOffset(value.X, value.Y)
    end

    return UDim2.fromOffset(value or 0, value or 0)
end

local function getOrCreate(parent, className, name)
    parent = unwrap(parent)

    local instance = parent:FindFirstChild(name)

    if instance and not instance:IsA(className) then
        instance:Destroy()
        instance = nil
    end

    if not instance then
        instance = Instance.new(className)
        instance.Name = name
        instance.Parent = parent
    end

    return instance
end

function Layout.Remove(parent)
    parent = unwrap(parent)

    local instance = parent:FindFirstChild("DawnLayout")

    if instance then
        instance:Destroy()
        return true
    end

    return false
end

function Layout.List(parent, options)
    options = options or {}

    local instance = getOrCreate(
        parent,
        "UIListLayout",
        "DawnLayout"
    )

    instance.FillDirection =
        options.Direction or Enum.FillDirection.Vertical

    instance.HorizontalAlignment =
        options.HorizontalAlignment
        or Enum.HorizontalAlignment.Left

    instance.VerticalAlignment =
        options.VerticalAlignment
        or Enum.VerticalAlignment.Top

    instance.SortOrder =
        options.SortOrder or Enum.SortOrder.LayoutOrder

    instance.Padding = toUDim(options.Spacing or 6)

    instance.Wraps = options.Wraps == true

    return instance
end

function Layout.Vertical(parent, options)
    options = table.clone(options or {})
    options.Direction = Enum.FillDirection.Vertical

    return Layout.List(parent, options)
end

function Layout.Horizontal(parent, options)
    options = table.clone(options or {})
    options.Direction = Enum.FillDirection.Horizontal

    return Layout.List(parent, options)
end

function Layout.Grid(parent, options)
    options = options or {}

    local instance = getOrCreate(
        parent,
        "UIGridLayout",
        "DawnLayout"
    )

    instance.CellSize =
        toUDim2(options.CellSize or Vector2.new(100, 32))

    instance.CellPadding =
        toUDim2(options.Spacing or 6)

    instance.FillDirection =
        options.Direction or Enum.FillDirection.Horizontal

    instance.FillDirectionMaxCells =
        options.MaxCells or 0

    instance.HorizontalAlignment =
        options.HorizontalAlignment
        or Enum.HorizontalAlignment.Left

    instance.VerticalAlignment =
        options.VerticalAlignment
        or Enum.VerticalAlignment.Top

    instance.StartCorner =
        options.StartCorner
        or Enum.StartCorner.TopLeft

    instance.SortOrder =
        options.SortOrder or Enum.SortOrder.LayoutOrder

    return instance
end

function Layout.Padding(parent, options)
    if type(options) == "number"
        or typeof(options) == "UDim" then

        options = {
            All = options
        }
    end

    options = options or {}

    local instance = getOrCreate(
        parent,
        "UIPadding",
        "DawnPadding"
    )

    local all = options.All or 0

    instance.PaddingTop =
        toUDim(options.Top or options.Vertical or all)

    instance.PaddingBottom =
        toUDim(options.Bottom or options.Vertical or all)

    instance.PaddingLeft =
        toUDim(options.Left or options.Horizontal or all)

    instance.PaddingRight =
        toUDim(options.Right or options.Horizontal or all)

    return instance
end

function Layout.RemovePadding(parent)
    parent = unwrap(parent)

    local instance = parent:FindFirstChild("DawnPadding")

    if instance then
        instance:Destroy()
        return true
    end

    return false
end

function Layout.AutoSize(instance, direction)
    instance = unwrap(instance)

    instance.AutomaticSize =
        direction or Enum.AutomaticSize.Y

    return instance
end

function Layout.AutoCanvas(instance, direction)
    instance = unwrap(instance)

    assert(
        instance:IsA("ScrollingFrame"),
        "Expected a ScrollingFrame"
    )

    instance.CanvasSize = UDim2.fromOffset(0, 0)

    instance.AutomaticCanvasSize =
        direction or Enum.AutomaticSize.Y

    return instance
end

function Layout.GetContentSize(parent)
    parent = unwrap(parent)

    local instance = parent:FindFirstChild("DawnLayout")

    if instance and instance:IsA("UIGridStyleLayout") then
        return instance.AbsoluteContentSize
    end

    return Vector2.zero
end

function Layout.SetOrder(instance, order)
    instance = unwrap(instance)
    instance.LayoutOrder = order

    return instance
end

function Layout.SizeConstraint(parent, minimum, maximum)
    local instance = getOrCreate(
        parent,
        "UISizeConstraint",
        "DawnSizeConstraint"
    )

    instance.MinSize = minimum or Vector2.zero
    instance.MaxSize = maximum or Vector2.new(math.huge, math.huge)

    return instance
end

function Layout.AspectRatio(parent, ratio, dominantAxis)
    local instance = getOrCreate(
        parent,
        "UIAspectRatioConstraint",
        "DawnAspectRatio"
    )

    instance.AspectRatio = ratio

    instance.DominantAxis =
        dominantAxis or Enum.DominantAxis.Width

    return instance
end

return Layout
