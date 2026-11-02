--[[
Magias - a 2D/3D particle system for Defold.

Magias is inspired by Acid Rain (MIT, AppRobo Games) and keeps its
game-object/factory-based approach while adding native 3D transforms,
vector movement, object pooling and a pure-Lua easing implementation.

MIT License

Copyright (c) 2020 AppRobo Games (Acid Rain)
Copyright (c) 2026 Magias contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]

local easing = require("magias.easing")

local M = {}

M.VERSION = "2.0.0"
M.easing = easing
-- If create() is called without a factory, Magias assumes the bundled cube
-- helper (add an instance of magias/assets/cube_factory.go and id it
-- "cube_factory").
M.DEFAULT_FACTORY = "/cube_factory#factory"

local abs, floor = math.abs, math.floor
local max = math.max
local sqrt, sin, cos = math.sqrt, math.sin, math.cos
local rad, pi = math.rad, math.pi
local exp = math.exp
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local v3 = vmath.vector3
local v4 = vmath.vector4

local PARK_POSITION = v3(0, -1000000, 0)
local ZERO = v3(0, 0, 0)
local EPSILON = 0.000001

local seed_counter = 0

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------

local function clamp(x, lo, hi)
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function vec3(value, y, z)
	if value == nil then
		return v3(0, 0, 0)
	end
	local t = type(value)
	if t == "number" then
		return v3(value, y or 0, z or 0)
	elseif t == "userdata" then
		return v3(value.x, value.y, value.z)
	elseif t == "table" then
		return v3(value.x or value[1] or 0, value.y or value[2] or 0, value.z or value[3] or 0)
	end
	error("magias: expected vector3, got " .. t, 3)
end

local function vec3_lerp(a, b, t)
	return v3(lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.z, b.z, t))
end

local function vec3_equals(a, b, epsilon)
	epsilon = epsilon or 0.001
	return abs(a.x - b.x) <= epsilon
		and abs(a.y - b.y) <= epsilon
		and abs(a.z - b.z) <= epsilon
end

local function color3(value)
	if type(value) == "userdata" then
		return v3(value.x, value.y, value.z)
	elseif type(value) == "table" then
		return v3(value.x or value[1] or 1, value.y or value[2] or 1, value.z or value[3] or 1)
	end
	return v3(1, 1, 1)
end

local function hash_id(value)
	if type(value) == "string" then
		return hash(value)
	end
	return value
end

local function is_color_list(value)
	if value == nil then return false end
	if type(value) == "userdata" then return false end
	if type(value) ~= "table" then return false end
	-- {r, g, b} or {r, g, b, a} is a single color; anything else is a list.
	if type(value[1]) == "number" and type(value[2]) == "number" and type(value[3]) == "number" then
		return false
	end
	return true
end

local function normalize_color_list(value)
	if value == nil then
		return { v3(1, 1, 1) }
	end
	if not is_color_list(value) then
		return { color3(value) }
	end
	local out = {}
	for i = 1, #value do
		out[i] = color3(value[i])
	end
	if #out == 0 then out[1] = v3(1, 1, 1) end
	return out
end

local function merge(defaults, user)
	local out = {}
	for k, v in pairs(defaults) do
		out[k] = v
	end
	if user then
		for k, v in pairs(user) do
			if v ~= nil then
				out[k] = v
			end
		end
	end
	return out
end

local function new_rng(seed)
	local state = floor(seed) % 4294967296
	if state == 0 then
		state = 2654435769
	end
	return function()
		state = (1664525 * state + 1013904223) % 4294967296
		return state / 4294967296
	end
end

local function random_index(rng, count)
	return floor(rng() * count) + 1
end

--------------------------------------------------------------------------------
-- Value lists: plain numbers, {min, max} ranges and lists of either
--------------------------------------------------------------------------------

