-- Global runtime for effects that outlive their emitter/projectile.
--
-- Game code should call magias.update(dt) once per frame. Projectile impact
-- effects, lightning afterglows and other detached effects are advanced and
-- cleaned up by this runtime.

local M = {}

M.effects = {}

function M.add(effect)
	if effect then
		M.effects[#M.effects + 1] = effect
	end
	return effect
end

function M.update(dt)
	for i = #M.effects, 1, -1 do
		local effect = M.effects[i]
		if effect:is_finished() then
			effect:clean()
			table.remove(M.effects, i)
		else
			effect:update(dt)
			if effect:is_finished() then
				effect:clean()
				table.remove(M.effects, i)
			end
		end
	end
end

function M.count()
	return #M.effects
end

function M.clear()
	for i = #M.effects, 1, -1 do
		M.effects[i]:clean()
		M.effects[i] = nil
	end
	M.effects = {}
end

return M
