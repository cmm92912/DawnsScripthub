local Clipping = {}

local function unwrap(component)
    if type(component) == "table" then
        return component:GetInstance()
    end

    return component
end

function Clipping.Set(component, enabled)
    local instance = unwrap(component)

    instance.ClipsDescendants = enabled == true

    return component
end

function Clipping.Enable(component)
    return Clipping.Set(component, true)
end

function Clipping.Disable(component)
    return Clipping.Set(component, false)
end

function Clipping.IsEnabled(component)
    return unwrap(component).ClipsDescendants
end

function Clipping.GetAncestors(component)
    local instance = unwrap(component)
    local ancestors = {}

    local parent = instance.Parent

    while parent do
        if parent:IsA("GuiObject")
            and parent.ClipsDescendants then

            table.insert(ancestors, parent)
        end

        parent = parent.Parent
    end

    return ancestors
end

function Clipping.GetVisibleBounds(component)
    local instance = unwrap(component)

    if not instance.Visible then
        return nil
    end

    local position = instance.AbsolutePosition
    local size = instance.AbsoluteSize

    local left = position.X
    local top = position.Y
    local right = position.X + size.X
    local bottom = position.Y + size.Y

    local parent = instance.Parent

    while parent do
        if parent:IsA("LayerCollector")
            and not parent.Enabled then

            return nil
        end

        if parent:IsA("GuiObject") then
            if not parent.Visible then
                return nil
            end

            if parent.ClipsDescendants then
                local parentPosition = parent.AbsolutePosition
                local parentSize = parent.AbsoluteSize

                left = math.max(left, parentPosition.X)
                top = math.max(top, parentPosition.Y)

                right = math.min(
                    right,
                    parentPosition.X + parentSize.X
                )

                bottom = math.min(
                    bottom,
                    parentPosition.Y + parentSize.Y
                )

                if right <= left or bottom <= top then
                    return nil
                end
            end
        end

        parent = parent.Parent
    end

    if right <= left or bottom <= top then
        return nil
    end

    return {
        X = left,
        Y = top,
        Width = right - left,
        Height = bottom - top
    }
end

function Clipping.IsVisible(component)
    return Clipping.GetVisibleBounds(component) ~= nil
end

function Clipping.IsFullyVisible(component)
    local instance = unwrap(component)
    local bounds = Clipping.GetVisibleBounds(instance)

    if not bounds then
        return false
    end

    local size = instance.AbsoluteSize

    return bounds.Width >= size.X
        and bounds.Height >= size.Y
end

function Clipping.IsClipped(component)
    return not Clipping.IsFullyVisible(component)
end

function Clipping.ContainsPoint(component, x, y)
    if typeof(x) == "Vector2" then
        x, y = x.X, x.Y
    end

    local bounds = Clipping.GetVisibleBounds(component)

    if not bounds then
        return false
    end

    return x >= bounds.X
        and x < bounds.X + bounds.Width
        and y >= bounds.Y
        and y < bounds.Y + bounds.Height
end

function Clipping.GetVisibleFraction(component)
    local instance = unwrap(component)
    local bounds = Clipping.GetVisibleBounds(instance)

    if not bounds then
        return 0
    end

    local size = instance.AbsoluteSize
    local totalArea = size.X * size.Y

    if totalArea <= 0 then
        return 0
    end

    return math.clamp(
        (bounds.Width * bounds.Height) / totalArea,
        0,
        1
    )
end

return Clipping
