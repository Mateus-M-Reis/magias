# Magias

**A 2D and 3D particle system for Defold, inspired by Acid Rain.**

Magias spawns particles from Defold factories, so every particle is a real game object that can use a model, sprite, mesh, flipbook animation, material or collision object. It keeps Acid Rain's emitter/movement model, adds full 3D transforms, vector movement, object pooling, deterministic seeds, custom easing and a default **cube** particle setup.

On top of the emitter core, `magias.fx` adds combat-ready VFX: travelling projectiles with trails and impacts, composite effects, procedural lightning and fighting-game presets (fireballs, hadoukens, hit sparks, shockwaves and dust).

```lua
local magias = require("magias.magias")

function init(self)
    self.emitter = magias.create({
        mode = "3d",
        factory = { url = "/cube_factory#factory", component_id = "model" },
        emitter = { type = "sphere", radius = 0.2, max_particles = 96 },
        particle = { emit_qty = 2, emit_delay = 0.05, time_life = 1.2 },
        movement = {
            type = "direction",
            direction = { vmath.vector3(0, 1, 0) },
            spread = 45,
            speed = { { 1, 3 } },
            gravity = vmath.vector3(0, -2, 0),
        },
    })
    self.emitter:start()
end

function update(self, dt)
    self.emitter:update(dt)
end

function final(self)
    self.emitter:clean()
end
```

Run the project and press `SPACE` to cycle through the 3D cube, 2D sprite and combat VFX demos.

---

## Features

- **2D and 3D modes with one API.** 2D keeps Acid Rain's angle convention; 3D uses `vmath.vector3` directions, gravity, targets and quaternion rotation.
- **Cubes by default.** `magias/assets/` contains a cube glTF, a tinted material, a model prototype and a ready-made factory game object.
- **Combat VFX.** `magias.fx` provides projectiles (with trails, homing, piercing and physics hits), composite effects, procedural lightning and ready-made fireball/hadouken/hit-spark/shockwave/dust presets.
- **Sprites, models and meshes**, including sprite flipbooks and model animations for the in/life/out phases.
- **Emitter shapes:** point, line, box/rectangle, box edge, sphere, sphere surface, ellipsoid/ellipse, ellipse edge/circle and cone.
- **Movement:** direction + spread, 2D angles, angle sequences, radial/inward bursts, to/from target, custom per-frame Lua functions, gravity, acceleration, drag, spin, rotate-to-direction and force-field modifiers (radial, vortex, acceleration, drag).
- **Emission control:** burst timing (`emit_delay`), continuous rates (`emit_rate`), start delays and emitter durations.
- **Lifetime curves and billboards:** alpha/scale/color curves sampled over the whole lifetime, camera-facing particles and velocity stretch.
- **Update methods:** per-frame integration, eased transition to a destination, and 2D Box2D physics.
- **Object pooling** (on by default): dead particles are reused instead of spawned and deleted every burst.
- **Deterministic emitters:** set `emitter.seed` to reproduce a particle sequence.
- **All Defold easings in pure Lua**, by name or `go.EASING_*` constant, plus custom sample tables. The curves are generated from Defold's own easing data, so they match `go.animate()`.
- **No `go.animate` dependency for particles**, so pooled objects reset cleanly and lifetimes are frame-rate independent.

---

## Installation

