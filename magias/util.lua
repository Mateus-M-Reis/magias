-- Small shared helpers for Magias modules.

local M = {}

local v3 = vmath.vector3
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

function M.vec3(value, y, z)
	if value == nil then return v3(0, 0, 0) end
	local t = type(value)
	if t == "number" then return v3(value, y or 0, z or 0) end
	if t == "userdata" then return v3(value.x, value.y, value.z) end
	if t == "table" then return v3(value.x or value[1] or 0, value.y or value[2] or 0, value.z or value[3] or 0) end
	error("magias: expected vector3, got " .. t, 3)
end

function M.normalize(value)
	local v = M.vec3(value)
	local len = vmath.length(v)
	if len < 0.000001 then return v3(0, 1, 0) end
	return v / len
end

function M.quat_from_direction(direction)
	local d = M.normalize(direction)
	local yaw = atan2(d.x, d.z)
	local pitch = -math.asin(math.max(-1, math.min(1, d.y)))
	return vmath.quat_rotation_y(yaw) * vmath.quat_rotation_x(pitch)
end

function M.rotation_from_direction(direction, mode)
	if mode == "2d" then
		local d = M.vec3(direction)
		return vmath.quat_rotation_z(atan2(d.y, d.x))
	end
	return M.quat_from_direction(direction)
end

function M.hash(value)
	if type(value) == "string" then return hash(value) end
	return value
end

function M.copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do
		if type(v) == "table" then
			out[k] = M.copy(v)
		else
			out[k] = v
		end
	end
	return out
end

function M.merge(base, override)
	local out = M.copy(base or {})
	for k, v in pairs(override or {}) do
		if type(v) == "table" and type(out[k]) == "table" then
			out[k] = M.merge(out[k], v)
		else
			out[k] = v
		end
	end
	return out
end

return M
