-- Minimal Defold runtime mock for headless Magias tests.
-- It implements the subset of vmath/go/factory/msg/sprite/model/hash used by
-- magias.lua. It is deliberately small and deterministic.

local M = {}

local function copy3(v)
	return { x = v.x or 0, y = v.y or 0, z = v.z or 0 }
end

--------------------------------------------------------------------------------
-- vector3
--------------------------------------------------------------------------------

local Vector3 = {}
Vector3.__index = Vector3

local function is_v3(v)
	return getmetatable(v) == Vector3
end

function Vector3.__add(a, b)
	return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, Vector3)
end

function Vector3.__sub(a, b)
	return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, Vector3)
end

function Vector3.__mul(a, b)
	if type(b) == "number" then
		return setmetatable({ x = a.x * b, y = a.y * b, z = a.z * b }, Vector3)
	elseif type(a) == "number" then
		return setmetatable({ x = b.x * a, y = b.y * a, z = b.z * a }, Vector3)
	end
	return setmetatable({ x = a.x * b.x, y = a.y * b.y, z = a.z * b.z }, Vector3)
end

function Vector3.__div(a, b)
	return setmetatable({ x = a.x / b, y = a.y / b, z = a.z / b }, Vector3)
end

function Vector3.__unm(a)
	return setmetatable({ x = -a.x, y = -a.y, z = -a.z }, Vector3)
end

function Vector3.__eq(a, b)
	return is_v3(a) and is_v3(b) and a.x == b.x and a.y == b.y and a.z == b.z
end

function Vector3.__tostring(a)
	return ("vector3(%.4f, %.4f, %.4f)"):format(a.x, a.y, a.z)
end

function Vector3.__index(self, key)
	if key == 1 then return self.x end
	if key == 2 then return self.y end
	if key == 3 then return self.z end
	return Vector3[key]
end

local function v3(x, y, z)
	if is_v3(x) then
		return setmetatable({ x = x.x, y = x.y, z = x.z }, Vector3)
	end
	return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, Vector3)
end

M.v3 = v3
M.is_v3 = is_v3

--------------------------------------------------------------------------------
-- vector4
--------------------------------------------------------------------------------

local Vector4 = {}
Vector4.__index = Vector4

function Vector4.__tostring(a)
	return ("vector4(%.4f, %.4f, %.4f, %.4f)"):format(a.x, a.y, a.z, a.w)
end

function Vector4.__eq(a, b)
	return a.x == b.x and a.y == b.y and a.z == b.z and a.w == b.w
end

local function v4(x, y, z, w)
	return setmetatable({ x = x or 0, y = y or 0, z = z or 0, w = w or 0 }, Vector4)
end

M.v4 = v4

--------------------------------------------------------------------------------
-- quaternion
--------------------------------------------------------------------------------

local Quat = {}
Quat.__index = Quat

function Quat.__mul(a, b)
	return setmetatable({
		x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
		y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
		z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
		w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
	}, Quat)
end

function Quat.__tostring(a)
	return ("quat(%.4f, %.4f, %.4f, %.4f)"):format(a.x, a.y, a.z, a.w)
end

local function quat(x, y, z, w)
	return setmetatable({ x = x or 0, y = y or 0, z = z or 0, w = w or 1 }, Quat)
end

M.quat = quat

local function quat_rotation_axis(axis, angle)
	local a = v3(axis)
	local len = math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
	if len > 0 then
		a = v3(a.x / len, a.y / len, a.z / len)
	end
	local s = math.sin(angle / 2)
	return quat(a.x * s, a.y * s, a.z * s, math.cos(angle / 2))
end

local function rotate(q, v)
	local p = quat(v.x, v.y, v.z, 0)
	local qi = quat(-q.x, -q.y, -q.z, q.w)
	local r = q * p * qi
	return v3(r.x, r.y, r.z)
end

--------------------------------------------------------------------------------
-- vmath module
--------------------------------------------------------------------------------

