# Magias

**A 2D and 3D particle system for Defold, inspired by Acid Rain.**

Magias spawns particles from Defold factories, so every particle is a real game object that can use a model, sprite, mesh, flipbook animation, material or collision object. It keeps Acid Rain's emitter/movement model, adds full 3D transforms, vector movement, object pooling, deterministic seeds, custom easing and a default **cube** particle setup.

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

Run the project and press `SPACE` to switch between the 3D cube demo and the 2D sprite demo.

---

## Features

- **2D and 3D modes with one API.** 2D keeps Acid Rain's angle convention; 3D uses `vmath.vector3` directions, gravity, targets and quaternion rotation.
- **Cubes by default.** `magias/assets/` contains a cube glTF, a tinted material, a model prototype and a ready-made factory game object.
- **Sprites, models and meshes**, including sprite flipbooks and model animations for the in/life/out phases.
- **Emitter shapes:** point, line, box/rectangle, box edge, sphere, sphere surface, ellipsoid/ellipse, ellipse edge/circle and cone.
- **Movement:** direction + spread, 2D angles, angle sequences, to/from target, custom per-frame Lua functions, gravity, acceleration, drag, spin and rotate-to-direction.
- **Update methods:** per-frame integration, eased transition to a destination, and 2D Box2D physics.
- **Object pooling** (on by default): dead particles are reused instead of spawned and deleted every burst.
- **Deterministic emitters:** set `emitter.seed` to reproduce a particle sequence.
- **All Defold easings in pure Lua**, by name or `go.EASING_*` constant, plus custom sample tables. The curves are generated from Defold's own easing data, so they match `go.animate()`.
- **No `go.animate` dependency for particles**, so pooled objects reset cleanly and lifetimes are frame-rate independent.

---

## Installation

1. Copy the `magias/` folder into your project (Lua modules, shaders, materials, cube glTF, prototypes).
2. Create a factory for the particle prototype. For the default cube, add an instance of `magias/assets/cube_factory.go` to your collection and id it `cube_factory`, or embed a factory component with prototype `/magias/assets/cube.go`.
3. Choose a renderer:
   - **Opaque particles / built-in renderer:** use a prototype whose material has the `model` tag, for example `magias/assets/cube_solid.go`. Alpha blending is not available, but it works with the built-in renderer.
   - **Glowing/transparent particles:** use the default `cube.go` (tag `magias`) and the included renderer. `magias/render/magias.render` and `magias/render/magias.render_script` are Defold's default render script plus a blended `magias` pass. Set **game.project → bootstrap → render** to `/magias/render/magias.renderc`.
   Defold's project settings use compiled resource extensions, which is why
   `game.project` refers to `magias.renderc` while the source file is
   `magias.render`. Use the path shown by the editor's file picker.

4. Require the module:

```lua
local magias = require("magias.magias")
```

> Materials are drawn by tag through render predicates. Cube particles use the `magias` tag so they can be alpha blended without changing how your opaque models are rendered. If you already have a custom renderer, add a `"magias"` predicate and draw it after the opaque pass with blending on and depth writes off.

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

Shapes: `point`, `line`, `box`/`rectangle`/`cube`, `box_edge`/`rectangle_edge`, `sphere`, `sphere_surface`/`sphere_edge`, `ellipsoid`/`ellipse`, `ellipsoid_surface`/`ellipse_edge`/`circle`, `cone`. In 2D, `rectangle_edge` samples the rectangle perimeter.

### Particle config

| Key | Default 2D / 3D | Description |
| --- | --- | --- |
| `emit_qty` | `1` / `2` | Particles per burst. |
| `emit_delay` | `0.2` / `0.1` | Seconds between bursts. Emission catch-up is capped at 16 bursts per `update`. |
| `emit_repeat` | `0` | Number of bursts; `0` = unlimited. `start()` emits the first burst immediately. |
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

`scale_in` / `scale_life` / `scale_out` default to `(8,8,8)`, `(24,24,24)`, `(0,0,0)` in 2D and `(0.04)`, `(0.22)`, `(0)` in 3D.

### Movement config

| Key | Default 2D / 3D | Description |
| --- | --- | --- |
| `type` | `"angle"` / `"direction"` | `none`, `direction`, `angle`, `angle_seq`, `to_target`, `from_target`, `custom_func`. |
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
- `main/` — boot collection and menu.

Controls:

- **Space** — switch between 2D and 3D demos.
- **3D:** drag to orbit, wheel to zoom, `P` to pause.
- **2D:** arrow keys move the emitter, `P` to pause.

---

## Tests

```bash
lua tests/run.lua
luajit tests/run.lua
```

The suite runs against a small Defold mock and covers 2D/3D movement, angles, shapes, lifetime phases, pooling, easing, animations, determinism and validation.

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
  assets/               -- cube glTF, shaders, materials, prototypes, factory
  render/               -- render resource/script with the "magias" predicate
examples/               -- 3D cube and 2D sprite demos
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
