-- Isolated contract test: no Zeron IPC, no real process, no live template.
local states, timers, builds, calls = {}, {}, {}, 0
local sample = { checked_at = os.time(), tone = "success", headline = "подключено", cursor = {} }
local visible = true
local in_header = true
local appearance = "dark"
local function state(initial)
    local value = initial
    local s = {get = function() return value end, peek = function() return value end, set = function(_, v) value = v end}
    table.insert(states, s)
    return s
end
local function node(kind, props)
    assert(type(props) == "table")
    assert(type(props.tooltip) ~= "function", "tooltip must not receive a function")
    props.kind = kind
    return props
end
local fake = {
    place = function(spec)
        assert(spec.at == "#sidebar" or spec.at == "#sidebar-connection-anchor")
        builds[spec.at] = spec.before or spec.after
    end,
    context = function(name)
        assert(name == "sidebar_connection_in_header")
        return in_header
    end,
    live = function(name)
        assert(name == "appearance")
        return function() return appearance end
    end,
    window = function() return {shown = visible} end,
    run = function(program, args, opts)
        assert(program == "python3" and args[1] == "-B" and opts.timeout == 8)
        calls += 1
        return {after = function(_, ok) ok({status = 0, stdout = "sample"}) end}
    end,
}
local env = getfenv()
local realRequire = require
env.require = function(name)
    if name == "./zeron" then return function() return fake end end
    if name == "@ds/tooltip" then
        return function(props) return {kind = "tooltip", framed = true, max_w = 320, text = props[1]} end
    end
    return realRequire(name)
end
env.ui = {
    use_state = state,
    effect = function(fn) fn() end,
    every = function(ms, fn) assert(ms == 30000); table.insert(timers, fn) end,
    json = {encode = function() return "{}" end, decode = function() return sample end},
    div = function(p) return node("div", p) end,
    row = function(p) return node("row", p) end,
    text = function(p) return node("text", p) end,
}
-- @PLUGIN_CODE@
assert(builds["#sidebar"]().hidden and calls == 0)
local root = builds["#sidebar-connection-anchor"]()
local halo, dot = root[1], root[1][1]
assert(root.id == "connection-watch-dot" and root.h == 24 and root.w == 24)
assert(halo.w == 18 and dot.w == 10 and dot.h == 10)
assert(root.tooltip.framed and root.tooltip.max_w == 320, "reactive tooltip must use the native framed component")
assert(calls == 1 and #timers == 1)
assert(dot.bg() == "#72E0A5" and halo.bg() == "#72E0A52B")
for tone, color in {warning = "#FFDC72", danger = "#FF8C97", neutral = "#A8B5C8"} do
    states[1]:set({checked_at = os.time(), tone = tone, headline = "test"})
    assert(dot.bg() == color)
    assert(type(root.tooltip.text()) == "string")
end
states[1]:set({checked_at = os.time() - 100, tone = "success"})
assert(dot.bg() == "#A8B5C8", "stale success must be grey")
appearance = "light"
states[1]:set({checked_at = os.time(), tone = "warning", headline = "test"})
assert(dot.bg() == "#8A5400")
states[1]:set(nil)
assert(dot.bg() == "#586B84")
visible = false
timers[1]()
assert(calls == 1, "hidden window must not run a check")
visible = true
timers[1]()
assert(calls == 1, "checks must not repeat inside 30 seconds")
in_header = false
assert(builds["#sidebar"]().id == "connection-watch-dot")
print("UI smoke passed: header and fallback placement, contrast, tooltip, hidden window and throttling")