1. Copy the `magias/` folder into your project (Lua modules, shaders, materials, glTFs, prototypes, factory).
2. Create a factory for the particle prototype. For the default cube, add an instance of `magias/assets/cube_factory.go` to your collection and id it `cube_factory`, or embed a factory component with prototype `/magias/assets/cube.go`.
3. For combat VFX, add an instance of `magias/assets/fx_factory.go` to the collection that runs the effects and id it `fx_factory`. It bundles the `cube`, `quad`, `quad_fire`, `quad_beam`, `quad_shockwave`, `sphere_fire` and `cube_glow` factories used by the presets. Pass your own `factory`/`particle_factory` to override them.
4. Choose a renderer:
   - **Opaque particles / built-in renderer:** use a prototype whose material has the `model` tag, for example `magias/assets/cube_solid.go`. Alpha blending is not available, but it works with the built-in renderer.
   - **Glowing/transparent particles:** use the default `cube.go` (tag `magias`) and the included renderer. `magias/render/magias.render` and `magias/render/magias.render_script` are Defold's default render script plus a blended `magias` pass and an additive `magias_add` pass for VFX. Set **game.project → bootstrap → render** to `/magias/render/magias.renderc`.
   Defold's project settings use compiled resource extensions, which is why
   `game.project` refers to `magias.renderc` while the source file is
   `magias.render`. Use the path shown by the editor's file picker.

5. Require the module:

```lua
local magias = require("magias.magias") -- emitter core
local fx = require("magias.fx")         -- core + projectiles, effects and presets
```

> Materials are drawn by tag through render predicates. Cube particles use the `magias` tag so they can be alpha blended without changing how your opaque models are rendered. VFX materials (`magias_fire`, `magias_glow`, `magias_beam`, `magias_shockwave`) use the `magias_add` tag and are drawn additively with depth writes off. If you already have a custom renderer, add `"magias"` and `"magias_add"` predicates and draw them after the opaque pass with blending on and depth writes off; draw `magias_add` with `BLEND_FACTOR_ONE, BLEND_FACTOR_ONE`.

### 3D camera

Defold's renderer supports camera components; add a **perspective camera** and it takes over the world view automatically. The 3D example includes an orbit-camera script. For 2D games with cube particles, use an orthographic camera or no camera. The included renderer widens the default orthographic near/far range to `-1000..1000` so cube depth is not clipped.

---

## Quick start

### Default cubes (3D)

```lua
local magias = require("magias.magias")

function init(self)
    -- No config at all: uses /cube_factory#factory and the "model"
    -- component of the bundled cube prototype.
    self.emitter = magias.create()
    self.emitter:start()
end

function update(self, dt)
    self.emitter:update(dt)
end
```

This assumes an instance of `magias/assets/cube_factory.go` exists in the
collection with the id `cube_factory`. Pass `factory = { ... }` when using a
different factory. With no other options this emits a 3D cube fountain relative
to the calling game object, using the mode-dependent defaults below.

### 2D sprites

```lua
self.emitter = magias.create({
    mode = "2d",
    factory = {
        url = "/go#factory_star",
        component_id = "sprite",
        type = "sprite",
    },
    movement = { type = "angle", angle = { 270 }, speed = { 120 } },
})
```

2D sprite particles work with Defold's built-in renderer; the Magias renderer is only needed for the `magias` material tag.

---

## API

### `magias.create(config)`

Creates an emitter relative to the game object that owns the calling script. The returned object supports dot and colon calls: `emitter.start()` and `emitter:start()` are equivalent.

#### Factory config (optional for the default cube helper)

| Key | Type | Description |
| --- | --- | --- |
| `factory.url` | `string`/`hash` | URL of the factory component. A plain string is accepted as `config.factory` too. If `factory` is omitted, Magias uses `magias.DEFAULT_FACTORY` (`/cube_factory#factory`) and component id `model`. |
| `factory.component_id` | `string`/`hash` | Id of the sprite/model/mesh component inside the prototype. `sprite_id` is an alias. |
| `factory.type` | `string` | `"model"` (default), `"sprite"` or `"mesh"`. Sprites are 2D-only. |
| `factory.collisionobject_id` | `string`/`hash` | Optional collision object id for the 2D physics method. |

#### Top-level config

| Key | Default | Description |
| --- | --- | --- |
| `mode` | inferred | `"2d"` or `"3d"`. Inferred from `factory.type`: sprite → 2D, model/mesh → 3D. |
| `update_method` | `"per_frame"` | `"per_frame"`, `"transition"` or `"physics"` (2D only). |
| `pool` | `true` | Reuse dead game objects. Prototypes should not contain scripts. |
| `emitter.seed` | time-based | Deterministic random seed for this emitter. |

