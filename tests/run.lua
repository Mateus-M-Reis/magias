-- Headless test suite for Magias. Run from the repository root:
--   lua tests/run.lua
--   luajit tests/run.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local mock = require("tests.mock_defold")
mock.install()

local magias = require("magias.magias")
local fx = require("magias.fx")
local easing = require("magias.easing")
local v3 = vmath.vector3

local tests = {}
local failures = 0
local current_test

local function test(name, fn)
	tests[#tests + 1] = { name = name, fn = fn }
end

local function fail(message, level)
	error(message, (level or 1) + 1)
end

local function assert_true(value, message)
	if not value then
		fail(message or "expected a truthy value", 2)
	end
end

local function assert_false(value, message)
	if value then
		fail(message or "expected a falsy value", 2)
	end
end

local function assert_equal(actual, expected, message)
	if actual ~= expected then
		fail((message or "values differ") .. (": expected %s, got %s"):format(tostring(expected), tostring(actual)), 2)
	end
end

local function assert_near(actual, expected, tolerance, message)
	tolerance = tolerance or 0.0001
	if math.abs(actual - expected) > tolerance then
		fail((message or "values differ") .. (": expected %.6f, got %.6f"):format(expected, actual), 2)
	end
end

local function assert_error(fn, pattern)
	local ok, err = pcall(fn)
	if ok then
		fail("expected an error" .. (pattern and (" matching '" .. pattern .. "'") or ""), 2)
	end
	if pattern and not tostring(err):find(pattern, 1, true) then
		fail(("error did not match '%s': %s"):format(pattern, tostring(err)), 2)
	end
end

local function deep_merge(dst, src)
	for k, v in pairs(src or {}) do
		if type(v) == "table" and type(dst[k]) == "table" then
			deep_merge(dst[k], v)
		else
			dst[k] = v
		end
	end
	return dst
end

local function config(overrides)
	local c = {
		mode = "3d",
		pool = false,
		factory = {
			url = "/cube_factory#factory",
			component_id = "model",
			type = "model",
		},
		emitter = {
			max_particles = 32,
		},
		particle = {
			emit_qty = 1,
			emit_delay = 1,
			emit_repeat = 1,
			time_in = 0,
			time_life = 1,
			time_out = 0,
			alpha_in = 1,
			alpha_life = 1,
			alpha_out = 0,
			scale_in = v3(0.1, 0.1, 0.1),
			scale_life = v3(0.2, 0.2, 0.2),
			scale_out = v3(0, 0, 0),
			color = { v3(1, 0, 0) },
		},
		movement = {
			type = "direction",
			direction = { v3(1, 0, 0) },
			spread = 0,
			speed = { 1 },
			gravity = v3(0, 0, 0),
			drag = 0,
		},
	}
	deep_merge(c, overrides)
	return c
end

local function first_particle(emitter)
	return emitter.particles[1]
end

--------------------------------------------------------------------------------
-- Configuration
--------------------------------------------------------------------------------

test("creates a 3D model emitter with cube-friendly defaults", function()
	local e = magias.create({ factory = { url = "/f", component_id = "model" } })
	assert_equal(e.mode, "3d")
	assert_equal(e.component_type, "model")
	assert_equal(e.emitter.type, "point")
	assert_equal(e.movement.type, "direction")
	assert_equal(e.update_method, "per_frame")
	assert_true(e.seed ~= nil, "seed should be set")
	e:clean()
end)

test("defaults to the bundled cube factory", function()
	local e = magias.create({})
	assert_equal(e.mode, "3d")
	assert_equal(e.component_type, "model")
	assert_equal(e.factory_url, magias.DEFAULT_FACTORY)
	assert_equal(e.component_id, "model")
	e:start()
	assert_equal(e:count(), 2)
	e:clean()
end)

test("accepts a factory URL string", function()
	local e = magias.create({ factory = "/f#factory", component_id = "model" })
	assert_equal(e.factory_url, "/f#factory")
end)

test("infers 2D for sprite prototypes", function()
	local e = magias.create({ factory = { url = "/f", component_id = "sprite", type = "sprite" } })
	assert_equal(e.mode, "2d")
	assert_equal(e.movement.type, "angle")
end)

test("rejects sprite particles in 3D", function()
	assert_error(function()
		magias.create({ mode = "3d", factory = { url = "/f", component_id = "sprite", type = "sprite" } })
	end, "sprite particles are 2D")
end)

test("rejects 3D physics for now", function()
	assert_error(function()
		magias.create({ mode = "3d", update_method = "physics", factory = { url = "/f", component_id = "model" } })
	end, "physics update method")
end)

test("rejects unknown emitter shapes", function()
	assert_error(function()
		magias.create({ emitter = { type = "banana" }, factory = { url = "/f", component_id = "model" } })
	end, "unknown emitter.type")
end)

test("requires a component id", function()
	assert_error(function()
		magias.create({ factory = { url = "/f" } })
	end, "component_id")
end)

--------------------------------------------------------------------------------
-- Movement and lifetime
--------------------------------------------------------------------------------

test("integrates direction and speed", function()
	local e = magias.create(config())
	e:start()
	assert_equal(e:count(), 1)
	e:update(0.5)
	assert_near(first_particle(e).pos.x, 0.5, 0.00001)
	assert_near(first_particle(e).pos.y, 0, 0.00001)
	e:clean()
end)

test("applies gravity per second squared", function()
	local e = magias.create(config({
		particle = { time_life = 2 },
		movement = { type = "direction", speed = { 0 }, gravity = v3(0, -10, 0) },
	}))
	e:start()
	e:update(0.5)
	local p = first_particle(e)
	assert_near(p.velocity.y, -5, 0.00001)
	assert_near(p.pos.y, -1.25, 0.00001)
	e:clean()
end)

test("applies drag exponentially", function()
	local e = magias.create(config({
		particle = { time_life = 2 },
		movement = { speed = { 10 }, drag = 1 },
	}))
	e:start()
	e:update(1)
	local p = first_particle(e)
	assert_near(vmath.length(p.velocity), 10 / math.exp(1), 0.00001)
	e:clean()
end)

test("uses the Acid Rain angle convention in 2D", function()
	local up = magias.create(config({
		mode = "2d",
		emitter = { max_particles = 8 },
		particle = { time_life = 2, scale_in = v3(8, 8, 8), scale_life = v3(8, 8, 8) },
		movement = { type = "angle", angle = { 270 }, speed = { 3 } },
	}))
	up:start()
	up:update(1)
	assert_near(first_particle(up).pos.y, 3, 0.00001)
	up:clean()

	local down = magias.create(config({
		mode = "2d",
		particle = { time_life = 2, scale_in = v3(8, 8, 8), scale_life = v3(8, 8, 8) },
		movement = { type = "angle", angle = { 90 }, speed = { 3 } },
	}))
	down:start()
	down:update(1)
	assert_near(first_particle(down).pos.y, -3, 0.00001)
	down:clean()
end)

test("advances an angle sequence", function()
	local e = magias.create(config({
		mode = "2d",
		emitter = { max_particles = 8 },
		particle = { time_life = 2, scale_in = v3(1, 1, 1), scale_life = v3(1, 1, 1) },
		movement = { type = "angle_seq", angle = { 0, 90 }, angle_increment = 1, speed = { 1 } },
	}))
	e:start()
	e:emit()
	assert_near(first_particle(e).direction.x, 1, 0.00001)
	assert_near(e.particles[2].direction.y, -1, 0.00001)
	e:clean()
end)

test("rotates world-space directions with the emitter", function()
	mock.set_emitter_transform(v3(0, 0, 0), vmath.quat_rotation_z(math.rad(90)))
	local e = magias.create(config({
		particle = { time_life = 2 },
		movement = { direction = { v3(1, 0, 0) }, speed = { 1 } },
	}))
	e:start()
	e:update(1)
	local p = first_particle(e)
	assert_near(p.pos.x, 0, 0.00001)
	assert_near(p.pos.y, 1, 0.00001)
	e:clean()
end)

test("rotates local offsets with the emitter", function()
	mock.set_emitter_transform(v3(0, 0, 0), vmath.quat_rotation_z(math.rad(90)))
	local e = magias.create(config({
		emitter = { offset = v3(1, 0, 0) },
		movement = { type = "none" },
	}))
	e:start()
	local p = first_particle(e)
	assert_near(p.pos.x, 0, 0.00001)
	assert_near(p.pos.y, 1, 0.00001)
	e:clean()
end)

test("parents particles in parent space", function()
	mock.set_emitter_transform(v3(5, 0, 0), vmath.quat_rotation_z(math.rad(90)))
	local e = magias.create(config({
		emitter = { space = "parent" },
		particle = { time_life = 2 },
		movement = { direction = { v3(1, 0, 0) }, speed = { 1 } },
	}))
	e:start()
	e:update(1)
	local p = first_particle(e)
	assert_equal(mock.get_object(p.id).parent, 1)
	assert_near(p.pos.x, 1, 0.00001)
	assert_near(p.pos.y, 0, 0.00001)
	local world = mock.go.get_world_position(p.id)
	assert_near(world.x, 5, 0.00001)
	assert_near(world.y, 1, 0.00001)
	e:clean()
end)

test("converts world targets into parent space", function()
	mock.set_emitter_transform(v3(10, 0, 0))
	local e = magias.create(config({
		emitter = { space = "parent" },
		particle = { time_life = 2 },
		movement = { type = "to_target", target = v3(5, 0, 0), target_space = "world", speed = { 1 } },
	}))
	e:start()
	e:update(1)
	assert_near(first_particle(e).pos.x, -1, 0.00001)
	e:clean()
end)

test("supports transition movement with easing", function()
	local e = magias.create(config({
		update_method = "transition",
		particle = { time_life = 2 },
		movement = { direction = { v3(1, 0, 0) }, speed = { 10 }, easing = "linear" },
	}))
	e:start()
	e:update(1)
	assert_near(first_particle(e).pos.x, 10, 0.00001)
	e:clean()
end)

test("supports to_target transition", function()
	local e = magias.create(config({
		update_method = "transition",
		particle = { time_life = 1 },
		movement = { type = "to_target", target = v3(10, 0, 0), speed = { 1 } },
	}))
	e:start()
	e:update(0.5)
	assert_near(first_particle(e).pos.x, 5, 0.00001)
	e:clean()
end)

test("supports custom movement functions", function()
	local e = magias.create(config({
		particle = { time_life = 2 },
		movement = {
			type = "custom_func",
			speed = { 0 },
			custom_func = function(ctx)
				return v3(0, -3, ctx.age)
			end,
		},
	}))
	e:start()
	e:update(0.5)
	local p = first_particle(e)
	assert_near(p.pos.y, -1.5, 0.00001)
	assert_near(p.pos.z, 0.25, 0.00001)
	e:clean()
end)

test("retires particles after their lifetime", function()
	local e = magias.create(config({
		particle = { time_life = 0.1 },
	}))
	e:start()
	assert_equal(e:count(), 1)
	e:update(0.2)
	assert_equal(e:count(), 0)
	e:clean()
end)

--------------------------------------------------------------------------------
-- Emission and pooling
--------------------------------------------------------------------------------

test("caps the active particle count", function()
	local e = magias.create(config({
		emitter = { max_particles = 3 },
		particle = { emit_qty = 10 },
	}))
	e:start()
	assert_equal(e:count(), 3)
	e:clean()
end)

test("repeats a fixed number of emission bursts", function()
	local e = magias.create(config({
		particle = { emit_qty = 1, emit_delay = 0.1, emit_repeat = 3, time_life = 10 },
	}))
	e:start()
	e:update(0.25)
	assert_equal(e:count(), 3)
	assert_false(e.running, "emitter should stop after emit_repeat bursts")
	e:clean()
end)

test("reuses pooled game objects", function()
	mock.reset()
	local e = magias.create(config({
		pool = true,
		particle = { time_life = 0.1, emit_qty = 1 },
	}))
	e:start()
	local first_id = first_particle(e).id
	assert_equal(mock.get_factory_count(), 1)
	e:update(0.2)
	assert_equal(e:count(), 0)
	assert_equal(#e.free, 1)
	e:emit()
	assert_equal(e:count(), 1)
	assert_equal(first_particle(e).id, first_id)
	assert_equal(mock.get_factory_count(), 1)
	e:clean()
end)

test("deletes game objects when pooling is off", function()
	mock.reset()
	local e = magias.create(config({
		pool = false,
		particle = { time_life = 0.1 },
	}))
	e:start()
	local id = first_particle(e).id
	e:update(0.2)
	assert_true(mock.get_object(id).deleted, "particle should be deleted")
	e:clean()
end)

test("clean deletes active and pooled particles", function()
	mock.reset()
	local e = magias.create(config({
		pool = true,
		particle = { time_life = 0.1 },
	}))
	e:start()
	e:update(0.2)
	assert_equal(mock.count_factory_objects(), 1)
	e:clean()
	assert_equal(mock.count_factory_objects(), 0)
	assert_equal(e:count(), 0)
end)

--------------------------------------------------------------------------------
-- Advanced emitter features
--------------------------------------------------------------------------------

test("anchors emitters to functions, URLs and positions", function()
	local e = magias.create(config({
		emitter = { anchor = function() return v3(40, 20, 0) end },
	}))
	e:start()
	assert_near(first_particle(e).pos.x, 40, 0.00001)
	assert_near(first_particle(e).pos.y, 20, 0.00001)
	e:clean()

	mock.go.set_position(v3(100, 50, 0), 77)
	local f = magias.create(config({
		emitter = { anchor = msg.url(nil, 77, nil) },
	}))
	f:start()
	assert_near(first_particle(f).pos.x, 100, 0.00001)
	assert_near(first_particle(f).pos.y, 50, 0.00001)
	f:clean()

	local g = magias.create(config({
		emitter = { anchor = v3(7, 8, 0) },
	}))
	g:start()
	assert_near(first_particle(g).pos.x, 7, 0.00001)
	assert_near(first_particle(g).pos.y, 8, 0.00001)
	g:clean()
end)

test("supports rate-based emission and duration", function()
	local e = magias.create(config({
		emitter = { duration = 0.2 },
		particle = { emit_rate = 20, emit_repeat = 0, time_life = 10 },
	}))
	e:start()
	assert_equal(e:count(), 0)
	e:update(0.1)
	assert_equal(e:count(), 2)
	-- The second frame runs past the 0.2 s window; only the part inside it counts.
	e:update(0.15)
	assert_false(e.running)
	assert_equal(e:count(), 4)
	e:clean()
end)

test("rejects emit_rate combined with emit_repeat", function()
	assert_error(function()
		magias.create(config({ particle = { emit_rate = 20 } }))
	end, "emit_rate and particle.emit_repeat cannot be combined")
end)

test("supports start delay", function()
	local e = magias.create(config({
		emitter = { start_delay = 0.2 },
		particle = { time_life = 10 },
	}))
	e:start()
	assert_equal(e:count(), 0)
	e:update(0.1)
	assert_equal(e:count(), 0)
	e:update(0.15)
	assert_equal(e:count(), 1)
	e:clean()
end)

test("emits radially from the emitter shape", function()
	local e = magias.create(config({
		emitter = { type = "box", size = v3(2, 2, 2), max_particles = 20 },
		particle = { time_life = 10 },
		movement = { type = "radial", speed = { 2 } },
	}))
	e:emit(20)
	for _, p in ipairs(e.particles) do
		assert_true(vmath.dot(p.pos, p.velocity) > 0, "radial particle should move outwards")
	end
	e:clean()
end)

test("applies radial, vortex and acceleration modifiers", function()
	local radial = magias.create(config({
		emitter = { offset = v3(1, 0, 0) },
		particle = { time_life = 10 },
		movement = { type = "none", modifiers = {
			{ type = "radial", position = v3(0, 0, 0), magnitude = 10 },
		} },
	}))
	radial:start()
	radial:update(0.5)
	assert_near(first_particle(radial).velocity.x, 5, 0.00001)
	radial:clean()

	local vortex = magias.create(config({
		emitter = { offset = v3(1, 0, 0) },
		particle = { time_life = 10 },
		movement = { type = "none", modifiers = {
			{ type = "vortex", position = v3(0, 0, 0), axis = v3(0, 0, 1), magnitude = 10 },
		} },
	}))
	vortex:start()
	vortex:update(0.5)
	assert_near(first_particle(vortex).velocity.y, 5, 0.00001)
	vortex:clean()

	local accel = magias.create(config({
		particle = { time_life = 10 },
		movement = { type = "none", modifiers = {
			{ type = "acceleration", acceleration = v3(0, -10, 0) },
		} },
	}))
	accel:start()
	accel:update(0.5)
	assert_near(first_particle(accel).velocity.y, -5, 0.00001)
	accel:clean()
end)

test("supports lifetime curves for alpha, scale and color", function()
	local e = magias.create(config({
		particle = {
			time_in = 0,
			time_life = 1,
			time_out = 0,
			curves = {
				alpha = { 0, 1 },
				scale = { v3(1, 1, 1), v3(3, 3, 3) },
				color = { v3(1, 0, 0), v3(0, 0, 1) },
			},
		},
	}))
	e:start()
	e:update(0.5)
	local obj = mock.get_object(first_particle(e).id)
	local tint = obj.props["model"]["tint"]
	assert_near(tint.w, 0.5, 0.00001)
	assert_near(tint.x, 0.5, 0.00001)
	assert_near(tint.z, 0.5, 0.00001)
	assert_near(obj.scale.x, 2, 0.00001)
	e:clean()
end)

test("stretches particles with their velocity", function()
	local e = magias.create(config({
		mode = "2d",
		factory = { type = "sprite" },
		particle = {
			time_life = 10,
			scale_in = v3(1, 1, 1),
			scale_life = v3(1, 1, 1),
			scale_out = v3(1, 1, 1),
			stretch_with_velocity = true,
			stretch_scale = 0.1,
		},
		movement = { type = "direction", direction = { v3(1, 0, 0) }, speed = { 10 } },
	}))
	e:start()
	e:update(0.5)
	local obj = mock.get_object(first_particle(e).id)
	assert_near(obj.scale.x, 2, 0.00001)
	assert_near(obj.scale.y, 1, 0.00001)
	e:clean()
end)

test("billboards particles toward the camera", function()
	mock.add_camera(v3(0, 0, 10))
	local e = magias.create(config({
		particle = { time_life = 10, billboard = true },
		movement = { type = "none" },
	}))
	e:start()
	e:update(0.1)
	local p = first_particle(e)
	local forward = vmath.rotate(p.quat, v3(0, 0, 1))
	local to_camera = vmath.normalize(v3(0, 0, 10) - p.pos)
	assert_near(vmath.dot(forward, to_camera), 1, 0.01)
	e:clean()
end)

--------------------------------------------------------------------------------
-- Visual state
--------------------------------------------------------------------------------

test("sets tint and scale on spawn", function()
	local e = magias.create(config())
	e:start()
	local p = first_particle(e)
	local obj = mock.get_object(p.id)
	local tint = obj.props["model"]["tint"]
	assert_near(tint.x, 1, 0.00001)
	assert_near(tint.w, 1, 0.00001)
	assert_near(obj.scale.x, 0.1, 0.00001)
	e:clean()
end)

test("expands numeric scales to uniform vectors", function()
	local e = magias.create(config({
		particle = {
			scale_in = 2,
			scale_life = 4,
			scale_out = 0,
			time_life = 5,
		},
	}))
	e:start()
	local obj = mock.get_object(first_particle(e).id)
	assert_near(obj.scale.x, 2, 0.00001)
	assert_near(obj.scale.y, 2, 0.00001)
	assert_near(obj.scale.z, 2, 0.00001)
	e:clean()
end)

test("interpolates alpha and scale during time_in", function()
	local e = magias.create(config({
		particle = {
			time_in = 1,
			time_life = 1,
			alpha_in = 0,
			alpha_life = 1,
			scale_in = v3(1, 1, 1),
			scale_life = v3(2, 2, 2),
		},
	}))
	e:start()
	e:update(0.5)
	local obj = mock.get_object(first_particle(e).id)
	assert_near(obj.props["model"]["tint"].w, 0.5, 0.00001)
	assert_near(obj.scale.x, 1.5, 0.00001)
	e:clean()
end)

test("switches sprite animations by lifetime phase", function()
	local e = magias.create(config({
		mode = "2d",
		factory = { type = "sprite" },
		particle = {
			time_in = 0.1,
			time_life = 0.1,
			time_out = 0.1,
			animation_in = { "in" },
			animation_life = { "life" },
			animation_out = { "out" },
		},
		movement = { type = "none" },
	}))
	e:start()
	local p = first_particle(e)
	assert_equal(mock.get_object(p.id).animation, "in")
	e:update(0.15)
	assert_equal(mock.get_object(p.id).animation, "life")
	e:update(0.1)
	assert_equal(mock.get_object(p.id).animation, "out")
	e:update(0.1)
	assert_equal(e:count(), 0)
	e:clean()
end)

test("spins particles over time", function()
	local e = magias.create(config({
		particle = { time_life = 2, spin = v3(0, 0, 90) },
	}))
	e:start()
	e:update(1)
	local p = first_particle(e)
	assert_true(p.quat ~= nil)
	assert_near(p.quat.z, math.sin(math.rad(45)), 0.0001)
	e:clean()
end)

test("keeps 2D rotate_to_direction in the screen plane", function()
	local e = magias.create(config({
		mode = "2d",
		factory = { type = "sprite" },
		particle = { time_life = 2, scale_in = v3(1, 1, 1), scale_life = v3(1, 1, 1) },
		movement = { type = "direction", direction = { v3(0, 1, 0) }, speed = { 1 }, rotate_to_direction = true },
	}))
	e:start()
	local q = first_particle(e).quat
	assert_near(q.x, 0, 0.00001)
	assert_near(q.y, 0, 0.00001)
	assert_near(q.z, math.sin(math.rad(45)), 0.0001)
	assert_near(q.w, math.cos(math.rad(45)), 0.0001)
	e:clean()
end)

test("orients particles to their direction", function()
	local e = magias.create(config({
		particle = { time_life = 2 },
		movement = { direction = { v3(0, -1, 0) }, speed = { 1 }, rotate_to_direction = true },
	}))
	e:start()
	local p = first_particle(e)
	assert_true(p.quat ~= nil)
	-- Facing -Y should tilt the model's +Z forward vector downwards.
	local forward = vmath.rotate(p.quat, v3(0, 0, 1))
	assert_near(forward.y, -1, 0.01)
	e:clean()
end)

--------------------------------------------------------------------------------
-- Shapes and determinism
--------------------------------------------------------------------------------

test("samples particles inside a sphere", function()
	local e = magias.create(config({
		emitter = { type = "sphere", radius = 2, max_particles = 40 },
		particle = { time_life = 10 },
		movement = { type = "none" },
	}))
	e:emit(40)
	for _, p in ipairs(e.particles) do
		assert_true(vmath.length(p.pos) <= 2.00001, "particle outside sphere")
	end
	e:clean()
end)

test("samples particles on a 2D rectangle perimeter", function()
	local e = magias.create(config({
		mode = "2d",
		emitter = { type = "rectangle_edge", size = v3(100, 50, 0), max_particles = 20 },
		particle = { time_life = 10, scale_in = v3(1, 1, 1), scale_life = v3(1, 1, 1) },
		movement = { type = "none" },
	}))
	e:emit(20)
	for _, p in ipairs(e.particles) do
		local on_x = math.abs(math.abs(p.pos.x) - 50) < 0.001
		local on_y = math.abs(math.abs(p.pos.y) - 25) < 0.001
		assert_true(on_x or on_y, "particle not on rectangle edge")
	end
	e:clean()
end)

test("is deterministic with a seed", function()
	local function run()
		mock.reset()
		local e = magias.create(config({
			emitter = { type = "box", size = v3(4, 4, 4), seed = 12345, max_particles = 10 },
			particle = { time_life = 10 },
		}))
		e:emit(10)
		local out = {}
		for i, p in ipairs(e.particles) do
			out[i] = { p.pos.x, p.pos.y, p.pos.z }
		end
		e:clean()
		return out
	end
	local a, b = run(), run()
	for i = 1, #a do
		assert_near(a[i][1], b[i][1], 0)
		assert_near(a[i][2], b[i][2], 0)
		assert_near(a[i][3], b[i][3], 0)
	end
end)

--------------------------------------------------------------------------------
-- Easing
--------------------------------------------------------------------------------

test("resolves Defold easing constants and names", function()
	assert_equal(easing.resolve(0), 0)
	assert_equal(easing.resolve(go.EASING_OUTBACK), 34)
	assert_equal(easing.resolve("linear"), 0)
	assert_equal(easing.resolve("in_quad"), 1)
	assert_equal(easing.resolve("go.EASING_INOUTSINE"), 19)
end)

test("eases like Defold's lookup table", function()
	assert_near(easing.value(easing.resolve("linear"), 0.25), 0.25, 0.000001)
	assert_near(easing.value(easing.resolve("in_quad"), 0.5), 0.25, 0.01)
	assert_near(easing.value(easing.resolve("out_quad"), 0.5), 0.75, 0.01)
end)

test("supports custom easing tables", function()
	local e = easing.resolve({ 0, 1, 0 })
	assert_near(easing.value(e, 0.25), 0.5, 0.00001)
	assert_near(easing.value(e, 0.5), 1, 0.00001)
end)

test("rejects unknown easing names", function()
	assert_error(function() easing.resolve("banana") end, "unknown easing")
end)

--------------------------------------------------------------------------------
-- API compatibility
--------------------------------------------------------------------------------

test("samples a 2D circle exactly on its radius", function()
	local e = magias.create(config({
		mode = "2d",
		emitter = { type = "circle", size = v3(100, 100, 0), max_particles = 20, z_sort = false },
		particle = { time_life = 10, scale_in = v3(1, 1, 1), scale_life = v3(1, 1, 1) },
		movement = { type = "none" },
	}))
	e:emit(20)
	for _, p in ipairs(e.particles) do
		assert_near(math.sqrt(p.pos.x * p.pos.x + p.pos.y * p.pos.y), 50, 0.0001)
		assert_near(p.pos.z, 0, 0.00001)
	end
	e:clean()
end)

test("rejects zero total lifetime", function()
	assert_error(function()
		magias.create(config({ particle = { time_in = 0, time_life = 0, time_out = 0 } }))
	end, "lifetime must be greater than zero")
end)

test("pauses and resumes emission", function()
	local e = magias.create(config({
		particle = { emit_qty = 1, emit_delay = 0.1, emit_repeat = 0, time_life = 10 },
	}))
	e:start()
	assert_true(e:is_running())
	e:pause()
	assert_false(e:is_running())
	e:update(0.5)
	assert_equal(e:count(), 1)
	e:resume()
	assert_true(e:is_running())
	e:update(0.15)
	assert_equal(e:count(), 2)
	e:clean()
end)

test("sends a force in 2D physics mode", function()
	local e = magias.create(config({
		mode = "2d",
		factory = { type = "sprite", collisionobject_id = "collisionobject" },
		update_method = "physics",
		particle = { time_life = 2, scale_in = v3(1, 1, 1), scale_life = v3(1, 1, 1) },
		movement = { type = "angle", angle = { 270 }, speed = { 100 } },
	}))
	e:start()
	local found
	for _, message in ipairs(mock.go_state.messages) do
		if message.message == "apply_force" then
			found = message
		end
	end
	assert_true(found ~= nil, "apply_force was not sent")
	assert_near(found.data.force.y, 100, 0.00001)
	e:clean()
end)

test("supports dot and colon method calls", function()
	local e = magias.create(config({ particle = { time_life = 10 } }))
	e.start()
	assert_equal(e.count(), 1)
	e.update(0.1)
	e.stop()
	e.clean()
end)

test("iterates active particles", function()
	local e = magias.create(config({ particle = { time_life = 10, emit_qty = 3 } }))
	e:start()
	local n = 0
	for p in e:iterate() do
		assert_true(p.active)
		n = n + 1
	end
	assert_equal(n, 3)
	e:clean()
end)

test("runs the 3D example script", function()
	mock.reset()
	dofile("examples/3d_cubes/cubes.script")
	local self = {}
	init(self)
	assert_equal(#self.emitters, 4)
	for _ = 1, 30 do
		update(self, 1 / 30)
	end
	assert_true(self.emitters[1]:count() > 0, "3D cubes did not spawn")
	final(self)
	assert_equal(mock.count_factory_objects(), 0)
end)

test("holds 2D emitter movement while a key is down", function()
	mock.reset()
	mock.set_emitter_transform(v3(480, 190, 0))
	dofile("examples/2d_sprites/sprites.script")
	local self = {}
	init(self)
	on_input(self, hash("key-left"), { pressed = true })
	assert_true(self.input_left)
	on_input(self, hash("key-left"), { pressed = false, repeated = true })
	assert_true(self.input_left, "repeat events must not release the key")
	local before = go.get_position().x
	update(self, 0.1)
	assert_true(go.get_position().x < before, "emitter should move left")
	on_input(self, hash("key-left"), { released = true })
	assert_false(self.input_left)
	final(self)
end)

test("runs the 2D example script", function()
	mock.reset()
	dofile("examples/2d_sprites/sprites.script")
	local self = {}
	init(self)
	assert_equal(#self.emitters, 4)
	for _ = 1, 30 do
		update(self, 1 / 30)
	end
	assert_true(self.emitters[1]:count() > 0, "2D sprites did not spawn")
	final(self)
	assert_equal(mock.count_factory_objects(), 0)
end)

--------------------------------------------------------------------------------
-- Effects, projectiles and lightning
--------------------------------------------------------------------------------

test("creates and updates composite effects", function()
	local fx = fx.effect({
		duration = 0.2,
		emitters = {
			config({ particle = { time_life = 10 } }),
			config({ particle = { time_life = 10 } }),
		},
	})
	fx:start()
	assert_equal(#fx.emitters, 2)
	assert_true(fx:count() > 0)
	fx:update(0.3)
	assert_false(fx.running)
	assert_true(fx:count() > 0)
	fx:clean()
	assert_equal(fx:count(), 0)
end)

test("adds an emitter to a running effect", function()
	local group = fx.effect({
		duration = 10,
		emitters = { config({ particle = { time_life = 10 } }) },
	})
	group:start()
	local before = group:count()
	local emitter = group:add(config({ particle = { time_life = 10, emit_qty = 3 } }))
	assert_true(emitter ~= nil, "add should return the new emitter")
	assert_equal(#group.emitters, 2)
	assert_equal(group:count(), before + 3, "the new emitter should start in the running group")
	group:update() -- no argument: must not raise
	group:clean()
	assert_equal(group:count(), 0)
end)

test("moves a projectile, keeps tint alpha and expires it", function()
	local p = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model" },
		mode = "3d",
		position = v3(0, 0, 0),
		direction = v3(1, 0, 0),
		speed = 10,
		lifetime = 1,
		color = vmath.vector4(1, 0.5, 0.25, 0.4),
	})
	assert_true(p:is_alive())
	assert_near(mock.get_object(p.id).props["model"].tint.w, 0.4, 0.00001)
	p:update(0.5)
	assert_near(p:get_position().x, 5, 0.00001)
	p:update(0.6)
	assert_false(p:is_alive())
	assert_equal(mock.get_object(p.id).deleted, true)
end)

test("calls on_spawn once with the positioned projectile", function()
	local spawned = 0
	local p = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model" },
		mode = "3d",
		position = v3(1, 2, 3),
		on_spawn = function(projectile)
			spawned = spawned + 1
			assert_near(projectile:get_position().x, 1, 0.00001)
		end,
	})
	assert_equal(spawned, 1)
	p:destroy()
end)

test("steers a projectile through set_direction and set_speed", function()
	local p = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model" },
		mode = "3d",
		position = v3(0, 0, 0),
		direction = v3(1, 0, 0),
		speed = 10,
		lifetime = 5,
	})
	p:set_direction(v3(0, 0, -1))
	p:set_speed(20)
	p:update(0.5)
	local position = p:get_position()
	assert_near(position.x, 0, 0.00001, "set_direction must replace the travel axis")
	assert_near(position.z, -10, 0.00001, "set_speed must apply the new speed")
	p:destroy()
end)