local function normalize_numeric_list(value, fallback)
	if value == nil then
		value = fallback
	end
	if type(value) == "number" then
		return { value }
	end
	if type(value) ~= "table" then
		error("magias: expected a number or a list of numbers, got " .. type(value), 4)
	end
	local out = {}
	for i = 1, #value do
		local item = value[i]
		if type(item) == "number" then
			out[#out + 1] = item
		elseif type(item) == "table" and type(item[1]) == "number" and type(item[2]) == "number" then
			out[#out + 1] = { item[1], item[2], item[3] or 1 }
		end
	end
	if #out == 0 then
		out[1] = fallback or 0
	end
	return out
end

local function sample_numeric(entries, rng)
	local entry = entries[random_index(rng, #entries)]
	if type(entry) == "table" then
		local a, b = entry[1], entry[2]
		if a == b then return a end
		return a + (b - a) * rng()
	end
	return entry
end


--------------------------------------------------------------------------------
-- Curves and modifiers
--------------------------------------------------------------------------------

local function normalize_curve_list(list, kind)
	if type(list) ~= "table" then
		return nil
	end
	local out = {}
	for i = 1, #list do
		local value = list[i]
		if kind == "alpha" then
			value = tonumber(value)
		elseif kind == "scale" then
			value = vec3(value)
		elseif kind == "color" then
			value = color3(value)
		end
		if value ~= nil then
			out[#out + 1] = value
		end
	end
	if #out == 0 then return nil end
	return out
end

local function normalize_curves(curves)
	if type(curves) ~= "table" then
		return nil
	end
	local out = {
		alpha = normalize_curve_list(curves.alpha or curves.opacity, "alpha"),
		scale = normalize_curve_list(curves.scale or curves.size, "scale"),
		color = normalize_curve_list(curves.color or curves.tint, "color"),
	}
	if not out.alpha and not out.scale and not out.color then
		return nil
	end
	return out
end

local function sample_curve(list, t)
	local n = #list
	if n == 0 then return nil end
	if n == 1 then return list[1] end
	t = clamp(t, 0, 1) * (n - 1)
	local i = floor(t)
	if i >= n - 1 then return list[n] end
	local f = t - i
	local a, b = list[i + 1], list[i + 2]
	if type(a) == "number" then
		return a + (b - a) * f
	end
	return vec3_lerp(a, b, f)
end

local function normalize_modifiers(list, mode)
	if type(list) ~= "table" then
		return nil
	end
	local out = {}
	for i = 1, #list do
		local m = list[i]
		if type(m) == "table" then
			local mod = {
				type = m.type,
				position = vec3(m.position or ZERO),
				space = m.space or "world",
				magnitude = tonumber(m.magnitude) or 0,
				max_distance = tonumber(m.max_distance) or math.huge,
			}
			if mod.type == "vortex" then
				mod.axis = vec3(m.axis or (mode == "2d" and v3(0, 0, 1) or v3(0, 1, 0)))
			elseif mod.type == "acceleration" then
				mod.acceleration = vec3(m.acceleration or m.vector or ZERO)
			elseif mod.type ~= "radial" and mod.type ~= "drag" then
				error("magias: unknown modifier type '" .. tostring(mod.type) .. "'", 4)
			end
			out[#out + 1] = mod
		end
	end
	if #out == 0 then return nil end
	return out
end

-- angle_seq needs discrete, ordered values, like Acid Rain's angle tables.
local function expand_numeric_list(value, fallback)
	local entries = normalize_numeric_list(value, fallback)
	local out = {}
	for i = 1, #entries do
		local entry = entries[i]
		if type(entry) == "table" then
			local a, b = entry[1], entry[2]
			local step = math.abs(entry[3] or 1)
			if step < EPSILON then step = 1 end
			if a <= b then
				local v = a
				while v <= b + EPSILON do
					out[#out + 1] = v
					v = v + step
				end
			else
				local v = a
				while v >= b - EPSILON do
					out[#out + 1] = v
					v = v - step
				end
			end
		else
			out[#out + 1] = entry
		end
	end
	if #out == 0 then out[1] = fallback or 0 end
	return out
end

local function normalize_directions(value)
	if value == nil then
		return { v3(0, 1, 0) }
	end
	if type(value) == "userdata" then
		return { vec3(value) }
	end
	if type(value) ~= "table" then
		error("magias: movement.direction must be a vector3 or a list of vector3", 4)
	end
	-- A single {x, y, z} table.
	if type(value[1]) == "number" and type(value[2]) == "number" then
		return { vec3(value) }
	end
	local out = {}
	for i = 1, #value do
		out[i] = vec3(value[i])
	end
	if #out == 0 then out[1] = v3(0, 1, 0) end
	return out
end

local function normalize_direction(value)
	local d = vec3(value)
	local len = vmath.length(d)
	if len < EPSILON then
		return v3(0, 1, 0)
	end
	return d / len
end

local function random_unit_vector(rng)
	local z = rng() * 2 - 1
	local phi = rng() * 2 * pi
	local r = sqrt(max(0, 1 - z * z))
	return v3(r * cos(phi), z, r * sin(phi))
end

local function direction_in_cone(base, spread_degrees, rng)
	if spread_degrees <= 0 then
		return base
	end
	if spread_degrees >= 180 then
		return random_unit_vector(rng)
	end
	local cos_max = cos(rad(spread_degrees))
	local cos_theta = 1 - rng() * (1 - cos_max)
	local theta = math.acos(clamp(cos_theta, -1, 1))
	local phi = rng() * 2 * pi
	local up = abs(base.y) < 0.99 and v3(0, 1, 0) or v3(1, 0, 0)
	local tangent = vmath.normalize(vmath.cross(up, base))
	local bitangent = vmath.cross(base, tangent)
	return vmath.normalize(base * cos(theta) + tangent * (sin(theta) * cos(phi)) + bitangent * (sin(theta) * sin(phi)))
end

local function euler_to_quat(e)
	local rx = math.rad(e.x or 0)
	local ry = math.rad(e.y or 0)
	local rz = math.rad(e.z or 0)
	return vmath.quat_rotation_z(rz) * vmath.quat_rotation_y(ry) * vmath.quat_rotation_x(rx)
end

local function quat_from_direction(direction)
	local d = normalize_direction(direction)
	local yaw = atan2(d.x, d.z)
	local pitch = -math.asin(clamp(d.y, -1, 1))
	return vmath.quat_rotation_y(yaw) * vmath.quat_rotation_x(pitch)
end

local function quat_axis_angle(vector)
	local e = vec3(vector)
	local angle = vmath.length(e)
	if angle < EPSILON then
		return vmath.quat()
	end
	return vmath.quat_axis_angle(vmath.normalize(e), rad(angle))
end

local function angle_to_direction(angle)
	-- Matches Acid Rain's screen-space angle convention:
	-- 0 = right, 90 = down, 270 = up.
	return v3(cos(-rad(angle)), sin(-rad(angle)), 0)
end

--------------------------------------------------------------------------------
-- Defaults
--------------------------------------------------------------------------------

local function default_config(mode)
	if mode == "2d" then
		return {
			emitter = {
				type = "point",
				size = v3(32, 32, 0),
				offset = v3(0, 0, 0),
				max_particles = 64,
				parent_space = false,
				orient = false,
				z_sort = true,
				seed = nil,
				start_delay = 0,
				duration = nil,
				anchor = nil,
				camera = nil,
			},
			particle = {
				emit_qty = 1,
				emit_delay = 0.2,
				emit_repeat = 0,
				time_in = 0.2,
				time_life = 1.0,
				time_out = 0.3,
				alpha_in = 0,
				alpha_life = 1,
				alpha_out = 0,
				scale_in = v3(8, 8, 8),
				scale_life = v3(24, 24, 24),
				scale_out = v3(0, 0, 0),
				color = { v3(1, 0.55, 0.2) },
				easing = "linear",
				tint_property = "tint",
				rotation = v3(0, 0, 0),
				spin = v3(0, 0, 0),
				animation_in = nil,
				animation_life = nil,
				animation_out = nil,
				animation_playback = go.PLAYBACK_LOOP_FORWARD,
				physics_force_scale = 1,
				emit_rate = nil,
				stretch_with_velocity = false,
				stretch_scale = 0.02,
				billboard = false,
				curves = nil,
			},
			movement = {
				type = "angle",
				angle = { 270 },
				speed = { 80 },
				direction = { v3(0, 1, 0) },
				spread = 0,
				gravity = v3(0, 0, 0),
				acceleration = v3(0, 0, 0),
				drag = 0,
				rotate_to_direction = false,
				target = v3(0, 0, 0),
				target_space = "local",
				easing = "linear",
				transition_overrun = 0,
				custom_func = nil,
				modifiers = nil,
			},
		}
	else
		return {
			emitter = {
				type = "point",
				size = v3(1, 1, 1),
				offset = v3(0, 0, 0),
				max_particles = 64,
				parent_space = false,
				orient = true,
				z_sort = false,
				seed = nil,
				start_delay = 0,
				duration = nil,
				anchor = nil,
				camera = nil,
			},
			particle = {
				emit_qty = 2,
				emit_delay = 0.1,
				emit_repeat = 0,
				time_in = 0.15,
				time_life = 1.0,
				time_out = 0.35,
				alpha_in = 0,
				alpha_life = 1,
				alpha_out = 0,
				scale_in = v3(0.04, 0.04, 0.04),
				scale_life = v3(0.22, 0.22, 0.22),
				scale_out = v3(0, 0, 0),
				color = { v3(0.35, 0.8, 1.0) },
				easing = "linear",
				tint_property = "tint",
				rotation = v3(0, 0, 0),
				spin = v3(0, 0, 0),
				animation_in = nil,
				animation_life = nil,
				animation_out = nil,
				animation_playback = go.PLAYBACK_LOOP_FORWARD,
				physics_force_scale = 1,
				emit_rate = nil,
				stretch_with_velocity = false,
				stretch_scale = 0.02,
				billboard = false,
				curves = nil,
			},
			movement = {
				type = "direction",
				angle = { 270 },
				speed = { 1.5 },
				direction = { v3(0, 1, 0) },
				spread = 35,
				gravity = v3(0, -0.3, 0),
				acceleration = v3(0, 0, 0),
				drag = 0.1,
				rotate_to_direction = false,
				target = v3(0, 0, 0),
				target_space = "local",
				easing = "linear",
				transition_overrun = 0,
				custom_func = nil,
				modifiers = nil,
			},
		}
	end
end

--------------------------------------------------------------------------------
-- Emitter shape sampling
--------------------------------------------------------------------------------

local function sample_box(size, rng)
	return v3(
		(rng() - 0.5) * size.x,
		(rng() - 0.5) * size.y,
		(rng() - 0.5) * size.z
	)
end

local function sample_perimeter(size, rng)
	local w, h = size.x, size.y
	local perimeter = 2 * (w + h)
	if perimeter <= EPSILON then
		return ZERO
	end
	local p = rng() * perimeter
	if p <= w then
		return v3(-w / 2 + p, h / 2, 0)
	elseif p <= w + h then
		return v3(w / 2, h / 2 - (p - w), 0)
	elseif p <= 2 * w + h then
		return v3(w / 2 - (p - w - h), -h / 2, 0)
	else
		return v3(-w / 2, -h / 2 + (p - 2 * w - h), 0)
	end
end

local function sample_box_edge(size, rng)
	local hx, hy, hz = size.x / 2, size.y / 2, size.z / 2
	local edge = floor(rng() * 12)
	local t = rng() * 2 - 1
	local ax = { -hx, hx }
	local ay = { -hy, hy }
	local az = { -hz, hz }
	-- 4 edges along X, 4 along Y, 4 along Z.
	if edge < 4 then
		return v3(t * hx, ay[(edge % 2) + 1], az[(floor(edge / 2) % 2) + 1])
	elseif edge < 8 then
		local e = edge - 4
		return v3(ax[(e % 2) + 1], t * hy, az[(floor(e / 2) % 2) + 1])
	else
		local e = edge - 8
		return v3(ax[(e % 2) + 1], ay[(floor(e / 2) % 2) + 1], t * hz)
	end
end

local function sample_sphere(radius, rng, surface, two_d)
	if two_d then
		local phi = rng() * 2 * pi
		local r = surface and radius or radius * sqrt(rng())
		return v3(cos(phi) * r, sin(phi) * r, 0)
	end
	local r = surface and radius or radius * (rng() ^ (1 / 3))
	return random_unit_vector(rng) * r
end

local function sample_ellipsoid(radii, rng, surface, two_d)
	if two_d then
		local phi = rng() * 2 * pi
		local r = surface and 1 or sqrt(rng())
		return v3(cos(phi) * radii.x * r, sin(phi) * radii.y * r, 0)
	end
	local dir = random_unit_vector(rng)
	local r = surface and 1 or (rng() ^ (1 / 3))
	return v3(dir.x * radii.x * r, dir.y * radii.y * r, dir.z * radii.z * r)
end

local SHAPES = {
	point = true, line = true, box = true, rectangle = true, cube = true,
	box_edge = true, rectangle_edge = true, perimeter = true, rect_edge_2d = true,
	sphere = true, sphere_surface = true, sphere_edge = true,
	ellipsoid = true, ellipse = true, ellipsoid_surface = true,
	ellipse_edge = true, circle = true, cone = true,
}

local function sample_emitter_position(E, rng)
	local cfg = E.emitter
	local shape = cfg.type
	local size = cfg.size

	if not SHAPES[shape] then
		error("magias: unknown emitter shape '" .. tostring(shape) .. "'", 4)
	end

	local pos
	if shape == "point" then
		pos = ZERO
	elseif shape == "line" then
		pos = v3((rng() - 0.5) * size.x, 0, 0)
	elseif shape == "box" or shape == "rectangle" or shape == "cube" then
		pos = sample_box(size, rng)
	elseif shape == "box_edge" or shape == "rectangle_edge" then
		if E.mode == "2d" or size.z <= EPSILON then
			pos = sample_perimeter(size, rng)
		else
			pos = sample_box_edge(size, rng)
		end
	elseif shape == "perimeter" or shape == "rect_edge_2d" then
		pos = sample_perimeter(size, rng)
	elseif shape == "sphere" then
		pos = sample_sphere(cfg.radius or size.x * 0.5, rng, false, E.mode == "2d")
	elseif shape == "sphere_surface" or shape == "sphere_edge" then
		pos = sample_sphere(cfg.radius or size.x * 0.5, rng, true, E.mode == "2d")
	elseif shape == "ellipsoid" or shape == "ellipse" then
		local r = v3(cfg.radius_x or size.x * 0.5, cfg.radius_y or size.y * 0.5, cfg.radius_z or size.z * 0.5)
		pos = sample_ellipsoid(r, rng, false, E.mode == "2d")
	elseif shape == "ellipsoid_surface" or shape == "ellipse_edge" or shape == "circle" then
		local r = v3(cfg.radius_x or size.x * 0.5, cfg.radius_y or size.y * 0.5, cfg.radius_z or 0)
		pos = sample_ellipsoid(r, rng, true, E.mode == "2d")
	elseif shape == "cone" then
		local radius = cfg.radius or size.x * 0.5
		local height = cfg.height or size.y
		local y = rng() * height
		local r = radius * (1 - y / max(height, EPSILON)) * sqrt(rng())
		local phi = rng() * 2 * pi
		pos = v3(cos(phi) * r, y - height * 0.5, sin(phi) * r)
	end

	if E.mode == "2d" then
		pos = v3(pos.x, pos.y, 0)
	end
	return pos
end

--------------------------------------------------------------------------------
-- Normalization
--------------------------------------------------------------------------------

local function normalize_particle_scale(value, fallback)
	if value == nil then
		return vec3(fallback)
	end
	if type(value) == "number" then
		return v3(value, value, value)
	end
	return vec3(value)
end

local function normalize_config(config)
	assert(type(config) == "table", "magias: create() requires a config table")

	local factory_cfg = config.factory
	if type(factory_cfg) == "string" then
		factory_cfg = { url = factory_cfg }
	end
	assert(type(factory_cfg) == "table", "magias: config.factory is required")
	local factory_url = factory_cfg.url or factory_cfg.factory_url
	assert(factory_url, "magias: config.factory.url is required")
	local component_id = factory_cfg.component_id or factory_cfg.sprite_id or config.component_id or config.sprite_id
	assert(component_id, "magias: config.factory.component_id is required")
	local component_type = factory_cfg.type or factory_cfg.component_type or config.component_type or "model"

	local mode = config.mode
	if not mode then
		mode = (component_type == "sprite") and "2d" or "3d"
	end
	if mode ~= "2d" and mode ~= "3d" then
		error("magias: mode must be '2d' or '3d', got '" .. tostring(mode) .. "'", 3)
	end
	if component_type ~= "model" and component_type ~= "sprite" and component_type ~= "mesh" then
		error("magias: factory.type must be 'model', 'sprite' or 'mesh', got '" .. tostring(component_type) .. "'", 3)
	end
	if mode == "3d" and component_type == "sprite" then
		error("magias: sprite particles are 2D; use mode = '2d' or a model/mesh prototype", 3)
	end

	local update_method = config.update_method or (config.emitter and config.emitter.update_method) or "per_frame"
	if update_method ~= "per_frame" and update_method ~= "transition" and update_method ~= "physics" then
		error("magias: update_method must be 'per_frame', 'transition' or 'physics'", 3)
	end
	if mode == "3d" and update_method == "physics" then
		error("magias: the physics update method is only available in 2D for now (Defold Box2D)", 3)
	end

	local defaults = default_config(mode)
	local emitter = merge(defaults.emitter, config.emitter)
	local particle = merge(defaults.particle, config.particle)
	local movement = merge(defaults.movement, config.movement)

	-- Aliases and vector shorthands.
	if emitter.shape then emitter.type = emitter.shape end
	if emitter.offset_x or emitter.offset_y or emitter.offset_z then
		emitter.offset = v3(emitter.offset_x or 0, emitter.offset_y or 0, emitter.offset_z or 0)
	end
	emitter.offset = vec3(emitter.offset)
	if emitter.width or emitter.height or emitter.depth then
		emitter.size = v3(emitter.width or defaults.emitter.size.x, emitter.height or defaults.emitter.size.y, emitter.depth or defaults.emitter.size.z)
	else
		emitter.size = vec3(emitter.size)
	end
	if emitter.radius then emitter.radius = tonumber(emitter.radius) end
	if emitter.parent_space then emitter.space = "parent" end
	emitter.space = emitter.space or "world"
	if emitter.space ~= "world" and emitter.space ~= "parent" then
		error("magias: emitter.space must be 'world' or 'parent'", 3)
	end
	emitter.max_particles = floor(tonumber(emitter.max_particles) or 64)
	if emitter.max_particles < 1 then
		error("magias: emitter.max_particles must be at least 1", 3)
	end
	if not SHAPES[emitter.type] then
		error("magias: unknown emitter.type '" .. tostring(emitter.type) .. "'", 3)
	end
	emitter.start_delay = max(0, tonumber(emitter.start_delay) or 0)
	if emitter.duration ~= nil then
		emitter.duration = tonumber(emitter.duration)
		if not emitter.duration or emitter.duration <= 0 then
			emitter.duration = nil
		end
	end

	if particle.lifetime then particle.time_life = particle.lifetime end
	if movement.velocity then movement.speed = movement.velocity end
	if movement.angle_increment == nil then movement.angle_increment = 10 end
	if movement.angle_bounce == nil then movement.angle_bounce = false end
	if movement.rotate_to_direction == nil then movement.rotate_to_direction = false end
	if movement.drag == nil then movement.drag = 0 end
	if movement.spread == nil then movement.spread = 0 end
	if movement.target_space == nil then movement.target_space = "local" end
	if movement.target_position_x or movement.target_position_y or movement.target_position_z then
		movement.target = v3(movement.target_position_x or 0, movement.target_position_y or 0, movement.target_position_z or 0)
	end
	if movement.target then
		movement.target = vec3(movement.target)
	end
	if movement.gravity_x or movement.gravity_y or movement.gravity_z then
		movement.gravity = v3(movement.gravity_x or 0, movement.gravity_y or 0, movement.gravity_z or 0)
	end
	if movement.acceleration_x or movement.acceleration_y or movement.acceleration_z then
		movement.acceleration = v3(movement.acceleration_x or 0, movement.acceleration_y or 0, movement.acceleration_z or 0)
	end
	movement.gravity = vec3(movement.gravity or ZERO)
	movement.acceleration = vec3(movement.acceleration or ZERO)
	movement.direction = normalize_directions(movement.direction)
	movement.speed = normalize_numeric_list(movement.speed, 1)
	movement.angle = normalize_numeric_list(movement.angle, 270)
	movement.angles = expand_numeric_list(movement.angle, 270)
	if movement.type == nil then
		movement.type = (mode == "2d") and "angle" or "direction"
	end
	if movement.type ~= "none" and movement.type ~= "angle" and movement.type ~= "angle_seq"
		and movement.type ~= "direction" and movement.type ~= "to_target"
		and movement.type ~= "from_target" and movement.type ~= "custom_func"
		and movement.type ~= "radial" and movement.type ~= "inward" then
		error("magias: unknown movement.type '" .. tostring(movement.type) .. "'", 3)
	end
	movement.modifiers = normalize_modifiers(movement.modifiers, mode)
	if movement.type == "custom_func" and type(movement.custom_func) ~= "function" then
		error("magias: movement.type 'custom_func' requires movement.custom_func", 3)
	end

	particle.emit_qty = floor(tonumber(particle.emit_qty) or 1)
	particle.emit_delay = tonumber(particle.emit_delay) or 0.1
	if particle.emit_delay <= 0 then particle.emit_delay = 0.001 end
	particle.emit_repeat = floor(tonumber(particle.emit_repeat) or 0)
	if particle.emit_rate ~= nil then
		particle.emit_rate = tonumber(particle.emit_rate)
		if not particle.emit_rate or particle.emit_rate <= 0 then
			particle.emit_rate = nil
		end
	end
	if particle.emit_rate and particle.emit_repeat > 0 then
		error("magias: particle.emit_rate and particle.emit_repeat cannot be combined; use emitter.duration or stop()", 3)
	end
	particle.time_in = max(0, tonumber(particle.time_in) or 0)
	particle.time_life = tonumber(particle.time_life) or 1
	particle.time_out = max(0, tonumber(particle.time_out) or 0)
	if particle.time_life < 0 then particle.time_life = 0 end
	if particle.time_in + particle.time_life + particle.time_out <= 0 then
		error("magias: particle lifetime must be greater than zero", 3)
	end
	if particle.emit_qty < 0 then particle.emit_qty = 0 end
	if particle.emit_repeat < 0 then particle.emit_repeat = 0 end

	particle.scale_in = normalize_particle_scale(particle.scale_in, defaults.particle.scale_in)
	particle.scale_life = normalize_particle_scale(particle.scale_life, defaults.particle.scale_life)
	particle.scale_out = normalize_particle_scale(particle.scale_out, defaults.particle.scale_out)
	particle.color = normalize_color_list(particle.color)
	particle.color_life = particle.color_life and normalize_color_list(particle.color_life) or nil
	particle.color_out = particle.color_out and normalize_color_list(particle.color_out) or nil
	particle.alpha_in = clamp(tonumber(particle.alpha_in) or 0, 0, 1)
	particle.alpha_life = clamp(tonumber(particle.alpha_life) or 1, 0, 1)
	particle.alpha_out = clamp(tonumber(particle.alpha_out) or 0, 0, 1)
	particle.rotation = vec3(particle.rotation or ZERO)
	particle.spin = vec3(particle.spin or ZERO)
	particle.physics_force_scale = tonumber(particle.physics_force_scale) or 1
	particle.stretch_with_velocity = particle.stretch_with_velocity and true or false
	particle.stretch_scale = tonumber(particle.stretch_scale) or 0.02
	particle.billboard = particle.billboard and true or false
	particle.curves = normalize_curves(particle.curves)

	local base_easing = particle.easing or "linear"
	particle.alpha_in_easing = easing.resolve(particle.alpha_in_easing, base_easing)
	particle.alpha_out_easing = easing.resolve(particle.alpha_out_easing, base_easing)
	particle.scale_in_easing = easing.resolve(particle.scale_in_easing, base_easing)
	particle.scale_out_easing = easing.resolve(particle.scale_out_easing, base_easing)
	particle.color_in_easing = easing.resolve(particle.color_in_easing, base_easing)
	particle.color_out_easing = easing.resolve(particle.color_out_easing, base_easing)
	if particle.time_in_easing then
		particle.scale_in_easing = easing.resolve(particle.time_in_easing, base_easing)
		particle.alpha_in_easing = particle.scale_in_easing
		particle.color_in_easing = particle.scale_in_easing
	end
	movement.easing = easing.resolve(movement.movement_easing or movement.easing, "linear")

	local seed = emitter.seed
	if seed == nil then
		seed_counter = seed_counter + 1
		seed = (os.time() % 100000) + seed_counter * 7919
	end

	return {
		mode = mode,
		factory_url = factory_url,
		collision_id = factory_cfg.collisionobject_id or factory_cfg.collision_id,
		component_id = component_id,
		component_type = component_type,
		update_method = update_method,
		emitter = emitter,
		particle = particle,
		movement = movement,
		rng = new_rng(seed),
		seed = seed,
	}
end

--------------------------------------------------------------------------------
-- Emitter instance
--------------------------------------------------------------------------------

function M.create(config)
	config = config or {}
	assert(type(config) == "table", "magias: create() requires a config table")
	if config.factory == nil and config.component_id == nil and config.sprite_id == nil and config.component_type == nil then
		config.factory = { url = M.DEFAULT_FACTORY, component_id = "model", type = "model" }
	end
	local norm = normalize_config(config)
	local E = {
		mode = norm.mode,
		update_method = norm.update_method,
		component_type = norm.component_type,
		factory_url = norm.factory_url,
		component_id = norm.component_id,
		collision_id = norm.collision_id,
		emitter = norm.emitter,
		particle = norm.particle,
		movement = norm.movement,
		rng = norm.rng,
		seed = norm.seed,
		pool = config.pool ~= false,
		particles = {},
		free = {},
		running = false,
		paused = false,
		accumulator = 0,
		rate_accumulator = 0,
		elapsed = 0,
		emission_active = false,
		emitted_bursts = 0,
		total_emitted = 0,
		sort_z = 0,
		angle_seq_id = 1,
		angle_seq_dir = 1,
	}
	local AR = E
	local P = norm.particle
	local EM = norm.emitter
	local MV = norm.movement

	local function tint_changed(a, b)
		return not a or not b
			or abs(a.x - b.x) > 0.001 or abs(a.y - b.y) > 0.001
			or abs(a.z - b.z) > 0.001 or abs(a.w - b.w) > 0.001
	end

	local function set_animation(p, list)
		if not list or #list == 0 then
			return
		end
		local name = list[random_index(AR.rng, #list)]
		local id = hash_id(name)
		if p.animation == id then
			return
		end
		p.animation = id
		if AR.component_type == "sprite" then
			sprite.play_flipbook(p.component_url, id)
		elseif AR.component_type == "model" then
			model.play_anim(p.component_url, id, P.animation_playback or go.PLAYBACK_LOOP_FORWARD)
		end
	end

	local function play_phase_animation(p, phase)
		if phase == "in" then
			set_animation(p, P.animation_in or P.animation_life)
		elseif phase == "life" then
			set_animation(p, P.animation_life)
		elseif phase == "out" then
			set_animation(p, P.animation_out or P.animation_life)
		end
	end

	local function set_visuals(p, color, alpha, scale)
		local tint = v4(color.x, color.y, color.z, alpha)
		if tint_changed(p.last_tint, tint) then
			go.set(p.component_url, P.tint_property or "tint", tint)
			p.last_tint = tint
		end
		if not p.last_scale or not vec3_equals(p.last_scale, scale) then
			go.set_scale(scale, p.id)
			p.last_scale = scale
		end
	end

	local function rotation_from_direction(direction)
		if AR.mode == "2d" then
			-- Keep sprites in the screen plane; +X is the neutral facing.
			return vmath.quat_rotation_z(atan2(direction.y, direction.x))
		end
		return quat_from_direction(direction)
	end

	local function make_rotation(p, dir)
		if P.billboard then
			local camera_url = EM.camera
			if not camera_url and camera and camera.get_cameras then
				local cameras = camera.get_cameras()
				camera_url = cameras[1]
			end
			if camera_url then
				local camera_pos = go.get_world_position(camera_url)
				if vmath.length(camera_pos - p.pos) > EPSILON then
					p.quat = quat_from_direction(camera_pos - p.pos)
					go.set_rotation(p.quat, p.id)
					return
				end
			end
		end
		if MV.rotate_to_direction and vmath.length(dir) > EPSILON then
			p.quat = rotation_from_direction(dir)
			go.set_rotation(p.quat, p.id)
			return
		end
		local has_spin = abs(P.spin.x) + abs(P.spin.y) + abs(P.spin.z) > EPSILON
		if has_spin then
			local spin = P.spin
			if AR.mode == "2d" then
				p.quat = vmath.quat_rotation_z(math.rad(P.rotation.z + spin.z * p.age))
			else
				p.quat = euler_to_quat(P.rotation) * quat_axis_angle(v3(spin.x * p.age, spin.y * p.age, spin.z * p.age))
			end
			go.set_rotation(p.quat, p.id)
		end
	end

	local function initial_rotation()
		if AR.mode == "2d" then
			return vmath.quat_rotation_z(math.rad(P.rotation.z))
		end
		return euler_to_quat(P.rotation)
	end

	local function anchor_transform()
		local anchor = EM.anchor
		if anchor == nil then
			return go.get_world_position(), go.get_world_rotation()
		end
		if type(anchor) == "function" then
			local position, rotation = anchor()
			if type(position) == "table" and position.position then
				return vec3(position.position), position.rotation or vmath.quat()
			end
			return vec3(position), rotation or vmath.quat()
		end
		-- A vector3 anchor is userdata like a URL, so probe for URL fields
		-- instead of relying on the Lua type.
		local is_url = type(anchor) == "string"
			or (type(anchor) == "table" and anchor.id ~= nil)
			or (type(anchor) == "userdata" and pcall(function() return anchor.path end))
		if is_url then
			return go.get_world_position(anchor), go.get_world_rotation(anchor)
		end
		return vec3(anchor), vmath.quat()
	end

	local function spawn_position(emitter_pos, emitter_rot, local_offset)
		if EM.space == "parent" then
			return local_offset + EM.offset
		end
		return emitter_pos + vmath.rotate(emitter_rot, local_offset + EM.offset)
	end

	local function target_position(emitter_pos, emitter_rot)
		if EM.space == "parent" then
			if MV.target_space == "world" then
				return go.world_to_local_position(MV.target, go.get_id())
			end
			return MV.target
		end
		if MV.target_space == "world" then
			return MV.target
		end
		return emitter_pos + vmath.rotate(emitter_rot, MV.target)
	end

	local function sample_direction(emitter_rot, local_offset)
		local dir
		local t = MV.type
		if t == "angle" then
			local angle = sample_numeric(MV.angle, AR.rng)
			if MV.spread > 0 then
				angle = angle + (AR.rng() * 2 - 1) * MV.spread
			end
			dir = angle_to_direction(angle)
		elseif t == "angle_seq" then
			local angle = MV.angles[AR.angle_seq_id]
			dir = angle_to_direction(angle)
			local step = math.max(1, floor(MV.angle_increment))
			if AR.angle_seq_dir == 1 then
				AR.angle_seq_id = AR.angle_seq_id + step
				if AR.angle_seq_id > #MV.angles then
					if MV.angle_bounce then
						AR.angle_seq_id = #MV.angles
						AR.angle_seq_dir = -1
					else
						AR.angle_seq_id = 1
					end
				end
			else
				AR.angle_seq_id = AR.angle_seq_id - step
				if AR.angle_seq_id < 1 then
					AR.angle_seq_id = 1
					AR.angle_seq_dir = 1
				end
			end
		elseif t == "direction" then
			dir = normalize_direction(MV.direction[random_index(AR.rng, #MV.direction)])
			dir = direction_in_cone(dir, MV.spread, AR.rng)
		elseif t == "radial" or t == "inward" then
			local offset = local_offset or ZERO
			if vmath.length(offset) > EPSILON then
				dir = vmath.normalize(offset)
			elseif AR.mode == "2d" then
				local phi = AR.rng() * 2 * pi
				dir = v3(cos(phi), sin(phi), 0)
			else
				dir = random_unit_vector(AR.rng)
			end
			if t == "inward" then dir = -dir end
		else
			dir = v3(0, 1, 0)
		end
		if EM.space ~= "parent" and EM.orient then
			dir = vmath.normalize(vmath.rotate(emitter_rot, dir))
		end
		return dir
	end

	local function custom_velocity(p)
		local ctx = {
			particle = p,
			emitter = AR,
			age = p.age,
			lifetime = p.lifetime,
			position = p.pos,
			velocity = p.velocity,
			initial_velocity = p.initial_velocity,
			direction = p.direction,
			random = AR.rng,
			index = p.index,
		}
		local result = MV.custom_func(ctx)
		if result == nil then
			return nil
		end
		if type(result) == "number" then
			return v3(result, 0, 0)
		end
		return vec3(result)
	end

	local function create_game_object()
		local id = factory.create(AR.factory_url)
		local p = {
			id = id,
			game_object = id,
			component_url = msg.url(nil, id, AR.component_id),
			collision_url = AR.collision_id and msg.url(nil, id, AR.collision_id) or nil,
			active = true,
			from_pool = false,
		}
		if EM.space == "parent" then
			go.set_parent(id, go.get_id(), false)
		end
		return p
	end

	local function acquire()
		local p = table.remove(AR.free)
		if p then
			p.active = true
			p.from_pool = true
			p.phase = nil
			p.animation = nil
			p.last_tint = nil
			p.last_scale = nil
			if p.collision_url then
				msg.post(p.collision_url, "enable")
			end
			return p
		end
		return create_game_object()
	end

	local function retire(p)
		p.active = false
		if AR.pool then
			go.set_scale(v3(0.0001, 0.0001, 0.0001), p.id)
			go.set_position(PARK_POSITION, p.id)
			if p.collision_url then
				msg.post(p.collision_url, "disable")
			end
			AR.free[#AR.free + 1] = p
		else
			go.delete(p.id)
		end
	end

	local function transition_duration(p)
		return max(p.lifetime + MV.transition_overrun, EPSILON)
	end

	local function build_particle()
		local emitter_pos, emitter_rot = anchor_transform()
		local local_offset = sample_emitter_position(AR, AR.rng)
		local pos = spawn_position(emitter_pos, emitter_rot, local_offset)

		if AR.mode == "2d" and EM.z_sort then
			AR.sort_z = AR.sort_z + 0.00001
			if AR.sort_z > 0.001 then AR.sort_z = 0 end
			pos = v3(pos.x, pos.y, pos.z + AR.sort_z)
		end

		local p = acquire()
		AR.particles[#AR.particles + 1] = p
		AR.total_emitted = AR.total_emitted + 1

		p.age = 0
		p.index = AR.total_emitted
		p.lifetime = P.time_in + P.time_life + P.time_out
		p.pos = pos
		p.start_pos = pos
		p.emitter_pos = emitter_pos
		p.emitter_rot = emitter_rot
		p.velocity = ZERO
		p.initial_velocity = ZERO
		p.direction = v3(0, 1, 0)
		p.speed = 0
		p.phase = "in"
		p.animation = nil
		p.last_tint = nil
		p.last_scale = nil

		local color_in = P.color[random_index(AR.rng, #P.color)]
		local color_life = P.color_life and P.color_life[random_index(AR.rng, #P.color_life)] or color_in
		local color_out = P.color_out and P.color_out[random_index(AR.rng, #P.color_out)] or color_life
		p.color_in = color_in
		p.color_life = color_life
		p.color_out = color_out

		local target = target_position(emitter_pos, emitter_rot)
		local dir
		if MV.type == "to_target" or MV.type == "from_target" then
			dir = target - pos
			if MV.type == "from_target" then
				dir = -dir
			end
			local len = vmath.length(dir)
			if len > EPSILON then
				dir = dir / len
			else
				dir = sample_direction(emitter_rot, local_offset)
			end
		else
			dir = sample_direction(emitter_rot, local_offset)
		end
		local speed = (MV.type == "none") and 0 or sample_numeric(MV.speed, AR.rng)
		p.direction = dir
		p.speed = speed
		p.velocity = dir * speed
		p.initial_velocity = p.velocity

		if AR.update_method == "transition" then
			local destination
			if MV.type == "to_target" then
				destination = target
			elseif MV.type == "from_target" then
				destination = pos + dir * speed * p.lifetime
			elseif MV.type == "custom_func" then
				local v = custom_velocity(p) or p.velocity
				destination = pos + v * p.lifetime
			else
				destination = pos + p.velocity * p.lifetime
			end
			p.destination = destination
		end

		local rot = initial_rotation()
		if MV.rotate_to_direction and vmath.length(dir) > EPSILON then
			rot = rotation_from_direction(dir)
		end
		p.quat = rot
		go.set_position(pos, p.id)
		go.set_rotation(rot, p.id)
		go.set_scale(P.scale_in, p.id)
		go.set(p.component_url, P.tint_property or "tint", v4(color_in.x, color_in.y, color_in.z, P.alpha_in))
		p.last_tint = v4(color_in.x, color_in.y, color_in.z, P.alpha_in)
		p.last_scale = P.scale_in

		play_phase_animation(p, "in")

		if AR.update_method == "physics" then
			msg.post(p.collision_url, "apply_force", {
				force = p.velocity * P.physics_force_scale,
				position = pos,
			})
		end

		return p
	end

	local function apply_modifiers(p, dt)
		local modifiers = MV.modifiers
		if not modifiers then
			return
		end
		for i = 1, #modifiers do
			local modifier = modifiers[i]
			local mod_pos = modifier.position
			if modifier.space == "local" and p.emitter_pos then
				mod_pos = p.emitter_pos + vmath.rotate(p.emitter_rot, mod_pos)
			end
			local delta = p.pos - mod_pos
			local dist = vmath.length(delta)
			if modifier.type == "radial" then
				if dist > EPSILON and dist <= modifier.max_distance then
					p.velocity = p.velocity + (delta / dist) * (modifier.magnitude * dt)
				end
			elseif modifier.type == "vortex" then
				if dist > EPSILON and dist <= modifier.max_distance then
					local tangent = vmath.cross(modifier.axis, delta)
					local len = vmath.length(tangent)
					if len > EPSILON then
						p.velocity = p.velocity + (tangent / len) * (modifier.magnitude * dt)
					end
				end
			elseif modifier.type == "acceleration" then
				p.velocity = p.velocity + modifier.acceleration * dt
			elseif modifier.type == "drag" then
				p.velocity = p.velocity * exp(-modifier.magnitude * dt)
			end
		end
	end

	local function update_particle(p, dt)
		p.age = p.age + dt
		if p.age >= p.lifetime then
			return false
		end

		local in_time = P.time_in
		local life_end = P.time_in + P.time_life

		if AR.update_method == "transition" then
			local t = clamp(p.age / transition_duration(p), 0, 1)
			local k = easing.value(MV.easing, t)
			p.pos = vec3_lerp(p.start_pos, p.destination, k)
			go.set_position(p.pos, p.id)
		elseif AR.update_method == "physics" then
			p.pos = go.get_position(p.id)
		else
			local previous_velocity = p.velocity
			if MV.type == "custom_func" then
				local v = custom_velocity(p)
				if v then
					p.velocity = v
					p.speed = vmath.length(v)
				end
				apply_modifiers(p, dt)
				-- A custom function defines the velocity for this frame.
				p.pos = p.pos + p.velocity * dt
			else
				if MV.type ~= "none" then
					if MV.drag > 0 then
						local damping = exp(-MV.drag * dt)
						p.velocity = p.velocity * damping
					end
					p.velocity = p.velocity + MV.acceleration * dt + MV.gravity * dt
				end
				apply_modifiers(p, dt)
				-- Trapezoidal integration is exact for constant acceleration and
				-- avoids the frame-rate dependent drift of Acid Rain's update.
				p.pos = p.pos + (previous_velocity + p.velocity) * 0.5 * dt
				p.speed = vmath.length(p.velocity)
			end
			go.set_position(p.pos, p.id)
		end

		local phase = p.phase
		local alpha, scale, color
		if in_time > 0 and p.age < in_time then
			local t = easing.value(P.alpha_in_easing, p.age / in_time)
			local st = easing.value(P.scale_in_easing, p.age / in_time)
			local ct = easing.value(P.color_in_easing, p.age / in_time)
			alpha = lerp(P.alpha_in, P.alpha_life, t)
			scale = vec3_lerp(P.scale_in, P.scale_life, st)
			color = vec3_lerp(p.color_in, p.color_life, ct)
			phase = "in"
		elseif p.age < life_end then
			alpha = P.alpha_life
			scale = P.scale_life
			color = p.color_life
			phase = "life"
		else
			local out_duration = max(P.time_out, EPSILON)
			local t = clamp((p.age - life_end) / out_duration, 0, 1)
			alpha = lerp(P.alpha_life, P.alpha_out, easing.value(P.alpha_out_easing, t))
			scale = vec3_lerp(P.scale_life, P.scale_out, easing.value(P.scale_out_easing, t))
			color = vec3_lerp(p.color_life, p.color_out, easing.value(P.color_out_easing, t))
			phase = "out"
		end

		local curves = P.curves
		if curves then
			local t = clamp(p.age / p.lifetime, 0, 1)
			if curves.alpha then alpha = clamp(sample_curve(curves.alpha, t), 0, 1) end
			if curves.scale then scale = sample_curve(curves.scale, t) end
			if curves.color then color = sample_curve(curves.color, t) end
		end

		if phase ~= p.phase then
			p.phase = phase
			play_phase_animation(p, phase)
		end

		if P.stretch_with_velocity then
			local speed = vmath.length(p.velocity)
			local add = speed * P.stretch_scale
			if AR.mode == "2d" then
				scale = v3(scale.x + add, scale.y, scale.z)
			else
				scale = v3(scale.x, scale.y, scale.z + add)
			end
		end

		if P.billboard
			or abs(P.spin.x) + abs(P.spin.y) + abs(P.spin.z) > EPSILON
			or (MV.rotate_to_direction and vmath.length(p.velocity) > EPSILON) then
			make_rotation(p, p.velocity)
		end

		set_visuals(p, color, alpha, scale)
		return true
	end

	function AR.start(self)
		AR.stop()
		AR.running = true
		AR.paused = false
		AR.accumulator = 0
		AR.rate_accumulator = 0
		AR.elapsed = 0
		AR.emission_active = false
		AR.emitted_bursts = 0
		if EM.start_delay <= 0 then
			AR.emission_active = true
			if not P.emit_rate then
				AR.emit()
			end
		end
	end

	function AR.stop(self)
		AR.running = false
		AR.accumulator = 0
		AR.rate_accumulator = 0
		AR.elapsed = 0
		AR.emission_active = false
		AR.emitted_bursts = 0
	end

	function AR.pause(self)
		AR.paused = true
	end

	function AR.resume(self)
		AR.paused = false
	end

	function AR.is_running(self)
		return AR.running and not AR.paused
	end

	function AR.count(self)
		return #AR.particles
	end

	function AR.emit(self, qty)
		if type(self) == "number" and qty == nil then
			qty, self = self, AR
		end
		qty = qty or P.emit_qty
		for _ = 1, qty do
			if #AR.particles >= EM.max_particles then
				break
			end
			build_particle()
		end
		AR.emitted_bursts = AR.emitted_bursts + 1
		if P.emit_repeat ~= 0 and AR.emitted_bursts >= P.emit_repeat then
			AR.stop()
		end
	end

	function AR.update(self, dt)
		if type(self) == "number" and dt == nil then
			dt, self = self, AR
		end
		dt = tonumber(dt) or 0
		if dt <= 0 then
			return
		end

		if AR.running and not AR.paused then
			local previous_elapsed = AR.elapsed
			AR.elapsed = AR.elapsed + dt

			-- Only the part of this frame that falls inside the emission window
			-- counts, so a long frame cannot emit past start_delay + duration.
			local emission_end = EM.start_delay + (EM.duration or math.huge)
			local active_dt = math.min(AR.elapsed, emission_end) - math.max(previous_elapsed, EM.start_delay)
			if active_dt < 0 then active_dt = 0 end

			if not AR.emission_active and AR.elapsed >= EM.start_delay then
				AR.emission_active = true
				AR.accumulator = 0
				if not P.emit_rate then
					AR.emit()
				end
			end

			if AR.emission_active then
				if P.emit_rate then
					AR.rate_accumulator = AR.rate_accumulator + P.emit_rate * active_dt
					local guard = 0
					while AR.rate_accumulator >= 1 and guard < 64 do
						AR.rate_accumulator = AR.rate_accumulator - 1
						if #AR.particles < EM.max_particles then
							build_particle()
						end
						guard = guard + 1
					end
					if guard >= 64 then
						AR.rate_accumulator = 0
					end
				else
					AR.accumulator = AR.accumulator + active_dt
					local guard = 0
					while AR.running and AR.accumulator >= P.emit_delay and guard < 16 do
						AR.accumulator = AR.accumulator - P.emit_delay
						AR.emit()
						guard = guard + 1
					end
					if guard >= 16 then
						AR.accumulator = 0
					end
				end
				if AR.running and EM.duration and AR.elapsed >= emission_end then
					AR.stop()
				end
			end
		end

		for i = #AR.particles, 1, -1 do
			local p = AR.particles[i]
			if p.active then
				if not update_particle(p, dt) then
					retire(p)
					table.remove(AR.particles, i)
				end
			else
				table.remove(AR.particles, i)
			end
		end
	end

	function AR.clean(self)
		AR.stop()
		for i = #AR.particles, 1, -1 do
			go.delete(AR.particles[i].id)
			AR.particles[i] = nil
		end
		for i = #AR.free, 1, -1 do
			go.delete(AR.free[i].id)
			AR.free[i] = nil
		end
		AR.particles = {}
		AR.free = {}
		AR.total_emitted = 0
	end

	AR.destroy = AR.clean

	function AR.iterate(self)
		local i = #AR.particles
		return function()
			local p = AR.particles[i]
			i = i - 1
			return p
		end
	end

	AR.config = {
		mode = AR.mode,
		seed = AR.seed,
		update_method = AR.update_method,
		emitter = AR.emitter,
		particle = AR.particle,
		movement = AR.movement,
	}

	AR.get_seed = function() return AR.seed end

	return AR
end

return M
