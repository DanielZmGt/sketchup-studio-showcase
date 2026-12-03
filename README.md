# sketchup-studio — architectural modelling driven by Claude Code agents

## What it is

sketchup-studio turns a short written brief for a house into a measured 3D model, an annotated floor plan and exported views in SketchUp. Claude Code drives SketchUp through the SketchUp MCP server (most of the work goes through `eval_ruby`), and the work is split across six specialised agents: a planner writes a dimensioned spec, a sourcer pulls real furniture from 3D Warehouse, a builder models the spec phase by phase, a reviewer and a structural checker measure the result and return numbered defect lists, and a presenter produces scenes, plans and PNG exports. All geometry goes through one Ruby modelling library, `lib/hm.rb`, so every agent builds walls, slabs, openings and labels the same way. The repository is in Spanish (Mexican construction terminology); this README is in English for reviewers.

## My role

I'm the sole author of the repository. I designed the pipeline, the agent roles and their hand-off contracts, the modelling conventions and the spec format, and I built the Ruby library and the Python tools, iterating on them with Claude Code while modelling real residential projects. The agent pipeline is the product, so the agent definitions are included here.

## Tech stack

- **SketchUp 2022/2024 Pro** with its Ruby API (geometry, materials, scenes, sections, styles, shadows) and the **LayOut Ruby API** for scripted drawing sets
- **Claude Code** subagents (`.claude/agents/*.md`) with the **SketchUp MCP server** declared inline per agent
- **Ruby** — `lib/hm.rb` (~2,500 lines) and `lib/hm_layout.rb` (~1,350 lines)
- **Python 3** — a raw JSON-RPC client for the SketchUp extension, 3D Warehouse search/unpack tools, and a Pillow texture generator
- **Chrome** (Claude in Chrome) for logged-in 3D Warehouse downloads

## Architecture

```mermaid
flowchart LR
    U([User brief]) --> MAIN[Main Claude Code session<br/>orchestrator, PIPELINE.md]
    MAIN -->|brief.md| PL[sketchup-planner<br/>no SketchUp access]
    PL -->|spec.md + assumptions| MAIN
    MAIN -->|user approves spec| SO[sketchup-sourcer<br/>3D Warehouse]
    SO -->|components/ + sources.md| B
    MAIN -->|one phase per dispatch| B[sketchup-builder<br/>writes the model]
    B --> R[sketchup-reviewer<br/>read-only, DEFECTS: n]
    R -->|numbered defects| B
    B --> ST[sketchup-structural<br/>read-only, BUILDABILITY: n]
    ST -->|spec change| PL
    ST -->|model change| B
    R -->|DEFECTS: 0| P[sketchup-presenter<br/>scenes, plan, labels, PNGs]
    P --> R
    subgraph SketchUp
      MCP[MCP extension :9876] --- RB[lib/hm.rb + hm_layout.rb]
    end
    B -. eval_ruby .-> MCP
    R -. queries only .-> MCP
    ST -. queries only .-> MCP
    P -. eval_ruby .-> MCP
    SO -. load + vet .-> MCP
```

Only one agent touches SketchUp at a time: there is a single open model, and two agents writing to it would corrupt each other's work. The main session has no SketchUp tools at all; each agent that needs them starts its own MCP server from the `mcpServers` block in its definition, and the server stops when the agent finishes.

## Notable problems solved