test("passes the destroy reason and hit info to on_destroy", function()
	mock.reset()
	local reasons, infos = {}, {}
	local p = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model", collisionobject_id = "collisionobject" },
		mode = "2d",
		position = v3(0, 0, 0),
		physics = true,
		lifetime = 5,
		on_hit = function() return true end,
		on_destroy = function(_, reason, info)
			reasons[#reasons + 1] = reason
			infos[#infos + 1] = info
		end,
	})
	mock.emit_physics_events({
		{
			type = hash("contact_point_event"),
			a = { id = p.id, group = hash("projectile"), position = v3(1, 0, 0) },
			b = { id = 7, group = hash("enemy"), position = v3(1, 0, 0) },
		},
	})
	assert_equal(reasons[1], "hit")
	assert_true(infos[1] ~= nil, "the hit info must reach on_destroy")
	assert_equal(infos[1].other_id, 7)

	local q = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model" },
		mode = "3d",
		position = v3(0, 0, 0),
		lifetime = 0.1,
		on_destroy = function(_, reason) reasons[#reasons + 1] = reason end,
	})
	q:update(0.2)
	assert_equal(reasons[2], "lifetime")
end)

test("rejects a non-table homing config", function()
	assert_error(function()
		fx.projectile({
			factory = { url = "/f", component_id = "model", type = "model" },
			homing = true,
		})
	end, "magias: projectile homing must be a table")
end)