### Emitter config

| Key | Default 2D / 3D | Description |
| --- | --- | --- |
| `type` / `shape` | `"point"` | Emitter shape. |
| `size` | `(32,32,0)` / `(1,1,1)` | Box/ellipsoid size. `width`, `height`, `depth` are aliases. |
| `radius`, `radius_x/y/z`, `height` | size-based | Shape dimensions. |
| `offset` | `(0,0,0)` | Offset from the emitter GO. `offset_x/y/z` are aliases. |
| `max_particles` | `64` | Maximum live particles for this emitter. |
| `space` | `"world"` | `"world"` or `"parent"`. `parent_space = true` is an alias. |
| `orient` | `false` / `true` | Rotate offsets, directions and targets by the emitter GO's rotation. |
| `z_sort` | `true` / `false` | Add a tiny z offset to 2D particles for stable draw order. |
| `start_delay` | `0` | Seconds to wait after `start()` before the first emission. |
| `duration` | `nil` | Seconds of emission after `start_delay`; `nil` emits until `stop()`. Live particles always finish. |
| `anchor` | `nil` | World-space position, URL or function returning a position (or `position, rotation`) used instead of the calling GO's transform. |
| `camera` | auto | Camera URL used by `particle.billboard`; defaults to the first `camera.get_cameras()` entry. |

Shapes: `point`, `line`, `box`/`rectangle`/`cube`, `box_edge`/`rectangle_edge`, `sphere`, `sphere_surface`/`sphere_edge`, `ellipsoid`/`ellipse`, `ellipsoid_surface`/`ellipse_edge`/`circle`, `cone`. In 2D, `rectangle_edge` samples the rectangle perimeter.

### Particle config

| Key | Default 2D / 3D | Description |
| --- | --- | --- |
| `emit_qty` | `1` / `2` | Particles per burst. |
| `emit_delay` | `0.2` / `0.1` | Seconds between bursts. Emission catch-up is capped at 16 bursts per `update`. |
| `emit_repeat` | `0` | Number of bursts; `0` = unlimited. `start()` emits the first burst immediately unless `emit_rate` or `start_delay` is set. |
| `emit_rate` | `nil` | Particles per second, emitted continuously instead of in bursts. Overrides `emit_qty`/`emit_delay` and cannot be combined with `emit_repeat` (rejected at `create`; use `emitter.duration` or `stop()`). |
| `time_in`, `time_life`, `time_out` | mode-dependent | Fade/scale-in, full-alpha life, fade/scale-out. `lifetime` is an alias for `time_life`. |
| `alpha_in`, `alpha_life`, `alpha_out` | `0`, `1`, `0` | Alpha at each phase. |
| `scale_in`, `scale_life`, `scale_out` | mode-dependent | `vector3` scale at each phase. Numbers become uniform vectors. |
| `color` | orange / cyan | A color or list of colors (`vector3`/`vector4`); one is chosen per particle. |
| `color_life`, `color_out` | color-based | Optional color gradient through the phases. |
| `easing` | `"linear"` | Default easing. |
| `alpha_in_easing`, `alpha_out_easing`, `scale_in_easing`, `scale_out_easing`, `color_in_easing`, `color_out_easing` | `easing` | Per-property overrides. |
| `time_in_easing` | — | Sets all in-phase easings. |
| `rotation` | `(0,0,0)` | Initial Euler rotation in degrees. |
| `spin` | `(0,0,0)` | Euler degrees per second. 2D uses `spin.z`. |
| `animation_in`, `animation_life`, `animation_out` | — | Sprite flipbooks or model animations per phase. |
| `animation_playback` | `go.PLAYBACK_LOOP_FORWARD` | Playback passed to `model.play_anim`. |
| `tint_property` | `"tint"` | Component property for color/alpha. |
| `physics_force_scale` | `1` | Force multiplier in physics mode. |
| `curves` | `nil` | `alpha`, `scale` and `color` sample lists interpolated over the whole lifetime (see below). |
| `billboard` | `false` | Face the active camera every frame. Requires `camera` (or auto-detection via `camera.get_cameras()`). |
| `stretch_with_velocity` | `false` | Add `speed * stretch_scale` to x (2D) or z (3D) scale. |
| `stretch_scale` | `0.02` | Velocity-to-scale factor for stretch. |

