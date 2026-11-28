local Bounds = {}
Bounds.__index = Bounds

function Bounds.new(x, y, width, height)
    return setmetatable({
        X = x or 0,
        Y = y or 0,
        Width = math.max(0, width or 0),
        Height = math.max(0, height or 0)
    }, Bounds)
end

function Bounds.FromInstance(instance)
    local position = instance.AbsolutePosition
    local size = instance.AbsoluteSize

    return Bounds.new(
        position.X,
        position.Y,
        size.X,
        size.Y
    )
end

function Bounds.FromVectors(position, size)
    return Bounds.new(
        position.X,
        position.Y,
        size.X,
        size.Y
    )
end

function Bounds:GetLeft()
    return self.X
end

function Bounds:GetRight()
    return self.X + self.Width
end

function Bounds:GetTop()
    return self.Y
end

function Bounds:GetBottom()
    return self.Y + self.Height
end

function Bounds:GetPosition()
    return Vector2.new(self.X, self.Y)
end

function Bounds:GetSize()
    return Vector2.new(self.Width, self.Height)
end

function Bounds:GetCenter()
    return Vector2.new(
        self.X + self.Width / 2,
        self.Y + self.Height / 2
    )
end

function Bounds:GetArea()
    return self.Width * self.Height
end

function Bounds:Contains(x, y)
    if typeof(x) == "Vector2" then
        x, y = x.X, x.Y
    end

    return x >= self:GetLeft()
        and x <= self:GetRight()
        and y >= self:GetTop()
        and y <= self:GetBottom()
end

function Bounds:ContainsBounds(other)
    return other:GetLeft() >= self:GetLeft()
        and other:GetRight() <= self:GetRight()
        and other:GetTop() >= self:GetTop()
        and other:GetBottom() <= self:GetBottom()
end

function Bounds:Intersects(other)
    return self:GetLeft() < other:GetRight()
        and self:GetRight() > other:GetLeft()
        and self:GetTop() < other:GetBottom()
        and self:GetBottom() > other:GetTop()
end

function Bounds:Intersection(other)
    if not self:Intersects(other) then
        return nil
    end

    local left = math.max(
        self:GetLeft(),
        other:GetLeft()
    )

    local top = math.max(
        self:GetTop(),
        other:GetTop()
    )

    local right = math.min(
        self:GetRight(),
        other:GetRight()
    )

    local bottom = math.min(
        self:GetBottom(),
        other:GetBottom()
    )

    return Bounds.new(
        left,
        top,
        right - left,
        bottom - top
    )
end

function Bounds:Union(other)
    local left = math.min(
        self:GetLeft(),
        other:GetLeft()
    )

    local top = math.min(
        self:GetTop(),
        other:GetTop()
    )

    local right = math.max(
        self:GetRight(),
        other:GetRight()
    )

    local bottom = math.max(
        self:GetBottom(),
        other:GetBottom()
    )

    return Bounds.new(
        left,
        top,
        right - left,
        bottom - top
    )
end

function Bounds:Translate(x, y)
    if typeof(x) == "Vector2" then
        x, y = x.X, x.Y
    end

    return Bounds.new(
        self.X + x,
        self.Y + y,
        self.Width,
        self.Height
    )
end

function Bounds:Resize(width, height)
    return Bounds.new(
        self.X,
        self.Y,
        width,
        height
    )
end

function Bounds:Expand(amount)
    return Bounds.new(
        self.X - amount,
        self.Y - amount,
        self.Width + amount * 2,
        self.Height + amount * 2
    )
end

function Bounds:Inset(amount)
    local x = math.min(amount, self.Width / 2)
    local y = math.min(amount, self.Height / 2)

    return Bounds.new(
        self.X + x,
        self.Y + y,
        self.Width - x * 2,
        self.Height - y * 2
    )
end

function Bounds:ClampPoint(x, y)
    if typeof(x) == "Vector2" then
        x, y = x.X, x.Y
    end

    return Vector2.new(
        math.clamp(x, self:GetLeft(), self:GetRight()),
        math.clamp(y, self:GetTop(), self:GetBottom())
    )
end

function Bounds:ClampWithin(container)
    local maxX = math.max(
        container.X,
        container:GetRight() - self.Width
    )

    local maxY = math.max(
        container.Y,
        container:GetBottom() - self.Height
    )

    return Bounds.new(
        math.clamp(self.X, container.X, maxX),
        math.clamp(self.Y, container.Y, maxY),
        self.Width,
        self.Height
    )
end

function Bounds:Clone()
    return Bounds.new(
        self.X,
        self.Y,
        self.Width,
        self.Height
    )
end

return Bounds