test("handles physics hit events and impact effects", function()
	mock.reset()
	local hit
	local p = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model", collisionobject_id = "collisionobject" },
		mode = "2d",
		position = v3(2, 0, 0),
		direction = v3(1, 0, 0),
		speed = 10,
		lifetime = 5,
		physics = true,
		hit_groups = { "enemy" },
		on_hit = function(info) hit = info end,
		impact = config({ particle = { time_life = 0.1, emit_qty = 2 } }),
	})
	mock.emit_physics_events({
		{
			type = hash("contact_point_event"),
			a = { id = p.id, group = hash("projectile"), position = v3(3, 0, 0), normal = v3(-1, 0, 0) },
			b = { id = 99, group = hash("enemy"), position = v3(3, 0, 0) },
		},
	})
	assert_true(hit ~= nil, "on_hit should run")
	assert_equal(hit.other_group, hash("enemy"))
	assert_false(p:is_alive())
	for _ = 1, 10 do fx.update(0.1) end
	assert_equal(require("magias.runtime").count(), 0)
end)

test("rebinds the physics listener for every world that registers", function()
	-- Each collection proxy owns a physics world, and reloading a proxy makes a
	-- new one, so registration must bind the listener again.
	local installs = 0
	local original = physics.set_event_listener
	physics.set_event_listener = function(callback)
		installs = installs + 1
		original(callback)
	end
	local ok, err = pcall(function()
		local factory = { url = "/f", component_id = "model", type = "model", collisionobject_id = "collisionobject" }
		local first = fx.projectile({ factory = factory, mode = "2d", physics = true, lifetime = 5 })
		local second = fx.projectile({ factory = factory, mode = "2d", physics = true, lifetime = 5 })
		assert_equal(installs, 2, "every projectile registration should bind a listener")
		first:destroy()
		second:destroy()
	end)
	physics.set_event_listener = original
	if not ok then error(err, 0) end
end)

