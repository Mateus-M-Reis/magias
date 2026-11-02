-- Procedural lightning/beam effect.
--
-- A bolt is a strip of segment game objects (quads, sprites or cubes). The
-- endpoints stay fixed while the interior points are jittered every frame,
-- which gives the crackling look. The effect is factory/prototype driven, so
-- the look is controlled by the assigned material.

local util = require("magias.util")

local M = {}

local v3 = vmath.vector3
local v4 = vmath.vector4

local function factory_config(config)
	local factory = config.factory
	if type(factory) == "string" then factory = { url = factory } end
	factory = factory or {}
	factory.url = factory.url or config.factory_url
	factory.component_id = factory.component_id or config.component_id or config.sprite_id
	factory.type = factory.type or config.component_type or "model"
	assert(factory.url, "magias: lightning factory.url is required")
	assert(factory.component_id, "magias: lightning factory.component_id is required")
	return factory
end

local function resolve_point(value, fallback)
	if type(value) == "function" then value = value() end
	if value == nil then return fallback end
	return util.vec3(value)
end

local function new_rng(seed)
	local state = math.floor(seed or os.time()) % 4294967296
	if state == 0 then state = 2463534242 end
	return function()
		state = (1664525 * state + 1013904223) % 4294967296
		return state / 4294967296
	end
end

local function basis(direction)
	local dir = util.normalize(direction)
	if math.abs(dir.y) > 0.99 then
		-- Any tangent works for a vertical bolt, but it must be perpendicular
		-- to the direction or the jitter skews sideways for near-vertical rays.
		local t1 = v3(1, 0, 0)
		return dir, t1, vmath.cross(dir, t1)
	end
	local t1 = util.normalize(vmath.cross(dir, v3(0, 1, 0)))
	local t2 = vmath.cross(dir, t1)
	return dir, t1, t2
end

local function build_points(L, intensity)
	local from = resolve_point(L.from, v3(0, 0, 0))
	local to = resolve_point(L.to, from + v3(1, 0, 0))
	local delta = to - from
	local length = vmath.length(delta)
	if length < 0.000001 then
		to = from + v3(0, 1, 0)
		delta = to - from
		length = 1
	end
	local n = L.segments
	local points = { from }
	local dir, t1, t2 = basis(delta)
	local amount = length * L.jitter * intensity

	if L.mode == "2d" then
		local perp = v3(-dir.y, dir.x, 0)
		for i = 1, n - 1 do
			local p = from + delta * (i / n)
			p = p + perp * ((L.rng() * 2 - 1) * amount)
			points[#points + 1] = v3(p.x, p.y, 0)
		end
	else
		for i = 1, n - 1 do
			local p = from + delta * (i / n)
			p = p + t1 * ((L.rng() * 2 - 1) * amount) + t2 * ((L.rng() * 2 - 1) * amount)
			points[#points + 1] = p
		end
	end
	points[#points + 1] = to
	L.points = points
end

local function create_segments(L)
	for i = 1, L.segments do
		local id = factory.create(L.factory.url)
		L.objects[i] = {
			id = id,
			component_url = msg.url(nil, id, L.factory.component_id),
		}
	end
end

local function update_segments(L, intensity)
	build_points(L, intensity)
	for i = 1, L.segments do
		local object = L.objects[i]
		local a = L.points[i]
		local b = L.points[i + 1]
		local mid = (a + b) * 0.5
		local delta = b - a
		local length = vmath.length(delta)
		if length > 0.000001 then
			go.set_position(mid, object.id)
			go.set_rotation(util.rotation_from_direction(delta, L.mode), object.id)
			if L.mode == "2d" then
				go.set_scale(v3(length, L.width * intensity, 1), object.id)
			else
				go.set_scale(v3(L.width * intensity, L.width * intensity, length), object.id)
			end
			local c = L.color
			local value = v4(c.x * intensity, c.y * intensity, c.z * intensity, intensity)
			go.set(object.component_url, L.tint_property, value)
		end
	end
end

local function start(L)
	if L.started then
		L.clean()
	end
	L.age = 0
	L.finished = false
	L.started = true
	create_segments(L)
	update_segments(L, L.alpha)
end

local function update(L, dt)
	dt = tonumber(dt) or 0
	if not L.started or L.finished then return end
	L.age = L.age + dt
	if L.age >= L.duration then
		L.clean()
		L.finished = true
		if L.on_finished then L.on_finished(L) end
		return
	end
	local t = L.age / L.duration
	local intensity = L.alpha * (1 - t)
	if L.flicker then
		update_segments(L, intensity)
	else
		local c = L.color
		for i = 1, #L.objects do
			local value = v4(c.x * intensity, c.y * intensity, c.z * intensity, intensity)
			go.set(L.objects[i].component_url, L.tint_property, value)
		end
	end
end

local function clean(L)
	for i = 1, #L.objects do
		go.delete(L.objects[i].id)
	end
	L.objects = {}
	L.started = false
	L.finished = true
end

function M.create(config)
	config = config or {}
	local factory_cfg = factory_config(config)
	local mode = config.mode or (factory_cfg.type == "sprite" and "2d" or "3d")
	if mode ~= "2d" and mode ~= "3d" then
		error("magias: lightning mode must be '2d' or '3d'", 3)
	end
	local L = {
		factory = factory_cfg,
		mode = mode,
		from = config.from or v3(0, 0, 0),
		to = config.to or v3(1, 0, 0),
		segments = math.max(1, math.floor(tonumber(config.segments) or 12)),
		width = tonumber(config.width) or (mode == "2d" and 6 or 0.08),
		jitter = tonumber(config.jitter) or 0.15,
		duration = math.max(0.01, tonumber(config.duration) or 0.15),
		color = config.color and util.vec3(config.color) or v3(0.55, 0.8, 1.0),
		alpha = config.alpha ~= nil and tonumber(config.alpha) or 1,
		flicker = config.flicker ~= false,
		seed = config.seed,
		tint_property = config.tint_property or "tint",
		on_finished = config.on_finished,
		objects = {},
		points = {},
		started = false,
		finished = false,
		age = 0,
	}
	L.rng = new_rng(L.seed)

	function L:start()
		start(L)
	end
	function L:update(dt)
		if type(self) == "number" and dt == nil then dt = self end
		update(L, dt)
	end
	function L:clean()
		clean(L)
	end
	function L:is_finished()
		return L.finished
	end
	function L:count()
		return #L.objects
	end
	function L:set_color(color)
		L.color = util.vec3(color)
	end

	return L
end

function M.spawn(config)
	local L = M.create(config)
	L:start()
	require("magias.runtime").add(L)
	return L
end

return M