local vmath = {
	vector3 = v3,
	vector4 = v4,
	quat = quat,
	quat_axis_angle = quat_rotation_axis,
	quat_rotation_axis = quat_rotation_axis,
	quat_rotation_x = function(angle) return quat_rotation_axis(v3(1, 0, 0), angle) end,
	quat_rotation_y = function(angle) return quat_rotation_axis(v3(0, 1, 0), angle) end,
	quat_rotation_z = function(angle) return quat_rotation_axis(v3(0, 0, 1), angle) end,
	rotate = rotate,
	length = function(v)
		return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
	end,
	normalize = function(v)
		local len = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
		if len == 0 then return v3(0, 0, 0) end
		return v3(v.x / len, v.y / len, v.z / len)
	end,
	cross = function(a, b)
		return v3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
	end,
	dot = function(a, b)
		return a.x * b.x + a.y * b.y + a.z * b.z
	end,
	lerp = function(t, a, b)
		return v3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
	end,
}
M.vmath = vmath

--------------------------------------------------------------------------------
-- World state
--------------------------------------------------------------------------------

local function new_object(id)
	return {
		id = id,
		position = v3(0, 0, 0),
		rotation = quat(),
		scale = v3(1, 1, 1),
		parent = nil,
		props = {},
		animation = nil,
		deleted = false,
	}
end

local state = {
	objects = {},
	next_id = 1,
	current_id = 1,
	messages = {},
	factory_count = 0,
	cameras = {},
}

local go = {
	PLAYBACK_ONCE_FORWARD = 0,
	PLAYBACK_ONCE_BACKWARD = 1,
	PLAYBACK_ONCE_PINGPONG = 2,
	PLAYBACK_LOOP_FORWARD = 3,
	PLAYBACK_LOOP_BACKWARD = 4,
	PLAYBACK_LOOP_PINGPONG = 5,
	EASING_LINEAR = 0,
	EASING_INQUAD = 1,
	EASING_OUTQUAD = 2,
	EASING_INOUTQUAD = 3,
	EASING_INBACK = 33,
	EASING_OUTBACK = 34,
	EASING_INOUTBACK = 35,
	EASING_INBOUNCE = 37,
	EASING_OUTBOUNCE = 38,
}
M.go = go

local function resolve(url)
	if type(url) == "table" and url.id then
		return url.id, url.component
	end
	if url == nil then
		return state.current_id, nil
	end
	return url, nil
end

local function get_object(url)
	local id = resolve(url)
	local obj = state.objects[id]
	if not obj then
		obj = new_object(id)
		state.objects[id] = obj
	end
	return obj, select(2, resolve(url))
end

local function world_rotation(id)
	local obj = state.objects[id]
	if not obj then return quat() end
	if obj.parent then
		return world_rotation(obj.parent) * obj.rotation
	end
	return obj.rotation
end

local function world_position(id)
	local obj = state.objects[id]
	if not obj then return v3(0, 0, 0) end
	if obj.parent then
		return world_position(obj.parent) + rotate(world_rotation(obj.parent), obj.position)
	end
	return v3(obj.position)
end

go.get_id = function()
	return state.current_id
end

go.get_position = function(url)
	local obj = get_object(url)
	return v3(obj.position)
end

go.set_position = function(position, url)
	local obj = get_object(url)
	obj.position = v3(position)
end

go.get_rotation = function(url)
	return get_object(url).rotation
end

go.set_rotation = function(rotation, url)
	get_object(url).rotation = rotation
end

go.get_scale = function(url)
	return get_object(url).scale
end

go.set_scale = function(scale, url)
	get_object(url).scale = v3(scale)
end

go.get_world_position = function(url)
	local id = resolve(url)
	return world_position(id)
end

go.get_world_rotation = function(url)
	local id = resolve(url)
	return world_rotation(id)
end

go.world_to_local_position = function(position, url)
	local id = resolve(url)
	local wp = world_position(id)
	local wr = world_rotation(id)
	local inv = quat(-wr.x, -wr.y, -wr.z, wr.w)
	return rotate(inv, position - wp)
end

go.set_parent = function(url, parent, keep_transform)
	local obj = get_object(url)
	local parent_id = resolve(parent)
	if keep_transform then
		local wp = world_position(obj.id)
		obj.parent = parent_id
		obj.position = wp - world_position(parent_id)
	else
		obj.parent = parent_id
	end
end