1. **Agents with hard boundaries and machine-checkable hand-offs.** The planner never touches SketchUp; the reviewer and structural checker get an explicit tool allowlist and treat `eval_ruby` as query-only; the builder makes no design decisions and stops on ambiguity. Reviews end in `DEFECTS: <n>` / `BUILDABILITY: <n>`, and a phase is done only at zero. See `PIPELINE.md` and `.claude/agents/`.
2. **Walls with openings as data.** `HM.wall(axis, a0, a1, b0, b1, z0, z1, ops)` takes openings as `[start, end, sill, head, kind, swing]` rows straight from the spec table and produces wall pieces, frames, glass, door leaves (optionally with lites and transoms) and swing arcs, each in its tagged container. See `lib/hm.rb` and the wall table in `projects/modern-house/spec.md`.
3. **Flush pieces that read as one solid and still section correctly.** `HM.clean_seams` hides joints between boxes of the same material without merging them. Faces buried against a neighbour get a fully transparent material instead of being deleted, because deleted faces open the solid and break SketchUp's section fill. The reasoning and the rejected alternatives are documented in the code and in `docs/gotchas.md`.
4. **Safe, measurable edits.** Every logical step runs inside `HM.op` (one undo step, clean abort on error), every phase starts with `HM.checkpoint`, spec rows are stamped with ids (`HM.with_id`) so later rebuilds find pieces by id, and `HM.clashes` / `HM.bbox_mm` let the reviewer measure to a 10 mm tolerance instead of eyeballing.
5. **Sourcing real furniture under a login and a rate limit.** `tools/wh_search.py` shortlists models from the public 3D Warehouse API by size and popularity. Downloads need the user's session and Chrome allows one scripted download per page, so a browser snippet packs every pick into one binary bundle (`uint32` header length + JSON index + concatenated files) that `tools/wh_unpack.py` splits. Each file is then vetted for scale, face count and extra objects. See `docs/warehouse.md` and `projects/modern-house/components/sources.md`.
6. **A fallback when the MCP server won't start.** `tools/su_call.py` speaks the extension's wire protocol directly (4-byte big-endian length prefix + JSON-RPC, `hello` then `tools/call`), so the builder and presenter can keep working from a terminal, and it never retries calls that write.
7. **Scripted drawing sets and label placement.** `lib/hm_layout.rb` builds LayOut sheets from model scenes (dimensions, tables, callouts) and records the API quirks found along the way; `HM.posicion_libre` places room labels without overlapping walls or each other.
8. **Seamless, true-scale material tiles.** `tools/make_tiles.py` builds tiling textures from CC0 photo bases: piece layout with stagger and joints, colour re-tinting that keeps the grain, and matching roughness and bump maps. Downloads are treated as untrusted (images verified, only one file taken from each zip).

`docs/gotchas.md` is the running log of failures seen in this setup (sun time zones, scene transitions, section fill, LayOut memory limits, MCP startup) with the fix that worked; every agent reads it before building or presenting.

## What's in this excerpt / what's left out

Included: the orchestration instructions (`PIPELINE.md`, originally the project's `CLAUDE.md`), the six agent definitions, the Ruby modelling and LayOut libraries, the conventions, templates, warehouse procedure and gotchas log, the Python tools, and one finished example project (`projects/modern-house/`: brief, spec, component sources and three small renders).

Left out: all SketchUp models (`.skp`), downloaded components and most renders; the other projects in the repository, which are tied to real properties and owners; project-specific glossaries and rename tables; and local machine configuration.

The example house is a demo built from a one-line request. Its spec was written after the model as a record; later projects write the spec first.

![Aerial view](projects/modern-house/renders/aerial.png)
![Floor plan](projects/modern-house/renders/floor-plan.png)

---

## Resumen en español

**sketchup-studio** convierte el brief de una casa en un modelo 3D medido, una planta con rótulos y cotas, y vistas exportadas en SketchUp. Claude Code controla SketchUp a través del servidor MCP de SketchUp, y el trabajo se reparte entre seis agentes especializados: el planificador escribe una spec acotada, el sourcer trae mobiliario real de 3D Warehouse, el builder modela por fases, el reviewer y el estructural miden el resultado y devuelven listas numeradas de defectos, y el presentador hace escenas, plantas y exportaciones PNG. Toda la geometría pasa por una sola biblioteca de Ruby, `lib/hm.rb`.

Soy el único autor del repositorio: diseñé el pipeline, los roles de los agentes y sus contratos de entrega, las convenciones de modelado y el formato de la spec, y escribí la biblioteca de Ruby y las herramientas de Python, iterando con Claude Code mientras modelaba proyectos residenciales reales.

Lo más interesante: agentes con límites estrictos y entregas verificables (`DEFECTS: 0`, `BUILDABILITY: 0`); muros con vanos descritos como datos; juntas limpias que conservan sólidos cerrados para que los cortes de sección se vean bien; puntos de control y operaciones con deshacer atómico; descarga de mobiliario de 3D Warehouse con sesión de usuario y límite diario; un cliente JSON-RPC de respaldo cuando el MCP no arranca; y juegos de planos generados por script en LayOut.

Este extracto incluye el pipeline, las definiciones de los agentes, las bibliotecas, la documentación técnica, las herramientas y un proyecto de ejemplo. Se omiten los modelos `.skp`, los demás proyectos (ligados a propiedades y dueños reales) y la configuración local.

---

Curated excerpt of a private codebase, shared for portfolio review. © Daniel Zamudio. All rights reserved.