`scale_in` / `scale_life` / `scale_out` default to `(8,8,8)`, `(24,24,24)`, `(0,0,0)` in 2D and `(0.04)`, `(0.22)`, `(0)` in 3D.

### Movement config

| Key | Default 2D / 3D | Description |
| --- | --- | --- |
| `type` | `"angle"` / `"direction"` | `none`, `direction`, `angle`, `angle_seq`, `radial`, `inward`, `to_target`, `from_target`, `custom_func`. |
| `direction` | `{(0,1,0)}` | A `vector3` or list of directions. |
| `angle` | `{270}` | 2D degrees: `0` right, `90` down, `270` up (Acid Rain convention). |
| `speed` | `{80}` / `{1.5}` | Units per second. A list or `{{min, max}}`. `velocity` is an alias. |
| `spread` | `0` / `35` | Cone half-angle in degrees. `180` gives a full sphere. |
| `gravity` | `(0,0,0)` / `(0,-0.3,0)` | Acceleration in units/s². `gravity_x/y/z` are aliases. |
| `acceleration` | `(0,0,0)` | Constant acceleration. |
| `drag` | `0` / `0.1` | Exponential damping: velocity is multiplied by `exp(-drag * dt)`. |
| `rotate_to_direction` | `false` | Orient particles to their travel direction. 3D models face +Z; 2D sprites face +X. |
| `target`, `target_space` | `(0,0,0)`, `"local"` | Target for to/from-target; local is relative to the emitter GO. `target_position_x/y/z` are aliases. |
| `angle_increment`, `angle_bounce` | `10`, `false` | Angle sequence behaviour. |
| `easing` | `"linear"` | Transition easing. `movement_easing` is an alias. |
| `transition_overrun` | `0` | Extra seconds added to the transition duration. |
| `modifiers` | `nil` | List of force fields (see below). |

#### Custom movement functions

`custom_func` runs every frame in per-frame mode (once at spawn in transition mode). It receives a context table and returns a velocity `vector3` (or `nil` to keep the current velocity):

```lua
movement = {
    type = "custom_func",
    speed = { 0 },
    custom_func = function(ctx)
        -- ctx.position, ctx.velocity, ctx.initial_velocity, ctx.age,
        -- ctx.lifetime, ctx.direction, ctx.index, ctx.particle,
        -- ctx.emitter, ctx.random()
        local p = ctx.position
        return vmath.vector3(-p.z, 0, p.x) * 0.8
    end,
}
```

### Radial and inward movement

`radial` sends every particle away from its sampled position on the emitter shape; `inward` reverses it. When a sample lands exactly on the origin, a random direction is used instead. This is the natural choice for explosions and impact bursts:

```lua
movement = {
    type = "radial",
    speed = { { 120, 340 } },
    drag = 0.5,
    rotate_to_direction = true,
}
```

### Field modifiers

`movement.modifiers` adds force fields evaluated every frame in per-frame mode:

| `type` | Fields | Effect |
| --- | --- | --- |
| `radial` | `magnitude`, `position`, `max_distance`, `space` | Push away from `position` with `magnitude` units/s². |
| `vortex` | `magnitude`, `axis`, `position`, `max_distance`, `space` | Swirl around `axis` at `position`. |
| `acceleration` | `acceleration` | Constant acceleration vector. |
| `drag` | `magnitude` | Exponential damping inside the field. |

`space = "local"` evaluates the field position relative to the emitter transform sampled at particle spawn; the default is `"world"`. `max_distance` defaults to infinity.

