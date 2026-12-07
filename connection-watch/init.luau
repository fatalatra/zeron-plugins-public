--!nonstrict
local zeron = require("./zeron")("connection-watch")
local Tooltip = require("@ds/tooltip")
local BOOT = [[
from pathlib import Path
import runpy
runpy.run_path(str(Path.home() / ".zeron/plugins/connection-watch/probe.py"), run_name="__main__")
]]

local function ago(at, now)
    local n = math.max(0, now - at)
    if n < 60 then return tostring(n) .. " сек назад" end
    if n < 3600 then return tostring(math.floor(n / 60)) .. " мин назад" end
    return tostring(math.floor(n / 3600)) .. " ч назад"
end

local COLORS = {
    dark = { success = "#72E0A5", warning = "#FFDC72", danger = "#FF8C97", neutral = "#A8B5C8" },
    light = { success = "#1C7950", warning = "#8A5400", danger = "#AD324A", neutral = "#586B84" },
}

local function connection_dot()
    local appearance = zeron.live("appearance")
    local data = ui.use_state(nil)
    local busy = false
    local clock = ui.use_state(os.time())
    local attempted = 0

    local function poll()
        if busy or not zeron.window(true).shown or os.time() - attempted < 30 then return end
        attempted = os.time()
        busy = true
        local old = data:peek()
        zeron.run("python3", { "-B", "-c", BOOT }, {
            stdin = ui.json.encode({ cursor = if old then old.cursor else {} }), timeout = 8,
        }):after(function(result)
            busy = false
            clock:set(os.time())
            local ok, found = pcall(ui.json.decode, result.stdout or "")
            if result.status == 0 and ok and type(found) == "table" and found.checked_at then
                data:set(found)
            else
                data:set(nil)
            end
        end, function()
            busy = false
            data:set(nil)
        end)
    end

    ui.effect(function()
        if zeron.window().shown then poll() end
    end)
    ui.every(30000, function()
        clock:set(os.time())
        poll()
    end)

    local function fresh()
        local d = data:get()
        return d ~= nil and clock:get() - (d.checked_at or 0) <= 75
    end
    local function ink()
        local colors = if appearance() == "light" then COLORS.light else COLORS.dark
        local tone = if fresh() then data:get().tone else "neutral"
        return colors[tone] or colors.neutral
    end
    local function description()
        if not fresh() then return "Связь Zeron: нет свежих данных.\nПроверка раз в 30 секунд при видимом окне." end
        local d = data:get()
        local text = if d.tone == "success" then "Синхронизация Zeron: подключена." else (d.headline or "Состояние связи неизвестно") .. "."
        text ..= "\nПроверено " .. ago(d.checked_at, clock:get()) .. ".\nСоединение модели не проверяется."
        if d.event and clock:get() - d.event.at <= 120 then
            text ..= "\n" .. d.event.provider .. ": сетевой сбой " .. ago(d.event.at, clock:get()) .. "."
        end
        return text
    end

    return ui.row {
        id = "connection-watch-dot", w = 24, h = 24, shrink = 0,
        items = "center", justify = "center", pointer_events = "auto",
        label = description, role = "img",
        tooltip = Tooltip { description },
        tooltip_placement = { side = "bottom", align = "end", offset = 6 },
        ui.div {
            w = 18, h = 18, shrink = 0, items = "center", justify = "center",
            rounded = "$radius.full",
            bg = function() return ink() .. "2B" end,
            ui.div { w = 10, h = 10, shrink = 0, rounded = "$radius.full", bg = ink },
        },
    }
end

zeron.place { at = "#sidebar-connection-anchor", after = connection_dot }

zeron.place {
    at = "#sidebar",
    before = function()
        if zeron.context("sidebar_connection_in_header") == true then
            return ui.div { hidden = true }
        end
        return connection_dot()
    end,
}