test("does not rebind the listener from inside a hit handler", function()
	local installs = 0
	local original = physics.set_event_listener
	physics.set_event_listener = function(callback)
		installs = installs + 1
		original(callback)
	end
	local ok, err = pcall(function()
		local factory = { url = "/f", component_id = "model", type = "model", collisionobject_id = "collisionobject" }
		local spawned, child = 0, nil
		local p = fx.projectile({
			factory = factory,
			mode = "2d",
			physics = true,
			lifetime = 5,
			on_hit = function()
				spawned = spawned + 1
				child = fx.projectile({ factory = factory, mode = "2d", physics = true, lifetime = 5 })
				return true
			end,
		})
		assert_equal(installs, 1)
		mock.emit_physics_events({
			{
				type = hash("contact_point_event"),
				a = { id = p.id, group = hash("projectile"), position = v3(1, 0, 0) },
				b = { id = 11, group = hash("enemy"), position = v3(1, 0, 0) },
			},
		})
		assert_equal(spawned, 1, "the handler should run")
		assert_equal(installs, 1, "a hit handler must not rebind the listener mid-dispatch")
		p:destroy()
		if child then child:destroy() end
	end)
	physics.set_event_listener = original
	if not ok then error(err, 0) end
end)

test("ignores non-matching hit groups", function()
	mock.reset()
	local hit = false
	local p = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model", collisionobject_id = "collisionobject" },
		mode = "2d",
		position = v3(0, 0, 0),
		physics = true,
		hit_groups = { "enemy" },
		lifetime = 5,
		on_hit = function() hit = true end,
	})
	mock.emit_physics_events({
		{
			type = hash("contact_point_event"),
			a = { id = p.id, group = hash("projectile"), position = v3(0, 0, 0) },
			b = { id = 100, group = hash("wall") },
		},
	})
	assert_false(hit)
	assert_true(p:is_alive())
	p:destroy()