```lua
movement = {
    type = "none",
    modifiers = {
        { type = "vortex", position = vmath.vector3(0, 90, 0), axis = vmath.vector3(0, 0, 1), magnitude = 80 },
        { type = "drag", position = vmath.vector3(0, 90, 0), magnitude = 0.8 },
    },
}
```

### Lifetime curves

`particle.curves` samples lists over the normalized lifetime and overrides the phase-based alpha, scale and color. Values are interpolated linearly, so two entries are a simple fade and three or more make a gradient:

```lua
particle = {
    time_life = 1.2,
    curves = {
        alpha = { 0, 1, 0.2, 0 },
        scale = { vmath.vector3(0.1), vmath.vector3(0.4, 0.4, 0.4), vmath.vector3(0) },
        color = { vmath.vector3(1, 1, 0), vmath.vector3(1, 0.2, 0) },
    },
}
```

Curves apply to the whole particle lifetime (in + life + out), not per phase.

### Billboards and velocity stretch

`particle.billboard = true` turns each particle toward the active camera. Magias uses `emitter.camera` when set, otherwise the first URL from `camera.get_cameras()`. Set `emitter.camera` explicitly if you have several cameras.

`particle.stretch_with_velocity = true` adds `speed * stretch_scale` to the particle's x scale in 2D or z scale in 3D. It is useful for sparks and fast projectiles; combine it with a prototype whose long axis matches the movement axis.

### Easing

Use a Defold constant (`go.EASING_INOUTSINE`) or a lowercase name (`"in_out_sine"`, `"out_back"`, ...). `magias.easing.names()` returns the full list. Custom curves are evenly spaced sample tables:

```lua
easing = { 0, 0.2, 1, 0.8, 1 }
```

### Update methods

- `per_frame` (default): velocity integration with gravity, acceleration and drag. Trapezoidal integration keeps constant acceleration frame-rate independent.
- `transition`: the destination is calculated at spawn and the position is eased over the lifetime. Gravity is ignored.
- `physics`: 2D only. Sends `apply_force` to the prototype's collision object; provide a dynamic collision object and `factory.collisionobject_id`. Force depends on mass, so tune `physics_force_scale`.

### Emitter methods

| Method | Description |
| --- | --- |
| `emitter:start()` | Restarts emission and emits one burst immediately. |
| `emitter:stop()` | Stops future bursts; live particles keep updating. |
| `emitter:pause()` | Pauses emission without resetting burst counters. |
| `emitter:resume()` | Resumes emission. |
| `emitter:is_running()` | True when running and not paused. |
| `emitter:emit(qty)` | Manual burst (defaults to `emit_qty`), respects `max_particles`. |
| `emitter:update(dt)` | Advances emission, movement and visuals. Call once per frame. |
| `emitter:count()` | Live particle count. |
| `emitter:iterate()` | Iterator over live particle tables (treat as read-only). |
| `emitter:clean()` / `destroy()` | Stops and deletes active and pooled particles. Call from `final()`. |

### Pooling

When a particle dies its game object is parked far away, scaled down, made transparent and its collision object is disabled. The next spawn reuses it. Prototypes should be visual-only; use `pool = false` if your prototype has a custom script that assumes a short lifecycle.

---

## Combat VFX (`magias.fx`)

`magias.fx` re-exports the emitter core and adds projectiles, composite effects, lightning and presets. One require is enough:

```lua
local magias = require("magias.fx")
local v3 = vmath.vector3

function init(self)
    self.projectiles = {}

    self.projectiles[#self.projectiles + 1] = magias.fireball({
        mode = "2d",
        position = go.get_world_position() + v3(55, 55, 0),
        direction = v3(1, 0, 0),
        physics = true,
        collision_id = "collisionobject",
        hit_groups = { "enemy" },
        on_hit = function(info)
            magias.hit_spark({ mode = "2d", position = info.position })
        end,
    })
end

function update(self, dt)
    for i = #self.projectiles, 1, -1 do
        local projectile = self.projectiles[i]
        projectile:update(dt)
        if not projectile:is_alive() then
            table.remove(self.projectiles, i)
        end
    end
    -- Required for impacts, muzzle flashes, lightning and other detached effects.
    magias.update(dt)
end

function final(self)
    for i = 1, #self.projectiles do
        self.projectiles[i]:destroy()
    end
    magias.runtime.clear()
end
```

