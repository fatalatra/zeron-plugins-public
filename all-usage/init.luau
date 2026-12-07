local zeron = require("./zeron")("all-usage")
local Button = require("@ds/button")
local HoverCard = require("@ds/hover_card")
local Icon = require("@ds/icon")
local Text = require("@ds/text")
local enabled = zeron.setting("show")
local interval = zeron.setting("refresh")
local refresh = ui.state("all-usage.refresh", 0)
local BOOT = [[
from pathlib import Path
import runpy
runpy.run_path(str(Path.home() / ".zeron/plugins/all-usage/usage.py"), run_name="__main__")
]]

local function remaining_color(left)
    return if left == nil then "$text.tertiary" elseif left <= 10 then "$danger" elseif left <= 25 then "$warning" else "$palette.teal.400"
end

local function percent(left)
    return if left == nil then "—" else tostring(left) .. "%"
end

local function bar(label, left, color)
    return ui.canvas { w_full = true, h = 4, label = label .. " remaining",
        draw = function(c, w, h)
            c:rect(0, 0, w, h, "$zeron.switch.track", h / 2)
            local fraction = math.clamp(left / 100, 0, 1)
            if fraction > 0 then c:rect(0, 0, math.max(h, w * fraction), h, color, h / 2) end
        end,
    }
end

local function account_block(a)
    return ui.column { w_full = true, gap = "$space.2",
        ui.row { w_full = true, items = "baseline", gap = "$space.2",
            Text { a.name or a.harness, style = "label", truncate = true },
            ui.text { if a.plan and a.plan ~= "" then a.plan else "", grow = 1, min_w = 0,
                text_size = 10, color = "$text.tertiary", truncate = true },
            ui.show(a.stale == true and #(a.windows or {}) > 0, ui.text { "Cached", text_size = 9, color = "$warning" }),
        },
        ui.show(#(a.windows or {}) == 0, ui.text {
            if a.note and a.note ~= "" then a.note else "No usage limits reported for this account.",
            text_size = 10, color = "$text.tertiary", wrap = true,
        }),
        ui.column { w_full = true, gap = "$space.2",
            table.unpack((function()
                local out = {}
                for _, w in a.windows or {} do
                    local color = remaining_color(w.left)
                    table.insert(out, ui.column { w_full = true, gap = 4,
                        ui.row { w_full = true, items = "baseline", gap = "$space.2",
                            ui.text { w.label or "Usage", grow = 1, min_w = 0, text_size = "$font.size.xs", color = "$text.secondary" },
                            ui.text { percent(w.left), tabular = true, text_size = "$font.size.sm",
                                weight = "$font.weight.semibold", color = "$text.primary" },
                            ui.text { if w.resetText then "· " .. w.resetText else "", text_size = 10, tabular = true, color = "$text.tertiary" },
                        },
                        bar(w.label or "Usage", w.left, color),
                    })
                end
                return out
            end)()),
        },
    }
end

local function usage_card(data, busy)
    local accounts = ui.computed(function()
        local d = data:get()
        return if d then d.accounts or {} else {}
    end)
    return HoverCard.Card {
        id = "all-usage-hover", w = 340, p = "$space.4", gap = "$space.4",
        ui.row { w_full = true, items = "center", gap = "$space.2",
            ui.row { color = "$text.secondary", Icon { name = "wallet", size = 18 } },
            Text { "Usage of all accounts", style = "label", grow = 1 },
        },
        ui.each(accounts, function(a)
            return account_block(a)
        end, { w_full = true, gap = "$space.4", key = function(a) return a.harness end }),
        ui.show(function() return #accounts:get() == 0 end,
            Text { function()
                local d = data:get()
                return if busy:get() then "Checking account usage…" elseif d and d.error then d.error else "No signed-in accounts reported."
            end, style = "caption", tone = "secondary", wrap = true }),
        ui.column { w_full = true, gap = "$space.2",
            ui.div { w_full = true, h = 1, bg = "$border.subtle" },
            ui.row { w_full = true, gap = "$space.2",
                ui.text { function()
                    local d = data:get()
                    return if busy:get() then "Refreshing…" elseif d and d.updatedText then "Updated " .. d.updatedText else "Account usage"
                end, grow = 1, min_w = 0, text_size = 10, color = "$text.tertiary", tabular = true },
                ui.text { "Click to refresh", shrink = 0, text_size = 10, color = "$text.tertiary" },
            },
        },
    }
end

ui.command {
    id = "refresh", title = "Refresh usage of all accounts", menu = "All Usage",
    run = function() refresh:set(refresh:peek() + 1) end,
}

