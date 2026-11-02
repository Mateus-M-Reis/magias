-- Composite Magias effects: a group of emitters driven by one update loop.
--
-- Effect definitions are plain tables (usually built by magias.presets), so
-- they can be nested, cloned and mixed freely.

local magias = require("magias.magias")
local util = require("magias.util")

local M = {}

local function attach(definition, group)
	local cfg = util.copy(definition)
	cfg.emitter = cfg.emitter or {}
	if group.anchor and cfg.emitter.anchor == nil then
		cfg.emitter.anchor = group.anchor
	end
	return magias.create(cfg)
end

function M.create(config)
	config = config or {}
	local E = {
		emitters = {},
		duration = tonumber(config.duration),
		elapsed = 0,
		running = false,
		paused = false,
		finished = false,
		on_finished = config.on_finished,
		anchor = config.anchor,
	}

	local definitions = config.emitters
	if definitions == nil and config.emitter then
		definitions = { config }
	end
	definitions = definitions or {}
	for i = 1, #definitions do
		E.emitters[#E.emitters + 1] = attach(definitions[i], E)
	end

	function E:start()
		E.running = true
		E.paused = false
		E.finished = false
		E.elapsed = 0
		for i = 1, #E.emitters do
			E.emitters[i]:start()
		end
	end

	function E:stop()
		E.running = false
		for i = 1, #E.emitters do
			E.emitters[i]:stop()
		end
	end

	function E:pause()
		E.paused = true
		for i = 1, #E.emitters do E.emitters[i]:pause() end
	end

	function E:resume()
		E.paused = false
		for i = 1, #E.emitters do E.emitters[i]:resume() end
	end

	function E:update(dt)
		-- Tolerate a dot call (E.update(dt)) from code that does not pass self.
		if type(self) == "number" and dt == nil then
			dt = self
		end
		dt = tonumber(dt) or 0
		if E.running and not E.paused and E.duration then
			E.elapsed = E.elapsed + dt
			if E.elapsed >= E.duration then
				E:stop()
			end
		end
		for i = 1, #E.emitters do
			E.emitters[i]:update(dt)
		end
		if E.running and E:count() == 0 then
			local any_running = false
			for i = 1, #E.emitters do
				if E.emitters[i].running then any_running = true end
			end
			if not any_running then E.running = false end
		end
		if not E.finished and not E.running and E:count() == 0 then
			E.finished = true
			if E.on_finished then E.on_finished(E) end
		end
	end

	function E:count()
		local n = 0
		for i = 1, #E.emitters do
			n = n + E.emitters[i]:count()
		end
		return n
	end

	function E:is_finished()
		return E.finished or (not E.running and E:count() == 0)
	end

	function E:clean()
		for i = 1, #E.emitters do
			E.emitters[i]:clean()
		end
		E.emitters = {}
		E.running = false
		E.finished = true
	end

	function E:add(definition)
		local emitter = attach(definition, E)
		E.emitters[#E.emitters + 1] = emitter
		if E.running then emitter:start() end
		return emitter
	end

	return E
end

return M