end)

test("creates, flickers and expires lightning", function()
	local L = fx.create_lightning({
		factory = { url = "/f", component_id = "model", type = "model" },
		mode = "2d",
		from = v3(0, 0, 0),
		to = v3(100, 0, 0),
		segments = 6,
		duration = 0.2,
		seed = 1,
	})
	L:start()
	assert_equal(L:count(), 6)
	L:update(0.05)
	assert_equal(L:count(), 6)
	L:update(0.2)
	assert_true(L:is_finished())
	assert_equal(L:count(), 0)
end)

test("forwards projectile options through the presets", function()
	local spawned = 0
	local on_spawn = function() spawned = spawned + 1 end

	local fireball = fx.fireball({ position = v3(0, 0, 0), direction = v3(1, 0, 0), on_spawn = on_spawn })
	assert_equal(spawned, 1, "fireball should forward on_spawn")
	fireball:destroy()

	local hadouken = fx.hadouken({ position = v3(0, 0, 0), direction = v3(1, 0, 0), on_spawn = on_spawn })
	assert_equal(spawned, 2, "hadouken should forward on_spawn")
	hadouken:destroy()

	assert_true(fx.presets.hadouken_projectile({ muzzle = false }).muzzle == nil,
		"hadouken should honour muzzle = false")
end)

