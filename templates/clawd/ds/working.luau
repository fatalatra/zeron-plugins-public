-- That an agent is working on a reply, as Claude Code says it under the
-- turn: a clay spark turning through its glyphs, a word for it
-- ("Noodling…") that rolls to another every seven seconds, and how long
-- it has been at it in muted parentheses — `✻ Noodling… (1m 12s)`.
--
-- `Working { since = seconds }`: `since` in `ui.now() / 1000` seconds, when
-- the turn began (or a function of it); `seed` picks where the words start
-- (a chat's own). `sending`: the message is on its way, its turn not yet
-- begun: "Sending…" and no clock, as Zeron's trailer bridges that gap
-- (transcript.rs `sending_bridge`); the word and the clock start with the
-- turn.

local RollText = require("@self/roll_text")
local status = require("@self/status")
local motion = require("@self/motion")
local locale = require("@self/locale")

export type Props = { since: number | () -> number, seed: number?, sending: (() -> boolean)? }

-- Zeron's words (transcript.rs, `FLAVOUR_WORDS`, their keys), each held
-- this long.
local WORDS = {
	"ds.working.words.zeroning",
	"ds.working.words.thinking",
	"ds.working.words.pondering",
	"ds.working.words.scheming",
	"ds.working.words.brewing",
	"ds.working.words.weaving",
	"ds.working.words.tinkering",
	"ds.working.words.musing",
	"ds.working.words.composing",
	"ds.working.words.sifting",
	"ds.working.words.untangling",
	"ds.working.words.distilling",
	"ds.working.words.sketching",
	"ds.working.words.plotting",
	"ds.working.words.riffing",
	"ds.working.words.combobulating",
	"ds.working.words.percolating",
	"ds.working.words.marinating",
	"ds.working.words.noodling",
	"ds.working.words.puzzling",
	"ds.working.words.conjuring",
}
local ROTATE = 7

-- The spark's glyphs, ping-ponged through (Claude Code's spinner): the
-- pause between steps.
local GLYPHS = { "·", "✢", "✳", "✶", "✻", "✽" }
local STEP = 120

return ui.component(function(props: Props): Node
	local now = ui.use_state(ui.now() / 1000)
	-- Once a second: the clock shows whole seconds, and the word turns on
	-- one of them.
	ui.every(1000, function()
		now:set(ui.now() / 1000)
	end)
	-- The spark's frame, and which way it walks them.
	local frame = ui.use_state(1)
	local dir = ui.use_state(1)
	ui.every(STEP, function()
		if motion.reduced() then
			return
		end
		local at = frame:peek() + dir:peek()
		if at > #GLYPHS then
			dir:set(-1)
			at = #GLYPHS - 1
		elseif at < 1 then
			dir:set(1)
			at = 2
		end
		frame:set(at)
	end)
	local seed = props.seed or 0
	local function since(): number
		local given: any = props.since
		if type(given) == "function" then
			local call: () -> number = given
			return call()
		end
		return given
	end
	local function sending(): boolean
		return props.sending ~= nil and props.sending()
	end
	local function seconds(): number
		return math.max(0, math.floor(now:get() - since()))
	end
	return ui.row {
		h = 26,
		gap = "$space.2",
		items = "center",
		selectable = false,
		label = locale.t("ds.working.label"),
		ui.div {
			w = 14,
			shrink = 0,
			color = "$zeron.clay",
			ui.text {
				function(): string
					return if motion.reduced() then "✻" else GLYPHS[frame:get()]
				end,
				text_size = "$font.size.md",
			},
		},
		RollText {
			function(): string
				if sending() then
					return locale.s("ds.working.sending")
				end
				local word = WORDS[(seed + seconds() // ROTATE) % #WORDS + 1]
				return locale.s("ds.working.word", { word = locale.s(word) })
			end,
			text_size = "$font.size.md",
			-- (The word in the light clay: the clay itself is too dark to
			-- read on the card, the spark's glyph fine as a shape.)
			color = "$zeron.clay.ink",
		},
		ui.text {
			function(): string
				return if sending() then "" else `({status.elapsed(seconds())})`
			end,
			tabular = true,
			text_size = "$font.size.md",
			color = "$text.tertiary",
		},
	}
end)
