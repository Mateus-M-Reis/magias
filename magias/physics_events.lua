-- Shared physics event dispatcher for Magias projectiles and effects.
--
-- Defold allows one physics world event listener per physics world. Magias
-- installs a single listener and routes events to registered game object ids,
-- so projectile prototypes do not need their own scripts.

local M = {}

local handlers = {}
local installed = false
local available = false
local dispatching = false

local function dispatch_events(events)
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

local function dispatch(events)
	-- A handler may spawn a projectile (split shots, on-hit summons). Rebinding
	-- the listener while the physics step is dispatching could destroy the
	-- callback we are running inside, so install() skips it in that case.
	local was_dispatching = dispatching
	dispatching = true
	local ok, err = pcall(dispatch_events, events)
	dispatching = was_dispatching
	if not ok then error(err, 0) end
end

local function on_physics_event(_, events)
	dispatch(events)
end

-- Every collection proxy owns its own physics world, and reloading a proxy
-- creates a new one. The listener must therefore be bound from the collection
-- that owns the collision objects every time one registers; a process-wide
-- "already installed" flag would leave reloaded worlds without a listener.
local function install()
	if type(physics) ~= "table" or not physics.set_event_listener then
		available = false
		return false
	end
	if dispatching then
		-- Called from a hit handler: this world's listener is already ours.
		return true
	end
	physics.set_event_listener(on_physics_event)
	installed = true
	available = true
	return true
end

function M.install()
	return install()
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