test("runs the high-level effect helpers", function()
	local p = fx.fireball({ position = v3(0, 0, 0), direction = v3(1, 0, 0) })
	assert_true(p:is_alive())
	p:update(0.1)
	p:destroy()

	local h = fx.hadouken({ position = v3(0, 0, 0), direction = v3(1, 0, 0) })
	assert_true(h:is_alive())
	h:destroy()

	local spark = fx.hit_spark({ position = v3(1, 1, 0) })
	spark:update(0.1)
	spark:clean()

	local wave = fx.shockwave({ position = v3(0, 0, 0) })
	wave:update(0.1)
	wave:clean()

	local bolt = fx.lightning({
		factory = { url = "/f", component_id = "model", type = "model" },
		from = v3(0, 0, 0),
		to = v3(50, 0, 0),
		duration = 0.1,
	})
	bolt:update(0.2)
	require("magias.runtime").clear()
end)

test("auto-cleans runtime effects and calls on_finished once", function()
	local finished = 0
	local effect = fx.effect({
		duration = 0.1,
		on_finished = function() finished = finished + 1 end,
		emitters = {
			config({
				particle = { time_in = 0, time_life = 0.05, time_out = 0, emit_qty = 1 },
			}),
		},
	})
	effect:start()
	fx.runtime.add(effect)
	assert_equal(fx.runtime.count(), 1)
	for _ = 1, 20 do
		fx.update(0.05)
	end
	assert_equal(finished, 1)
	assert_equal(fx.runtime.count(), 0)
	assert_equal(effect:count(), 0)
end)

