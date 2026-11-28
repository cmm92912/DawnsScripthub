local TweenService = game:GetService("TweenService")

local Animation = {}

local activeTweens = setmetatable({}, {
    __mode = "k"
})

local enabled = true
local speed = 1

function Animation.SetEnabled(value)
    enabled = value == true
end

function Animation.IsEnabled()
    return enabled
end

function Animation.SetSpeed(value)
    assert(type(value) == "number" and value > 0,
        "Animation speed must be positive")

    speed = value
end

function Animation.GetSpeed()
    return speed
end

function Animation.Cancel(instance, channel)
    local channels = activeTweens[instance]

    if not channels then
        return
    end

    channel = channel or "Default"

    local tween = channels[channel]

    if tween then
        channels[channel] = nil
        tween:Cancel()
        tween:Destroy()
    end

    if next(channels) == nil then
        activeTweens[instance] = nil
    end
end

function Animation.CancelAll(instance)
    local channels = activeTweens[instance]

    if not channels then
        return
    end

    activeTweens[instance] = nil

    for _, tween in pairs(channels) do
        tween:Cancel()
        tween:Destroy()
    end
end

function Animation.IsPlaying(instance, channel)
    local channels = activeTweens[instance]

    if not channels then
        return false
    end

    local tween = channels[channel or "Default"]

    return tween ~= nil
        and tween.PlaybackState == Enum.PlaybackState.Playing
end

function Animation.Play(instance, properties, options)
    options = options or {}

    local channel = options.Channel or "Default"
    local duration = options.Duration or 0.2

    Animation.Cancel(instance, channel)

    if not enabled or duration <= 0 then
        for property, value in pairs(properties) do
            instance[property] = value
        end

        if options.OnComplete then
            options.OnComplete()
        end

        return nil
    end

    local info = TweenInfo.new(
        duration / speed,
        options.EasingStyle or Enum.EasingStyle.Quad,
        options.EasingDirection or Enum.EasingDirection.Out,
        options.RepeatCount or 0,
        options.Reverses or false,
        (options.Delay or 0) / speed
    )

    local tween = TweenService:Create(
        instance,
        info,
        properties
    )

    local channels = activeTweens[instance]

    if not channels then
        channels = {}
        activeTweens[instance] = channels
    end

    channels[channel] = tween

    tween.Completed:Once(function(state)
        local current = activeTweens[instance]

        if current and current[channel] == tween then
            current[channel] = nil

            if next(current) == nil then
                activeTweens[instance] = nil
            end

            tween:Destroy()

            if state == Enum.PlaybackState.Completed
                and options.OnComplete then

                options.OnComplete()
            end
        end
    end)

    tween:Play()

    return tween
end

return Animation
