-- High-level Magias entry point.
--
-- Use this module for projectiles, composite effects, lightning and the
-- fighting-game presets. The core emitter API lives in magias.magias and is
-- re-exported here, so a single require is enough:
--
--   local magias = require("magias.fx")
--   magias.create({ ... })          -- core emitter
--   magias.fireball({ ... })        -- projectile + trail + impact
--   magias.lightning({ ... })       -- procedural bolt
--   magias.update(dt)               -- detached effects (call once per frame)

local core = require("magias.magias")
local effect = require("magias.effect")
local projectile = require("magias.projectile")
local lightning = require("magias.lightning")
local presets = require("magias.presets")
local runtime = require("magias.runtime")

local M = {}

for key, value in pairs(core) do
	M[key] = value
end

M.core = core
M.presets = presets
M.runtime = runtime

function M.effect(config)
	return effect.create(config)
end

function M.projectile(config)
	return projectile.create(config)
end

function M.lightning(config)
	return lightning.spawn(config)
end

function M.create_effect(config)
	return effect.create(config)
end

function M.spawn_effect(config)
	local fx = effect.create(config)
	fx:start()
	runtime.add(fx)
	return fx
end

function M.create_projectile(config)
	return projectile.create(config)
end

function M.create_lightning(config)
	return lightning.create(config)
end

function M.fireball(opts)
	return projectile.create(presets.fireball_projectile(opts))
end

function M.hadouken(opts)
	return projectile.create(presets.hadouken_projectile(opts))
end

function M.hit_spark(opts)
	opts = opts or {}
	local fx = effect.create({ emitters = { presets.hit_spark(opts) }, anchor = opts.position })
	fx:start()
	runtime.add(fx)
	return fx
end

function M.shockwave(opts)
	opts = opts or {}
	local fx = effect.create({ emitters = { presets.shockwave(opts) }, anchor = opts.position })
	fx:start()
	runtime.add(fx)
	return fx
end

function M.update(dt)
	runtime.update(dt)
end

return M
