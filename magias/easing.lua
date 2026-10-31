-- Magias easing helpers.
--
-- Defold's go.EASING_* constants are indices into 41 lookup curves sampled at
-- 64 points. easing_lookup.lua is generated from Defold's own easing_lookup.h
-- so magias reproduces go.animate() easing numerically while remaining a pure
-- Lua implementation (no game object animations required).
--
-- Public API:
--   easing.resolve(value [, default]) -> number | table
--   easing.value(resolved, t)         -> number
--   easing.apply(resolved, t)         -> number (alias)
--   easing.names()                    -> array of canonical names
--
-- Accepted easing values:
--   * nil                     -> default (LINEAR unless given)
--   * number                  -> go.EASING_* constant (0..40)
--   * string                  -> "linear", "in_quad", "go.EASING_OUTBACK", ...
--   * table of samples        -> custom curve, evenly spaced from 0 to 1

local curves = require("magias.easing_lookup")

local M = {}

local CURVES = curves.CURVES
local NSAMPLES = curves.SAMPLES
local COUNT = #CURVES

local function normalize(name)
	name = tostring(name):lower()
	name = name:gsub("[^%a%d]", "")
	name = name:gsub("^goeasing", "")
	name = name:gsub("^easing", "")
	return name
end

local BY_NAME = {}
for i = 1, COUNT do
	BY_NAME[normalize(CURVES[i].name)] = i - 1
end

local NAMES = {}
for i = 1, COUNT do
	local n = CURVES[i].name
	-- InQuad -> in_quad, InOutQuad -> in_out_quad
	local snake = n
		:gsub("(%l)(%u)", "%1_%2")
		:gsub("(%u)(%u%l)", "%1_%2")
		:lower()
	NAMES[i] = snake
	BY_NAME[normalize(snake)] = i - 1
end

local function clamp01(t)
	if t < 0 then return 0 end
	if t > 1 then return 1 end
	return t
end

local function sample_table(tbl, t)
	local n = #tbl
	if n == 0 then return 0 end
	if n == 1 then return tbl[1] end
	t = clamp01(t) * (n - 1)
	local i = math.floor(t)
	if i >= n - 1 then return tbl[n] end
	local f = t - i
	return tbl[i + 1] * (1 - f) + tbl[i + 2] * f
end

-- Defold's built-in tables contain 65 floats: 64 samples plus a duplicated
-- last sample. Interpolation is over the first 64 samples.
local function sample_defold(tbl, t)
	t = clamp01(t) * 63
	local i = math.floor(t)
	if i >= 63 then return tbl[64] end
	local f = t - i
	return tbl[i + 1] * (1 - f) + tbl[i + 2] * f
end

function M.resolve(value, default)
	if value == nil then
		value = default
	end
	if value == nil then
		return 0
	end

	local vt = type(value)
	if vt == "number" then
		local i = math.floor(value)
		if i < 0 or i >= COUNT then
			error(("magias: easing index %s out of range 0..%d"):format(tostring(value), COUNT - 1), 3)
		end
		return i
	elseif vt == "string" then
		local key = normalize(value)
		local i = BY_NAME[key]
		if not i then
			error(("magias: unknown easing '%s'. Try 'linear', 'in_quad', 'out_back' or go.EASING_*"):format(value), 3)
		end
		return i
	elseif vt == "table" then
		if #value < 2 then
			error("magias: custom easing table needs at least two samples", 3)
		end
		return { custom = value }
	end

	error("magias: easing must be a number, string, table or nil, got " .. vt, 3)
end

function M.value(resolved, t)
	if type(resolved) == "table" then
		return sample_table(resolved.custom, t)
	end
	local curve = CURVES[resolved + 1]
	if not curve then
		error(("magias: invalid easing index %s"):format(tostring(resolved)), 2)
	end
	return sample_defold(curve[1], t)
end

M.apply = M.value

function M.names()
	local out = {}
	for i = 1, #NAMES do
		out[i] = NAMES[i]
	end
	return out
end

M.CURVES = CURVES
M.COUNT = COUNT

return M