Call `magias.update(dt)` exactly once per frame. Projectiles are owned by your script; effects spawned by trails, impacts, muzzles and lightning are owned by the runtime and clean themselves up.

### Projectiles

`magias.projectile(config)` creates a factory instance and returns a projectile table.

| Key | Default | Description |
| --- | --- | --- |
| `factory` / `factory_url` | required | Factory config (`url`, `component_id`, `type`, `collisionobject_id`) or a plain URL string. |
| `mode` | inferred | `"2d"` or `"3d"`; sprite factories infer 2D, models/meshes infer 3D. |
| `position` / `from` / `offset` | caller GO | World spawn position. Without any of them the projectile starts at the calling GO. |
| `direction` | `(0,1,0)` | Unit travel direction. |
| `speed` | `600` / `6` | Units per second. |
| `lifetime` | `3` | Seconds before the projectile destroys itself. |
| `scale` | `(1,1,1)` | GO scale. |
| `color` / `tint` | white | Initial `tint` property (use a `vector4` to keep alpha). |
| `face_direction` | `true` | Rotate the GO toward its velocity. 2D sprites face +X, 3D models face +Z. |
| `gravity`, `acceleration` | zero | Per-frame acceleration. Magias re-applies the velocity in physics mode, so world gravity does not pull the projectile; use `gravity` for deliberate arcs. |
| `homing` | `nil` | `{ target = vector3 or function(P), turn_rate = 4, acceleration = nil }`. |
| `physics` | `false` | Enable Box2D collision events. Requires `collision_id`/`factory.collisionobject_id`. |
| `hit_groups`, `ignore_groups` | all | Lists of collision group names. |
| `pierce` | `0` | Extra objects the projectile passes through before being destroyed. |
| `hit_cooldown` | `0.05` | Seconds before the same object can trigger `on_hit` again. |
| `on_hit(info)` | `nil` | Called for each accepted hit. Return `false` to cancel the impact effect and destruction. |
| `on_spawn(projectile)` | `nil` | Called once after the GO is created and positioned, before the muzzle flash. |
| `on_destroy(projectile, reason, info)` | `nil` | Called after the GO is deleted. |
| `on_update(projectile, dt)` | `nil` | Called after each update. |
| `trail` / `aura` | `nil` | Emitter definition (or list, or `function(P)`) that follows the projectile. |
| `impact` | `nil` | Emitter definition or `function(P, hit_info)` spawned at the hit position. |
| `muzzle` | `nil` | Emitter definition spawned at the spawn position. |
| `particle_factory`, `impact_factory` | projectile factory | Fallback factories for trail and impact emitters. |

`info` contains `projectile`, `event`, `position`, `normal`, `other_id`, `other_group` and `other_position`.

Methods: `projectile:update(dt)`, `:destroy(reason, info)`, `:is_alive()`, `:get_position()`, `:set_direction(direction)`, `:set_speed(speed)` and `:spawn_effect(definition, position)`.

Physics projectiles need a dynamic collision object in the prototype and a matching collision group/mask. Box2D detects the hits while Magias keeps control of the linear velocity each frame. Magias installs one `physics.set_event_listener` per physics world and routes events by game object id, so the prototype needs no script.

### Composite effects

`magias.effect(config)` groups emitters under one update and cleanup loop:

```lua
local wave = magias.effect({
    anchor = go.get_world_position(),
    duration = 0.4,
    emitters = {
        magias.presets.shockwave({ mode = "2d" }),
        magias.presets.dust({ mode = "2d" }),
    },
    on_finished = function(effect) print("done") end,
})
wave:start()
magias.runtime.add(wave)
```

