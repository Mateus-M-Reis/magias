# Agent guide

Read this before changing Magias. It records the design, the Defold facts that
matter, and the checks that must pass.

## What this repository is

A Defold 1.14 project that contains:

- `magias/` — the reusable particle/VFX extension (Lua, shaders, materials,
  glTFs, prototypes, factories, renderer).
- `examples/` — three demos used as living integration tests: 3D cubes, 2D
  sprites and combat VFX.
- `main/` — boot collection, menu script and GUI.
- `docs/defold/` — offline copy of the official Defold 1.14 docs.
- `tests/` — headless Lua tests with a Defold mock.

The project was renamed from Acid Rain. The old `acidrain/` folder and old
example collections are gone.

## Commands

```bash
# Fast unit tests (both runtimes are useful; Defold uses LuaJIT)
lua tests/run.lua
luajit tests/run.lua

# Syntax check every Lua/script file
find . -name '*.lua' -o -name '*.script' -o -name '*.gui_script' | xargs -n1 luac -p

# Full Defold content build (Java + bob.jar; .tools is gitignored)
.tools/jdk/bin/java -jar .tools/bob.jar \
  --root "$PWD" --platform x86_64-linux --variant debug \
  --archive --output build build

# Refresh offline docs + easing table
bash tools/fetch_defold_docs.sh
```

### Runtime smoke test (optional, Linux)

`bob` can produce a **headless** engine that runs the real scripts with a null
graphics adapter. This catches runtime-only Lua/API mistakes that the build and
the mock cannot. The bundled engine is downloaded by `bundle`; the workflow is:

```bash
# 1. Build content for the headless variant
.tools/jdk/bin/java -jar .tools/bob.jar --root "$PWD" --platform x86_64-linux \
  --variant headless --archive --output build build

# 2. bob's bundle command reads build/default, so stage the content there
rm -rf build/default && mkdir -p build/default
find build -maxdepth 1 -mindepth 1 ! -name default -exec cp -a {} build/default/ \;

# 3. Bundle and run for a few seconds
.tools/jdk/bin/java -jar .tools/bob.jar --root "$PWD" --platform x86_64-linux \
  --variant headless --archive --bundle-output .tools/headless bundle
cd .tools/headless/Magias && timeout 8s ./Magias.x86_64 > ../../../.tools/headless.log 2>&1 || true
grep -c "ERROR:SCRIPT" ../../../.tools/headless.log   # must be 0
```

Expected non-fatal noise in this mode: an application-support-path warning and,
for the 2D demo, a "texture exceeds 1024x1024" warning from the null graphics
adapter. `ERROR:SCRIPT` lines are the ones that matter.

The boot script starts on the 3D demo, so a plain smoke run only exercises that
collection. The VFX demo is covered by `tests/run.lua` (script, projectiles,
lightning, runtime cleanup); to smoke it in the engine, temporarily put `"vfx"`
first in `main/main.script`'s `ORDER`, run, then restore it.

`game.project` uses Defold's compiled resource extensions
(`/main/main.collectionc`, `/magias/render/magias.renderc`), matching the
official examples. Do not "fix" these to `.collection` / `.render`.

## Architecture

`magias/magias.lua` is a single emitter runtime with local closures. There is no
global state except a seed counter.

- **Config normalization** merges mode defaults, accepts Acid Rain aliases and
  validates values once at `create()`. `magias.create()` with no factory at all
  defaults to `/cube_factory#factory` + component `model` (`M.DEFAULT_FACTORY`).
- **Particles are tables** holding `id`, `component_url`, `position`, `velocity`,
  lifetime phase, colors and transform state. They are not hidden userdata, so
  `emitter:iterate()` can expose them.
- **Visuals are manual.** Position, tint, scale and rotation are written every
  frame with `go.set_position`, `go.set`, `go.set_scale` and `go.set_rotation`.
  Do not reintroduce `go.animate` for particle properties: pooled objects and
  cancellation make that fragile.
- **Lifetime phases** are evaluated from `age`, `time_in`, `time_life` and
  `time_out`, with easing per property.
- **Emission** is driven by `update(dt)` and an accumulator, not `timer.delay`.
  `start()` emits the first burst immediately.
