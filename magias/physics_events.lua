-- Shared physics event dispatcher for Magias projectiles and effects.
--
-- Defold allows one physics world event listener per physics world. Magias
-- installs a single listener and routes events to registered game object ids,
-- so projectile prototypes do not need their own scripts.

local M = {}

local handlers = {}
local installed = false
local available = false

local function dispatch(events)
	for i = 1, #events do
		local event = events[i]
		local event_type = event.type
		if event_type == hash("contact_point_event") or event_type == hash("collision_event") then
			local a, b = event.a, event.b
			if a and b and a.id and b.id and a.id ~= b.id then
				local handler_a = handlers[a.id]
				local handler_b = handlers[b.id]
				if handler_a then handler_a(event, b, a) end
				if handler_b then handler_b(event, a, b) end
			end
		end
	end
end

local function install()
	if installed then return available end
	if type(physics) == "table" and physics.set_event_listener then
		physics.set_event_listener(function(_, events)
			dispatch(events)
		end)
		installed = true
		available = true
	end
	return available
end

function M.register(id, callback)
	if not id or type(callback) ~= "function" then
		return false
	end
	handlers[id] = callback
	install()
	return true
end

function M.unregister(id)
	handlers[id] = nil
end

function M.is_available()
	return installed and available
end

-- Exposed for tests and advanced integrations. Returns the raw dispatcher.
function M._dispatch(events)
	dispatch(events)
end

return M