| Key | Description |
| --- | --- |
| `emitters` | List of emitter definitions. A single `emitter`/`particle` config is also accepted. |
| `anchor` | Position, URL or function used for emitters without their own `emitter.anchor`. |
| `duration` | Seconds before emission stops; live particles still finish. |
| `on_finished(effect)` | Called once when the effect stops and has no live particles. |

Methods: `:start()`, `:stop()`, `:pause()`, `:resume()`, `:update(dt)`, `:count()`, `:is_finished()`, `:clean()` and `:add(definition)`.

### Lightning

`magias.lightning(config)` spawns a procedural bolt made of segment game objects. The endpoints stay fixed while the interior jitters every frame.

| Key | Default | Description |
| --- | --- | --- |
| `factory` | `/fx_factory#quad_beam` / `#cube_glow` | Segment prototype factory. |
| `from`, `to` | — | `vector3` or functions returning one; the world endpoints. |
| `segments` | `12` | Number of segment GOs. |
| `width` | `7` / `0.07` | Segment thickness. |
| `jitter` | `0.12` | Interior offset as a fraction of the bolt length. |
| `duration` | `0.18` | Seconds before the bolt fades out. |
| `color`, `alpha` | light blue, `1` | Initial tint and intensity; both fade to zero over `duration`. |
| `flicker` | `true` | Rebuild the bolt shape every frame; `false` keeps the shape and only fades. |
| `seed` | time-based | Deterministic jitter source. |
| `on_finished(bolt)` | `nil` | Called after cleanup. |

For 2D bolts use a quad prototype (the included `quad_beam`); for 3D use a cube/box whose long axis is **Z** (`cube_glow`), because segments are scaled along local Z. `magias.create_lightning(config)` returns an unstarted bolt if you want to manage it yourself.

### Presets

`magias.presets` exposes the raw config builders. The convenience wrappers spawn and return live objects:

| Function | Result |
| --- | --- |
| `magias.fireball(opts)` | Projectile with a fire trail, muzzle flash and impact burst. |
| `magias.hadouken(opts)` | Bigger energy projectile that pierces one target by default. |
| `magias.hit_spark(opts)` | Instant radial spark burst at `opts.position`. |
| `magias.shockwave(opts)` | Instant expanding ring at `opts.position`. |

Common options: `mode`, `position`/`from`, `direction`, `speed`, `lifetime`, `scale`, `color`, `factory`, `particle_factory`, `trail_color`, `impact_color`, plus every projectile option (`physics`, `collision_id`, `hit_groups`, `pierce`, callbacks, ...). Use `muzzle = false` to skip the fireball muzzle flash. Pass your own factories to replace the `fx_factory` defaults entirely.

Raw builders: `presets.fire_trail`, `energy_trail`, `fire_impact`, `energy_impact`, `hit_spark`, `shockwave`, `muzzle_flash`, `dust`, `fireball_projectile`, `hadouken_projectile` and `lightning`.

### Runtime

`magias.runtime` holds detached effects:

- `magias.update(dt)` advances and auto-cleans them.
- `magias.runtime.count()` returns the number of live effects.
- `magias.runtime.clear()` cleans everything; call it from `final()`.

`magias.spawn_effect(config)` is a shortcut for `effect.create` + `start` + `runtime.add`. `magias.create_effect` and `magias.create_lightning` return unstarted objects; `magias.create_projectile` is the alias for `magias.projectile`.

---

## Defaults at a glance

| Setting | 2D | 3D |
| --- | --- | --- |
| Component inference | sprite → 2D | model/mesh → 3D |
| Emitter shape | point | point |
| Max particles | 64 | 64 |
| Burst | 1 every 0.2 s | 2 every 0.1 s |
| Lifetime | 0.2 in / 1.0 life / 0.3 out | 0.15 / 1.0 / 0.35 |
| Scale | 8 → 24 → 0 | 0.04 → 0.22 → 0 |
| Movement | angle 270, speed 80 | up, spread 35°, speed 1.5 |
| Gravity | none | `(0, -0.3, 0)` |
| Drag | 0 | 0.1 |