go.set = function(url, property, value)
	local obj, component = get_object(url)
	obj.props[component or "__go"] = obj.props[component or "__go"] or {}
	obj.props[component or "__go"][property] = value
end

go.get = function(url, property)
	local obj, component = get_object(url)
	local props = obj.props[component or "__go"]
	return props and props[property]
end

go.delete = function(url)
	local id = resolve(url)
	local function mark(i)
		local obj = state.objects[i]
		if not obj then return end
		obj.deleted = true
		for other_id, other in pairs(state.objects) do
			if other.parent == i then
				mark(other_id)
			end
		end
	end
	mark(id)
end

go.exists = function(url)
	local obj = state.objects[resolve(url)]
	return obj ~= nil and not obj.deleted
end

M.go_state = state

M.msg = {
	url = function(a, b, c)
		-- Defold: msg.url([urlstring], [id], [component])
		if type(a) == "table" then
			return a
		elseif a ~= nil and b == nil then
			return { id = a, component = nil }
		elseif a == nil then
			return { id = b, component = c }
		end
		return { id = b, component = c }
	end,
	post = function(url, message, data)
		state.messages[#state.messages + 1] = { url = url, message = message, data = data }
	end,
}

M.factory = {
	create = function(url, position, rotation, properties, scale)
		local id = state.next_id
		state.next_id = id + 1
		state.factory_count = state.factory_count + 1
		local obj = new_object(id)
		if position then obj.position = v3(position) end
		if rotation then obj.rotation = rotation end
		if scale then obj.scale = v3(scale) end
		state.objects[id] = obj
		return id
	end,
}

M.physics = {
	listener = nil,
	set_event_listener = function(callback)
		M.physics.listener = callback
	end,
}

M.emit_physics_events = function(events)
	if M.physics.listener then
		M.physics.listener(nil, events)
	end
end

M.camera = {
	get_cameras = function()
		return state.cameras
	end,
}

M.sprite = {
	play_flipbook = function(url, animation)
		local obj = get_object(url)
		obj.animation = animation
	end,
}

M.model = {
	play_anim = function(url, animation)
		local obj = get_object(url)
		obj.animation = animation
	end,
}

M.timer = {
	delays = {},
	delay = function(delay, repeating, callback)
		M.timer.delays[#M.timer.delays + 1] = {
			delay = delay,
			repeating = repeating,
			callback = callback,
		}
	end,
}

-- Fires every pending timer once. Repeating timers stay scheduled for the next
-- call so a test can drive script timers frame by frame.
M.fire_timers = function()
	local pending = M.timer.delays
	M.timer.delays = {}
	for i = 1, #pending do
		local timer = pending[i]
		timer.callback()
		if timer.repeating then
			M.timer.delays[#M.timer.delays + 1] = timer
		end
	end
end

M.hash = function(value)
	return value
end

M.reset = function()
	state.objects = {}
	state.next_id = 2
	state.current_id = 1
	state.messages = {}
	state.factory_count = 0
	state.cameras = {}
	M.timer.delays = {}
	state.objects[1] = new_object(1)
end

M.set_emitter_transform = function(position, rotation)
	local obj = state.objects[1]
	obj.position = v3(position)
	obj.rotation = rotation or quat()
end

M.add_camera = function(position)
	local id = "/camera#camera"
	local obj = new_object(id)
	if position then obj.position = v3(position) end
	state.objects[id] = obj
	state.cameras[#state.cameras + 1] = id
	return id
end

M.get_object = function(id)
	return state.objects[id]
end

M.get_factory_count = function()
	return state.factory_count
end

M.count_factory_objects = function()
	local n = 0
	for id, obj in pairs(state.objects) do
		if id ~= 1 and not obj.deleted then n = n + 1 end
	end
	return n
end

M.count_live_objects = function()
	local n = 0
	for _, obj in pairs(state.objects) do
		if not obj.deleted then n = n + 1 end
	end
	return n
end

M.install = function()
	_G.vmath = vmath
	_G.go = go
	_G.factory = M.factory
	_G.msg = M.msg
	_G.sprite = M.sprite
	_G.model = M.model
	_G.camera = M.camera
	_G.physics = M.physics
	_G.timer = M.timer
	_G.hash = M.hash
end

return M
