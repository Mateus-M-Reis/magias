-- Reusable effect recipes for fighting games, beat'em ups and VFX.
--
-- Presets are plain configuration tables. Override any field by passing an
-- options table; use your own factories by passing `factory` (and
-- `particle_factory` for projectile trails/impacts).

local util = require("magias.util")

local M = {}

local v3 = vmath.vector3

local FIRE_2D = { v3(1.0, 0.45, 0.08), v3(1.0, 0.85, 0.2), v3(1.0, 0.2, 0.02) }
local FIRE_3D = { v3(1.0, 0.4, 0.05), v3(1.0, 0.75, 0.15) }
local ENERGY_2D = { v3(0.15, 0.65, 1.0), v3(0.35, 1.0, 0.9), v3(0.7, 0.4, 1.0) }
local ENERGY_3D = { v3(0.2, 0.65, 1.0), v3(0.5, 1.0, 1.0) }
local SPARK = { v3(1, 1, 1), v3(1, 0.9, 0.4), v3(1, 0.55, 0.1), v3(0.5, 0.9, 1.0) }

local function factory(style, mode)
	local base = "/fx_factory#"
	if style == "fire" then
		return { url = base .. (mode == "2d" and "quad_fire" or "sphere_fire"), component_id = "model", type = "model" }
	elseif style == "glow" then
		return { url = base .. (mode == "2d" and "quad" or "cube_glow"), component_id = "model", type = "model" }
	elseif style == "beam" then
		return { url = base .. (mode == "2d" and "quad_beam" or "cube_glow"), component_id = "model", type = "model" }
	elseif style == "shockwave" then
		return { url = base .. "quad_shockwave", component_id = "model", type = "model" }
	elseif style == "cube" then
		return { url = base .. "cube", component_id = "model", type = "model" }
	end
	error("magias: presets unknown factory style '" .. tostring(style) .. "'", 3)
end

local function choose(opts, key, default)
	if opts and opts[key] ~= nil then return opts[key] end
	return default
end

local function colors(opts, palette)
	if opts.color then
		if type(opts.color) == "table" and opts.color[1] and type(opts.color[1]) == "userdata" then
			return opts.color
		end
		return { util.vec3(opts.color) }
	end
	return palette
end

M.FIRE_COLORS = FIRE_2D
M.ENERGY_COLORS = ENERGY_2D

