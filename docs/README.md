# Documentation

This folder contains two things:

1. **`defold/`** — a local, searchable copy of the official Defold documentation, so agents and contributors can work without network access.
2. **`AGENTS.md`** — architecture notes, constraints and a workflow for agents working on Magias.

## Offline Defold docs

The copy was generated from [defold.com/llms-full.txt](https://defold.com/llms-full.txt) (Defold 1.14) and split into one file per manual/API/example page. `defold/INDEX.md` lists every file with its official anchor.

```
defold/
  INDEX.md              -- generated index
  manuals/              -- 131 manuals
  api/                  -- 167 API reference pages (Lua, C++, extensions)
  examples/             -- 136 official example walkthroughs
  source/
    llms-full.txt       -- original single-file download
    llms.txt            -- official docs index
    default.render_script
    easing_lookup.h
    easing.cpp
    gen_easing.cpp
    README.md           -- source URLs and refresh notes
```

Useful entry points:

- Lua game object API: `defold/api/go-lua.md`
- Vector math: `defold/api/vmath-lua.md`
- Factory components: `defold/api/factory-lua.md`, `defold/manuals/factory.md`
- Models: `defold/api/model-lua.md`, `defold/manuals/model.md`
- Mesh components: `defold/manuals/mesh.md`
- Sprites: `defold/api/sprite-lua.md`
- Materials: `defold/manuals/material.md`
- Render pipeline and predicates: `defold/manuals/render.md`
- Cameras: `defold/manuals/camera.md`
- 2D physics messages: `defold/api/physics-lua.md`, `defold/manuals/physics-messages.md`
- 3D physics (roadmap for Magias): `defold/api/bullet3d-lua.md`
- GUI: `defold/manuals/gui.md`, `defold/api/gui-lua.md`

Search examples:

```bash
grep -rn "render.predicate" docs/defold/manuals/render.md
grep -rln "factory.create" docs/defold
```

## Refreshing the copy

```bash
bash tools/fetch_defold_docs.sh
```

The script re-downloads the current `llms-full.txt`, splits it, and regenerates the easing lookup. `magias/easing_lookup.lua` is generated and must not be hand-edited.
