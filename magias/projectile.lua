-- Magias projectiles: a single game object that travels, emits a trail and
-- reacts to 2D physics collisions. Projectile prototypes can be sprites,
-- models or meshes and may contain a dynamic collision object.

local util = require("magias.util")
local effect = require("magias.effect")
local physics_events = require("magias.physics_events")
local runtime = require("magias.runtime")

local M = {}

local v3 = vmath.vector3
local v4 = vmath.vector4

local function factory_config(config)
	local factory = config.factory
	if type(factory) == "string" then
		factory = { url = factory }
	end
	if not factory then
		factory = {
			url = config.factory_url,
			component_id = config.component_id or config.sprite_id,
			type = config.component_type,
			collisionobject_id = config.collisionobject_id,
		}
	end
	factory.component_id = factory.component_id or factory.sprite_id or config.component_id or config.sprite_id
	factory.type = factory.type or config.component_type or "model"
	assert(factory.url, "magias: projectile factory.url is required")
	assert(factory.component_id, "magias: projectile factory.component_id is required")
	return factory
end

local function to_set(list)
	if not list then return nil end
	local set = {}
	for i = 1, #list do
		set[util.hash(list[i])] = true
	end
	return set
end

local function emitter_definitions(definition, factory)
	if definition == nil then return nil end
	local defs = definition
	if type(definition) == "table" and (definition.emitters or definition.emitter or definition.particle or definition.factory) then
		if definition.emitters then
			defs = definition.emitters
		else
			defs = { definition }
		end
	end
	if type(defs) ~= "table" then return nil end
	local out = {}
	for i = 1, #defs do
		local cfg = util.copy(defs[i])
		if factory and not cfg.factory then
			cfg.factory = factory
		end
		out[#out + 1] = cfg
	end
	return out
end

local function color4(value)
	if value == nil then
		return v4(1, 1, 1, 1)
	end
	if type(value) == "userdata" then
		-- vector3 raises on .w access, so probe before reading the alpha.
		local ok, alpha = pcall(function() return value.w end)
		return v4(value.x, value.y, value.z, ok and alpha or 1)
	end
	local v = util.vec3(value)
	return v4(v.x, v.y, v.z, tonumber(value[4] or value.w) or 1)
end

function M.create(config)
	config = config or {}
	local factory_cfg = factory_config(config)
	local mode = config.mode or (factory_cfg.type == "sprite" and "2d" or "3d")
	if mode ~= "2d" and mode ~= "3d" then
		error("magias: projectile mode must be '2d' or '3d'", 3)
	end
	if config.homing ~= nil and type(config.homing) ~= "table" then
		error("magias: projectile homing must be a table ({ target = ..., turn_rate = ... })", 3)
	end

	local P = {
		alive = true,
		age = 0,
		mode = mode,
		factory = factory_cfg,
		component_type = factory_cfg.type,
		speed = tonumber(config.speed) or (mode == "2d" and 600 or 6),
		direction = util.normalize(config.direction or v3(0, 1, 0)),
		gravity = util.vec3(config.gravity or v3(0, 0, 0)),
		acceleration = util.vec3(config.acceleration or v3(0, 0, 0)),
		lifetime = tonumber(config.lifetime) or 3,
		pierce = config.pierce or 0,
		hit_cooldown = tonumber(config.hit_cooldown) or 0.05,
		hit_groups = to_set(config.hit_groups),
		ignore_groups = to_set(config.ignore_groups),
		on_hit = config.on_hit,
		on_spawn = config.on_spawn,
		on_destroy = config.on_destroy,
		on_update = config.on_update,
		homing = config.homing,
		last_hits = {},
		effects = {},
	}
	P.velocity = P.direction * P.speed
	P.position = config.position and util.vec3(config.position)
		or config.from and util.vec3(config.from)
		or (go.get_world_position() + util.vec3(config.offset or v3(0, 0, 0)))
	P.pos = P.position
	P.scale = util.vec3(config.scale or v3(1, 1, 1))
	P.color = color4(config.color or config.tint or v3(1, 1, 1))
	P.rotation = util.rotation_from_direction(P.direction, mode)
	P.face_direction = config.face_direction ~= false

	-- Create the projectile game object.
	local id = factory.create(factory_cfg.url)
	P.id = id
	P.game_object = id
	P.component_url = msg.url(nil, id, factory_cfg.component_id)
	P.collision_id = config.collision_id or factory_cfg.collisionobject_id
	P.collision_url = P.collision_id and msg.url(nil, id, P.collision_id) or nil
	if (config.physics == true or type(config.physics) == "table") and not P.collision_url then
		error("magias: projectile physics requires a collision object id", 3)
	end
	P.physics = (config.physics == true or type(config.physics) == "table") and P.collision_url ~= nil

	go.set_position(P.pos, id)
	go.set_rotation(P.rotation, id)
	go.set_scale(P.scale, id)
	if P.color then
		local c = P.color
		go.set(P.component_url, config.tint_property or "tint", v4(c.x, c.y, c.z, c.w))
	end

	-- Trail/aura emitters follow the projectile.
	local trail_def = config.trail
	if trail_def == nil and config.aura then trail_def = config.aura end
	if trail_def ~= nil then
		if type(trail_def) == "function" then trail_def = trail_def(P) end
		local defs = emitter_definitions(trail_def, config.particle_factory or factory_cfg)
		if defs and #defs > 0 then
			P.trail = effect.create({ emitters = defs, anchor = function() return P.pos end })
			P.trail:start()
		end
	end

	-- Physics collision handling through the shared dispatcher.
	local function on_physics_event(event, other, self_side)
		if not P.alive then return end
		if P.ignore_groups and P.ignore_groups[other.group] then return end
		if P.hit_groups and not P.hit_groups[other.group] then return end
		local now = P.age
		local last = P.last_hits[other.id]
		if last and now - last < P.hit_cooldown then return end
		P.last_hits[other.id] = now

		local info = {
			projectile = P,
			event = event,
			position = self_side.position or other.position or P.pos,
			normal = self_side.normal or -P.direction,
			other_id = other.id,
			other_group = other.group,
			other_position = other.position,
		}
		if P.on_hit and P.on_hit(info) == false then
			return
		end

		P:spawn_effect(config.impact, info.position, info)
		if P.pierce > 0 then
			P.pierce = P.pierce - 1
		else
			P:destroy("hit", info)
		end
	end

	if P.physics then
		physics_events.register(id, on_physics_event)
		go.set(P.collision_url, "linear_velocity", P.velocity)
	end

	function P:spawn_effect(definition, position, info)
		if definition == nil then return nil end
		if type(definition) == "function" then
			definition = definition(P, info)
		end
		if definition == nil then return nil end
		local defs = emitter_definitions(definition, config.impact_factory or config.particle_factory or factory_cfg)
		if not defs or #defs == 0 then return nil end
		local fx = effect.create({ emitters = defs, anchor = position })
		fx:start()
		runtime.add(fx)
		return fx
	end

	function P:update(dt)
		-- Tolerate a dot call (P.update(dt)) from code that does not pass self.
		if type(self) == "number" and dt == nil then
			dt = self
		end
		if not P.alive then return end
		dt = tonumber(dt) or 0
		P.age = P.age + dt
		if P.age >= P.lifetime then
			P:destroy("lifetime")
			return
		end

		-- Homing: turn the direction toward a target.
		local homing = P.homing
		if homing then
			local target = homing.target
			if type(target) == "function" then target = target(P) end
			if target then
				local desired = util.normalize(util.vec3(target) - P.pos)
				local turn = math.min(1, (tonumber(homing.turn_rate) or 4) * dt)
				P.direction = util.normalize(P.direction + (desired - P.direction) * turn)
				if homing.acceleration then
					P.speed = P.speed + tonumber(homing.acceleration) * dt
				end
				P.velocity = P.direction * P.speed
			end
		end

		if P.physics then
			-- Box2D owns collision detection, but Magias keeps ownership of the
			-- velocity so world gravity does not drag projectiles off course.
			-- Re-setting it every frame also overrides gravity applied by the
			-- physics world during the previous step.
			if not homing then
				P.velocity = P.velocity + (P.gravity + P.acceleration) * dt
			end
			go.set(P.collision_url, "linear_velocity", P.velocity)
			P.pos = go.get_world_position(P.id)
		else
			P.velocity = P.velocity + P.gravity * dt + P.acceleration * dt
			P.pos = P.pos + P.velocity * dt
			if vmath.length(P.velocity) > 0.000001 then
				P.direction = util.normalize(P.velocity)
			end
			go.set_position(P.pos, P.id)
		end

		if P.face_direction then
			P.rotation = util.rotation_from_direction(P.direction, P.mode)
			go.set_rotation(P.rotation, P.id)
		end

		if P.trail then P.trail:update(dt) end
		if P.on_update then P.on_update(P, dt) end
	end

	function P:destroy(reason, info)
		if not P.alive then return end
		P.alive = false
		if P.trail then
			P.trail:clean()
			P.trail = nil
		end
		if P.physics then
			physics_events.unregister(P.id)
		end
		go.delete(P.id)
		if P.on_destroy then
			P.on_destroy(P, reason, info)
		end
	end

	function P:is_alive()
		return P.alive
	end

	function P:get_position()
		return P.pos
	end

	function P:set_direction(direction)
		P.direction = util.normalize(direction)
		P.velocity = P.direction * P.speed
		if P.physics and P.collision_url then
			go.set(P.collision_url, "linear_velocity", P.velocity)
		end
	end

	function P:set_speed(speed)
		P.speed = tonumber(speed) or P.speed
		P.velocity = P.direction * P.speed
		if P.physics and P.collision_url then
			go.set(P.collision_url, "linear_velocity", P.velocity)
		end
	end

	if P.on_spawn then
		P.on_spawn(P)
	end
	if config.muzzle then
		P:spawn_effect(config.muzzle, P.pos)
	end

	return P
end

return M