function M.fire_trail(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local f = opts.factory or factory("fire", mode)
	local s = mode == "2d" and 8 or 0.09
	return {
		mode = mode,
		pool = true,
		factory = f,
		emitter = {
			type = "point",
			max_particles = choose(opts, "max_particles", 128),
			orient = false,
		},
		particle = {
			emit_rate = choose(opts, "rate", 50),
			emit_qty = 1,
			emit_delay = 0.1,
			time_in = 0,
			time_life = choose(opts, "life", 0.45),
			time_out = 0.2,
			alpha_in = 0.9,
			alpha_life = 0.55,
			alpha_out = 0,
			scale_in = v3(s, s, s),
			scale_life = v3(s * 1.8, s * 1.8, s * 1.8),
			scale_out = v3(0, 0, 0),
			color = colors(opts, mode == "2d" and FIRE_2D or FIRE_3D),
			spin = v3(0, 0, 120),
		},
		movement = { type = "none" },
	}
end

function M.energy_trail(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local f = opts.factory or factory("glow", mode)
	local s = mode == "2d" and 9 or 0.08
	return {
		mode = mode,
		pool = true,
		factory = f,
		emitter = { type = "point", max_particles = choose(opts, "max_particles", 128), orient = false },
		particle = {
			emit_rate = choose(opts, "rate", 55),
			emit_qty = 1,
			emit_delay = 0.1,
			time_in = 0,
			time_life = choose(opts, "life", 0.35),
			time_out = 0.15,
			alpha_in = 0.9,
			alpha_life = 0.5,
			alpha_out = 0,
			scale_in = v3(s, s, s),
			scale_life = v3(s * 1.6, s * 1.6, s * 1.6),
			scale_out = v3(0, 0, 0),
			color = colors(opts, mode == "2d" and ENERGY_2D or ENERGY_3D),
			spin = v3(0, 0, 90),
		},
		movement = { type = "none" },
	}
end

local function impact(opts, mode, f, palette, speed_min, speed_max)
	local s = mode == "2d" and 10 or 0.08
	local l = mode == "2d" and 32 or 0.5
	return {
		mode = mode,
		pool = true,
		factory = f,
		emitter = { type = "sphere", radius = mode == "2d" and 8 or 0.05, max_particles = choose(opts, "max_particles", 48) },
		particle = {
			emit_qty = choose(opts, "qty", 18),
			emit_delay = 0.1,
			emit_repeat = 1,
			time_in = 0,
			time_life = 0.3,
			time_out = 0.35,
			alpha_in = 1,
			alpha_life = 0.9,
			alpha_out = 0,
			scale_in = v3(s, s, s),
			scale_life = v3(l, l, l),
			scale_out = v3(0, 0, 0),
			color = colors(opts, palette),
			spin = v3(0, 0, 180),
		},
		movement = {
			type = "radial",
			speed = { { speed_min, speed_max } },
			gravity = mode == "2d" and v3(0, -220, 0) or v3(0, -2.5, 0),
			drag = 0.5,
			rotate_to_direction = true,
		},
	}
end

function M.fire_impact(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	return impact(opts, mode, opts.factory or factory("fire", mode),
		mode == "2d" and FIRE_2D or FIRE_3D,
		mode == "2d" and 120 or 1.5, mode == "2d" and 340 or 5)
end

function M.energy_impact(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	return impact(opts, mode, opts.factory or factory("glow", mode),
		mode == "2d" and ENERGY_2D or ENERGY_3D,
		mode == "2d" and 140 or 1.8, mode == "2d" and 380 or 5.5)
end

function M.hit_spark(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local f = opts.factory or factory("glow", mode)
	local s = mode == "2d" and 7 or 0.06
	local movement
	if mode == "2d" then
		movement = {
			type = "angle_seq",
			angle = { { 0, 360 } },
			angle_increment = 24,
			speed = { { 180, 420 } },
			gravity = v3(0, -450, 0),
			drag = 0.3,
			rotate_to_direction = true,
		}
	else
		movement = {
			type = "radial",
			speed = { { 1.2, 3.6 } },
			gravity = v3(0, -3, 0),
			drag = 0.3,
			rotate_to_direction = true,
		}
	end
	return {
		mode = mode,
		pool = true,
		factory = f,
		emitter = { type = mode == "2d" and "point" or "sphere", radius = 0.05, max_particles = 48 },
		particle = {
			emit_qty = choose(opts, "qty", 16),
			emit_delay = 0.1,
			emit_repeat = 1,
			time_in = 0,
			time_life = 0.18,
			time_out = 0.15,
			alpha_in = 1,
			alpha_life = 1,
			alpha_out = 0,
			scale_in = v3(s, s, s),
			scale_life = v3(s * 1.6, s * 1.6, s * 1.6),
			scale_out = v3(0, 0, 0),
			color = colors(opts, SPARK),
			stretch_with_velocity = true,
			stretch_scale = mode == "2d" and 0.01 or 0.08,
			spin = v3(0, 0, 240),
		},
		movement = movement,
	}
end

function M.shockwave(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local s = mode == "2d" and 20 or 1
	return {
		mode = mode,
		pool = true,
		factory = opts.factory or factory("shockwave", mode),
		emitter = { type = "point", max_particles = 1 },
		particle = {
			emit_qty = 1,
			emit_delay = 1,
			emit_repeat = 1,
			time_in = 0.05,
			time_life = 0.35,
			time_out = 0.2,
			alpha_in = 1,
			alpha_life = 1,
			alpha_out = 0,
			scale_in = v3(s * 0.2, s * 0.2, s * 0.2),
			scale_life = v3(s * 3, s * 3, s * 3),
			scale_out = v3(s * 4, s * 4, s * 4),
			color = colors(opts, { v3(0.5, 0.8, 1.0) }),
			billboard = mode == "3d",
		},
		movement = { type = "none" },
	}
end

function M.muzzle_flash(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local s = mode == "2d" and 14 or 0.2
	return {
		mode = mode,
		pool = true,
		factory = opts.factory or factory("fire", mode),
		emitter = { type = "point", max_particles = 1 },
		particle = {
			emit_qty = 1,
			emit_delay = 1,
			emit_repeat = 1,
			time_in = 0.01,
			time_life = 0.08,
			time_out = 0.1,
			alpha_in = 1,
			alpha_life = 1,
			alpha_out = 0,
			scale_in = v3(s * 0.4, s * 0.4, s * 0.4),
			scale_life = v3(s, s, s),
			scale_out = v3(0, 0, 0),
			color = colors(opts, mode == "2d" and FIRE_2D or FIRE_3D),
		},
		movement = { type = "none" },
	}
end

function M.dust(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local s = mode == "2d" and 6 or 0.04
	return {
		mode = mode,
		pool = false,
		factory = opts.factory or factory("cube", mode),
		emitter = {
			type = "box",
			size = mode == "2d" and v3(60, 4, 0) or v3(0.5, 0.02, 0.5),
			max_particles = choose(opts, "max_particles", 40),
		},
		particle = {
			emit_qty = choose(opts, "qty", 10),
			emit_delay = 0.1,
			emit_repeat = 1,
			time_in = 0.1,
			time_life = 0.3,
			time_out = 0.5,
			alpha_in = 0,
			alpha_life = 0.6,
			alpha_out = 0,
			scale_in = v3(s, s, s),
			scale_life = v3(s * 2, s * 2, s * 2),
			scale_out = v3(s * 0.5, s * 0.5, s * 0.5),
			color = { util.vec3(opts.color or v3(0.45, 0.38, 0.3)) },
			spin = v3(40, 30, 0),
		},
		movement = {
			type = mode == "2d" and "angle" or "direction",
			angle = { 270 },
			direction = { v3(0, 1, 0) },
			spread = 70,
			speed = mode == "2d" and { { 20, 80 } } or { { 0.2, 1.0 } },
			gravity = mode == "2d" and v3(0, -120, 0) or v3(0, -1.2, 0),
			drag = 0.6,
		},
	}
end

function M.fireball_projectile(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local core = opts.factory or factory("fire", mode)
	local particles = opts.particle_factory or factory("fire", mode)
	local cfg = {
		mode = mode,
		factory = core,
		particle_factory = particles,
		position = opts.position or opts.from,
		direction = opts.direction or v3(1, 0, 0),
		speed = choose(opts, "speed", mode == "2d" and 700 or 7),
		lifetime = choose(opts, "lifetime", 2.2),
		gravity = opts.gravity,
		acceleration = opts.acceleration,
		scale = opts.scale or (mode == "2d" and v3(42, 42, 1) or v3(0.6, 0.6, 0.6)),
		color = opts.color or (mode == "2d" and v3(1.0, 0.5, 0.1) or v3(1.0, 0.45, 0.08)),
		face_direction = opts.face_direction,
		tint_property = opts.tint_property,
		physics = opts.physics,
		collision_id = opts.collision_id,
		hit_groups = opts.hit_groups,
		ignore_groups = opts.ignore_groups,
		pierce = opts.pierce,
		hit_cooldown = opts.hit_cooldown,
		on_spawn = opts.on_spawn,
		on_hit = opts.on_hit,
		on_destroy = opts.on_destroy,
		on_update = opts.on_update,
		homing = opts.homing,
		impact_factory = opts.impact_factory,
		trail = M.fire_trail({ mode = mode, factory = particles, color = opts.trail_color }),
		impact = M.fire_impact({ mode = mode, factory = particles, color = opts.impact_color }),
	}
	if opts.muzzle ~= false then
		cfg.muzzle = M.muzzle_flash({ mode = mode, factory = particles, color = opts.color })
	end
	return cfg
end

function M.hadouken_projectile(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	local core = opts.factory or factory("glow", mode)
	local particles = opts.particle_factory or factory("glow", mode)
	return {
		mode = mode,
		factory = core,
		particle_factory = particles,
		position = opts.position or opts.from,
		direction = opts.direction or v3(1, 0, 0),
		speed = choose(opts, "speed", mode == "2d" and 820 or 9),
		lifetime = choose(opts, "lifetime", 2.4),
		gravity = opts.gravity,
		acceleration = opts.acceleration,
		scale = opts.scale or (mode == "2d" and v3(58, 58, 1) or v3(0.8, 0.8, 0.8)),
		color = opts.color or v3(0.25, 0.7, 1.0),
		face_direction = opts.face_direction,
		tint_property = opts.tint_property,
		physics = opts.physics,
		collision_id = opts.collision_id,
		hit_groups = opts.hit_groups,
		ignore_groups = opts.ignore_groups,
		pierce = choose(opts, "pierce", 1),
		hit_cooldown = opts.hit_cooldown,
		on_spawn = opts.on_spawn,
		on_hit = opts.on_hit,
		on_destroy = opts.on_destroy,
		on_update = opts.on_update,
		homing = opts.homing,
		impact_factory = opts.impact_factory,
		trail = M.energy_trail({ mode = mode, factory = particles, color = opts.trail_color }),
		impact = M.energy_impact({ mode = mode, factory = particles, color = opts.impact_color }),
		muzzle = opts.muzzle ~= false
			and M.muzzle_flash({ mode = mode, factory = particles, color = opts.color })
			or nil,
	}
end

function M.lightning(opts)
	opts = opts or {}
	local mode = opts.mode or "2d"
	return {
		mode = mode,
		factory = opts.factory or factory("beam", mode),
		from = opts.from,
		to = opts.to,
		segments = choose(opts, "segments", 12),
		width = opts.width or (mode == "2d" and 7 or 0.07),
		jitter = choose(opts, "jitter", 0.12),
		duration = choose(opts, "duration", 0.18),
		color = opts.color or (mode == "2d" and v3(0.45, 0.8, 1.0) or v3(0.55, 0.85, 1.0)),
		alpha = choose(opts, "alpha", 1),
		flicker = opts.flicker,
		seed = opts.seed,
	}
end

return M