test("pierces one target and respects the hit cooldown", function()
	local hits = 0
	local p = fx.projectile({
		factory = { url = "/f", component_id = "model", type = "model", collisionobject_id = "collisionobject" },
		mode = "2d",
		position = v3(0, 0, 0),
		physics = true,
		lifetime = 5,
		pierce = 1,
		hit_cooldown = 0.5,
		on_hit = function() hits = hits + 1 end,
	})
	local function contact()
		mock.emit_physics_events({
			{
				type = hash("collision_event"),
				a = { id = p.id, group = hash("projectile"), position = v3(1, 0, 0) },
				b = { id = 42, group = hash("enemy"), position = v3(1, 0, 0) },
			},
		})
	end
	contact()
	assert_equal(hits, 1)
	assert_true(p:is_alive(), "the first hit should be pierced")
	contact()
	assert_equal(hits, 1, "the cooldown should ignore an immediate second contact")
	p:update(0.6)
	contact()
	assert_equal(hits, 2)
	assert_false(p:is_alive(), "the second pierced hit should destroy the projectile")
end)

test("runs the VFX example script", function()
	mock.reset()
	go.set_position(v3(200, 120, 0), "/attacker")
	go.set_position(v3(760, 120, 0), "/target")
	dofile("examples/vfx/vfx.script")
	local self = {}
	init(self)
	local baseline = mock.count_factory_objects()
	mock.fire_timers()
	for _ = 1, 30 do update(self, 1 / 30) end
	assert_equal(#self.projectiles, 1, "the auto fireball should be live")

	on_input(self, hash("key-2"), { pressed = true })
	on_input(self, hash("key-4"), { pressed = true })
	on_input(self, hash("key-5"), { pressed = true })
	for _ = 1, 90 do update(self, 1 / 30) end
	assert_equal(#self.projectiles, 0, "projectiles should expire")

	final(self)
	assert_equal(fx.runtime.count(), 0)
	assert_equal(mock.count_factory_objects(), baseline)
end)

--------------------------------------------------------------------------------
-- Runner
--------------------------------------------------------------------------------

for _, t in ipairs(tests) do
	current_test = t.name
	mock.reset()
	local ok, err = pcall(t.fn)
	if ok then
		print(("PASS  %s"):format(t.name))
	else
		failures = failures + 1
		print(("FAIL  %s\n      %s"):format(t.name, tostring(err)))
	end
	mock.reset()
end

print(("\n%d tests, %d failures"):format(#tests, failures))
if failures > 0 then
	os.exit(1)
end