- **Pooling** parks a dead GO at `PARK_POSITION`, scales it to `0.0001`, makes it
  transparent and disables its collision object. Prototypes therefore must not
  contain scripts.
- **Movement:** per-frame integration uses trapezoidal integration for constant
  acceleration. `transition` computes a destination at spawn and interpolates.
  `physics` sends `apply_force` and is 2D-only.
- **Randomness** is a local LCG so `emitter.seed` is deterministic and tests do
  not touch the global RNG.

`magias/easing.lua` resolves names/constants and samples Defold's published
tables. `magias/easing_lookup.lua` is generated from
`docs/defold/source/easing_lookup.h` by `tools/gen_easing_lua.py`. Never edit the
generated file by hand; regenerate it.

### VFX layer

`magias/fx.lua` is the high-level entry point. It re-exports the core module and
wires together `effect`, `projectile`, `lightning`, `presets` and `runtime`.
Keep it a thin facade; behaviour belongs in the module that owns it.

- **Effects** (`effect.lua`) group emitter configs under one update/cleanup
  loop. Definitions are plain tables (presets return them), so they can be
  nested and copied. Emitters without their own `anchor` inherit the group
  anchor, which may be a position, URL or function. An effect is finished when
  it is not running and has no live particles; `runtime` then cleans it.
- **Projectiles** (`projectile.lua`) create one factory GO and live outside the
  emitter runtime. They are manually integrated; with `physics` set, Box2D detects
  collisions but Magias still re-applies `linear_velocity` every frame so world
  gravity does not drag the projectile off course. Trail/impact/muzzle emitters
  are ordinary effects. Physics hits go through `physics_events.lua`, which
  installs one `physics.set_event_listener` and routes by game object id, so
  prototypes need no script. Destroy always unregisters the handler and cleans
  the trail.
- **Lightning** (`lightning.lua`) is a chain of segment GOs scaled/rotated
  between jittered points, then tinted to zero alpha. It does not use the
  emitter core. 2D uses quads; 3D requires a prototype long on local Z (the
  bundled `cube_glow`), because segments rotate +Z to the direction and scale Z
  to the segment length.
- **Runtime** (`runtime.lua`) is a global list of detached effects (impacts,
  muzzles, lightning). Game code must call `magias.update(dt)` once per frame;
  the runtime updates and cleans entries. It is global, not per collection.
- **Presets** (`presets.lua`) are config builders only. They default to
  `/fx_factory#...`; `examples/vfx/vfx.collection` adds
  `magias/assets/fx_factory.go` as an instance with id `fx_factory` so the
  defaults are exercised.

VFX materials (`magias_fire`, `magias_glow`, `magias_beam`,
`magias_shockwave`) share `fx.vp` and use the `magias_add` tag. The render
script draws them after the blended `magias` pass with `ONE, ONE` blending and
the depth mask already off. Add the predicate if you maintain a custom renderer.

## Defold facts that matter

- **There is no runtime component creation.** Factories require a prototype game
  object referenced by a factory component in the scene. That is why even the
  zero-config default needs an instance of `cube_factory.go` (id
  `cube_factory`) to exist; Lua cannot create the factory itself.
- **Model materials and render predicates.** Materials declare `tags`, and a
  render script draws `render.predicate({tag})` sets. `cube.material` uses the
  `magias` tag; `cube_solid.material` uses `model` (opaque, built-in renderer).
  `magias/render/magias.render_script` is Defold's default render script plus the
  blended `magias` pass and the additive `magias_add` pass. Keep it in sync with
  Defold when refreshing docs.
- **Physics event listener scope.** `physics.set_event_listener` replaces the
  events for one physics world, and every collection proxy has its own world.
  `magias/physics_events.lua` binds its dispatcher from the script that creates
  the projectile, so it belongs to the right world; it must not be installed
  from a collection that does not contain the collision objects. Because a
  proxy reload creates a new world, the listener is re-bound on every
  `register()`; do not reintroduce a process-wide "already installed" guard.
- **Camera enumeration.** `camera.get_cameras()` returns camera URLs (an array),
  which `particle.billboard` uses when `emitter.camera` is not set.