---

## Migration from Acid Rain

Magias keeps most config names but is not a drop-in replacement:

1. Require `magias.magias` instead of `acidrain.acidrain`.
2. `factory.url` + `factory.component_id` are the new names; `sprite_id` is accepted.
3. Set `factory.type = "sprite"` for sprite prototypes; `"model"` is the default.
4. `mode = "2d"` is inferred for sprites (when using a table factory config).
5. `velocity` is accepted as an alias for `speed`, but means units per second now.
6. `gravity_x/y/z` are accelerations per second squared, not per-frame nudges.
7. Movement uses trapezoidal integration and a real `drag` coefficient.
8. `custom_func` receives a context table and returns a velocity vector; the old object-with-update style is gone.
9. 2D angles keep Acid Rain's convention: 0 right, 90 down, 270 up.
10. Emitters support both `emitter.start()` and `emitter:start()`. Pooling is on by default.

---

## Examples

- `examples/3d_cubes/` — four cube emitters (fountain, wire cube, vortex, pedestal fountain) and a perspective orbit camera.
- `examples/2d_sprites/` — star fountain, rectangle-edge angle sequence, flipbook emoji and additive blob flame.
- `examples/vfx/` — combat training room with fireballs, hadoukens, lightning, shockwaves, hit sparks and dust; projectiles collide with the target through Box2D.
- `main/` — boot collection and menu.

Controls:

- **Space** — cycle through the 3D cube, 2D sprite and VFX demos.
- **3D:** drag to orbit, wheel to zoom, `P` to pause.
- **2D:** arrow keys move the emitter, `P` to pause.
- **VFX:** `1` fireball, `2` hadouken, `3` lightning, `4` shockwave, `5` dust, `0` toggle auto-casting, `P` pause auto-casting.

---

## Tests

```bash
lua tests/run.lua
luajit tests/run.lua
```

The suite runs against a small Defold mock and covers 2D/3D movement, angles, shapes, lifetime phases, pooling, easing, animations, determinism, validation, rate emission, curves, modifiers, composite effects, projectiles/physics hits, lightning and the example scripts (75 tests).

The whole project also builds headlessly with Defold 1.14's `bob` (used during development):

```bash
.tools/jdk/bin/java -jar .tools/bob.jar --root . --platform x86_64-linux --variant debug --archive --output build build
```

---

## Repository layout

```
magias/
  magias.lua            -- emitter and particle runtime
  easing.lua            -- easing resolver and sampler
  easing_lookup.lua     -- generated Defold easing curves
  fx.lua                -- high-level entry point (core + VFX)
  effect.lua            -- composite emitter groups
  projectile.lua        -- travelling projectiles with trails and impacts
  lightning.lua         -- procedural segmented bolts
  presets.lua           -- fireball/hadouken/spark/shockwave/dust recipes
  runtime.lua           -- detached-effect list and update loop
  physics_events.lua    -- shared physics event dispatcher
  util.lua              -- vector/copy/merge helpers
  assets/               -- cube/quad/sphere glTFs, shaders, materials, prototypes, factories
  render/               -- render resource/script with the "magias" and "magias_add" predicates
examples/               -- 3D cube, 2D sprite and combat VFX demos
main/                   -- boot collection and menu
docs/defold/            -- offline copy of Defold 1.14 documentation for agents
tests/                  -- headless Lua tests and Defold mock
tools/                  -- doc downloader/splitter and easing generator
```

See `docs/README.md` and `docs/AGENTS.md` for the offline documentation and agent workflow.

---

## License

MIT. See `License.md` and `THIRD_PARTY_NOTICES.md`.

Magias is inspired by and derived from **Acid Rain** by AppRobo Games (MIT). The cube glTF is derived from Defold's built-in `cube.gltf` (Defold License 1.0). The render script is based on Defold's `default.render_script` (Defold License 1.0).