zeron.place {
    at = "#composer-toolbar",
    after = function()
        local footer = zeron.live("liquid_edge_footer")
        local data = ui.use_state(nil)
        local busy = ui.use_state(false)
        local attempted = 0

        local function poll(force)
            if busy:peek() or enabled:peek() == false or not zeron.window(true).shown then return end
            busy:set(true)
            if force then attempted = ui.now() end
            zeron.run("python3", { "-c", BOOT }, {
                stdin = ui.json.encode({ force = force == true }),
                timeout = 40,
            }):after(function(result)
                busy:set(false)
                local ok, found = pcall(ui.json.decode, result.stdout or "")
                if result.status == 0 and ok and type(found) == "table" then
                    data:set(found)
                elseif not data:peek() then
                    data:set({ accounts = {}, error = "Could not read account usage from Zeron." })
                end
            end, function(_err)
                busy:set(false)
                if not data:peek() then
                    data:set({ accounts = {}, error = "Allow this plugin’s permissions in Settings → Plugins." })
                end
            end)
        end

        ui.effect(function()
            if enabled:get() ~= false then poll(false) end
        end)
        ui.effect(function()
            if refresh:get() > 0 then poll(true) end
        end)
        ui.every(30000, function()
            if ui.now() - attempted >= (interval:peek() or 5) * 60000 then poll(true) end
        end)

        local shown = ui.computed(function()
            local d = data:get()
            return if d then d.accounts or {} else {}
        end)
        local mode = ui.computed(function()
            local frame = footer()
            if type(frame) ~= "table" or frame.styled ~= true then return "plain" end
            local required = 38
            for _, account in shown:get() do
                local name = tostring(account.name or account.harness or "")
                required += math.min(59, #name * 7) + (if account.left == nil then 35 else 74)
            end
            return if (frame.width or 0) >= required then "glass" else "compact"
        end)

        local function meter(a, glass)
            local color = if a.stale and a.left ~= nil then "$text.secondary" else remaining_color(a.left)
            local size = if glass then 11 else 10
            return ui.row {
                items = "center", gap = if glass then 6 else 4,
                ui.text { a.name or a.harness, text_size = size, color = "$text.secondary", max_w = if glass then 59 else nil, truncate = glass },
                ui.text { percent(a.left), text_size = size, weight = if glass then "$font.weight.semibold" else nil, tabular = true, color = color },
                if glass and a.left ~= nil then ui.div {
                    w = 14, h = 3, rounded = "$radius.full", overflow = "hidden",
                    bg = "$zeron.composer.footer.divider",
                    ui.div { w = `{math.clamp(a.left, 0, 100)}%`, h_full = true, rounded = "$radius.full", bg = color },
                } else nil,
            }
        end

        return ui.show(function() return enabled:get() ~= false end, ui.row {
            id = "all-usage-meter", items = "center", gap = "$space.1", shrink = 0,
            ui.presence(mode, function(layout)
                local glass = layout ~= "plain"
                local compact = layout == "compact"
                return ui.row {
                    relative = true, w_full = glass,
                    pl = if glass then 10 else nil,
                    if glass then ui.div {
                        absolute = true, left = 12, right = 12, top = 0, h = 1,
                        bg = "$zeron.composer.footer.divider",
                        pointer_events = "none", aria_hidden = true,
                    } else nil,
                    Button {
                        tone = "ghost", size = "xs", label = "Usage of all accounts",
                        tooltip = usage_card(data, busy), tooltip_placement = { side = "top", align = "start", offset = 10 },
                        on_click = function() poll(true) end,
                        ui.row {
                            items = "center", gap = if glass then 4 else "$space.2",
                            color = if glass then "$zeron.composer.footer.ink" else "$text.tertiary",
                            Icon { name = "wallet", size = 12 },
                            if compact then ui.text {
                                function()
                                    return if data:get() == nil then "Usage…" else "Usage · " .. tostring(#shown:get())
                                end,
                                text_size = 11, tabular = true, color = "$text.secondary",
                            } else ui.row {
                                items = "center", gap = if glass then 4 else "$space.2",
                                ui.show(function() return data:get() == nil end,
                                    ui.text { "Usage…", text_size = 10, color = "$text.tertiary" }),
                                ui.each(shown, function(a) return meter(a, glass) end, {
                                    direction = "row", items = "center", gap = if glass then 16 else "$space.2",
                                    key = function(a) return a.harness end,
                                }),
                            },
                        },
                    },
                }
            end),
        })
    end,
}