- **The default renderer already draws models** with depth testing in current
  Defold, but without blending. The custom script exists for alpha-faded cubes.
- **Model component data format** lives in `magias/assets/cube.go`; the glTF
  material slot is named `cube` and must match the glTF's material name.
- **Sprites are 2D.** `mode = "3d"` with `factory.type = "sprite"` is rejected.
- **3D physics** is possible with Defold's Bullet 3D API, but this project still
  uses Box2D-style forces only. This is the main known feature gap.
- **Quaternions:** Defold's arbitrary-axis constructor is
  `vmath.quat_axis_angle(axis, radians)`. There is no `quat_rotation_axis`; using
  it only fails at runtime, not at build time.
- **Project settings** for render and collection paths use compiled extensions;
  see the official examples under `docs/defold/`.

## Offline documentation

Start at `docs/defold/INDEX.md`. High-value files:

- `docs/defold/api/go-lua.md` — GO API, easing constants, playback.
- `docs/defold/api/vmath-lua.md` — vector/quaternion functions.
- `docs/defold/api/factory-lua.md` and `docs/defold/manuals/factory.md`.
- `docs/defold/manuals/model.md`, `mesh.md`, `material.md`, `render.md`.
- `docs/defold/manuals/camera.md` and `docs/defold/api/camera-lua.md`.
- `docs/defold/api/bullet3d-lua.md` — 3D physics for a future update.

When adding a Defold API call, confirm its exact signature in these files first.
`docs/defold/` is generated; do not edit it.

## Conventions

- Lua must stay Lua 5.1/LuaJIT compatible: no `goto`, no integer division, no
  bitwise operators. `math.atan2` exists in LuaJIT; the code falls back to
  `math.atan(y, x)` for newer Lua.
- User-facing errors start with `magias:`.
- Lua methods are colon-style: declare `function M:method(a)`, never
  `function M:method(self, a)`. The colon already binds `self`, so a trailing
  `self` parameter shifts every argument by one and only fails at runtime.
- Configuration aliases are cheap; keep Acid Rain compatibility where practical.
- Add a test in `tests/run.lua` for every behaviour change. Tests use
  `tests/mock_defold.lua`, which implements only the API surface the library
  needs; extend the mock rather than weakening a test.
- Update `README.md` when config keys, defaults or methods change.
- Keep the demo collections working: they are the only integration coverage.

## Adding a feature

1. Search the offline docs for the relevant Defold API.
2. Add a failing test in `tests/run.lua` (mock the needed API if necessary).
3. Implement it in the module that owns the behaviour (`magias.lua` for core
   emission/movement, `effect.lua`/`projectile.lua`/`lightning.lua` for the VFX
   layer, `presets.lua` for recipes), keeping normalization separate from
   runtime.
4. Run both `lua` and `luajit` test suites.
5. Run the bob build to catch asset/script/reference errors.
6. Update `README.md` and this file if the design changes.

### Adding an emitter shape

Add the name to `SHAPES`, implement sampling in `sample_emitter_position`, and
test that samples stay inside/on the shape. Remember to clamp 2D particles to
`z = 0`.

### Adding a movement type

Add the type to validation, initialise its velocity/destination in
`build_particle`, integrate it in `update_particle`, and add a deterministic
test with a fixed seed.

## Known limitations / roadmap

- 3D physics (Bullet 3D). The current `physics` method is 2D-only, and
  projectile hit events come from Box2D.
- VFX additively blended materials require the included renderer (or a custom
  `magias_add` predicate). The built-in renderer only draws them as opaque
  models.
- 3D lightning needs a prototype whose long axis is local Z; the bundled
  `cube_glow` cube satisfies this, a flat quad does not.
- The effect runtime is a global list; it is not partitioned per collection
  proxy. Call `magias.runtime.clear()` when tearing down a collection.
- GPU instancing for large cube counts. Every particle is its own model component
  today, which is flexible but not the fastest possible path.
- No editor plugin: the extension is configured from Lua.
- Particle colors are sampled per phase independently; per-particle multi-stop
  gradients are supported, but a list of base colors and a list of life colors
  are sampled separately. Use one base color per emitter for predictable
  gradients.
- Headless tests cover logic, not rendering. Visual verification requires Defold.
