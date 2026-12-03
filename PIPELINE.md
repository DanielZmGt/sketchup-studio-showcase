<!-- Instrucciones de orquestación del pipeline (originalmente CLAUDE.md, que lee la sesión principal de Claude Code). Se quitó una línea sobre la configuración de discos de la máquina local. -->

# sketchup-studio

Modelos arquitectónicos construidos en SketchUp 2024 Pro a través del servidor MCP `sketchup` (`eval_ruby` hace la mayor parte del trabajo). Un proyecto por carpeta bajo `projects/<slug>/`.

## Pipeline

La sesión principal orquesta seis agentes, estrictamente uno a la vez: SketchUp tiene un solo modelo abierto, así que dos agentes tocándolo al mismo tiempo corrompen el trabajo del otro.

1. **sketchup-planner** convierte `brief.md` en `spec.md`. Muéstrale al usuario los supuestos de la spec y obtén su aprobación antes de construir nada.
2. **sketchup-sourcer** (opcional) llena `components/` con modelos verificados de 3D Warehouse para el cuadro de mobiliario de la spec. Requiere que el usuario tenga sesión iniciada en 3D Warehouse en Chrome.
3. **sketchup-builder** construye a partir de `spec.md` una fase a la vez: cascarón, techo, interior, sitio, componentes.
4. **sketchup-reviewer** se ejecuta después de cada fase del builder y devuelve una lista numerada de defectos. Entrega la lista de vuelta al builder; la fase está terminada cuando el reviewer reporta **0 defectos**.
5. **sketchup-structural** verifica que el modelo sea construible (mampostería confinada: trayectorias de carga, claros, voladizos, vanos, confinamiento) y devuelve una lista numerada de hallazgos `BUILDABILITY`. Ejecútalo después de las fases estructurales (cascarón, techo) y después de cualquier cambio estructural; envía las correcciones al planner (spec) o al builder (modelo).
6. **sketchup-presenter** hace las escenas, la planta, las etiquetas, las cotas y las exportaciones PNG; el reviewer revisa esto al final.

El servidor MCP de SketchUp está definido en línea (`mcpServers`) en el encabezado de los agentes builder, reviewer, structural, presenter y sourcer: arranca con el agente y se detiene cuando este termina. La sesión principal no tiene herramientas de SketchUp; envía una lectura del modelo al reviewer y un cambio del modelo al builder. Cambiar la versión o el puerto del servidor es una edición de cinco archivos.

Despacha cada agente con la ruta del proyecto. Transmite las listas de defectos textualmente. Informa al usuario entre etapas: los cambios de spec los decide el usuario, nunca el builder.

## Estructura del proyecto

```
projects/<slug>/
  brief.md       lo que pidió el usuario (a partir de docs/brief-template.md)
  spec.md        la fuente única de verdad de lo que se construye
  model/         <slug>.skp; puntos de control en model/checkpoints/<slug>-<fase>.skp (fuera de git)
  components/    archivos .skp de 3D Warehouse y sources.md
  renders/       PNG exportados
```

`projects/modern-house/` es un ejemplo terminado de cada etapa.

## Reglas

- **Idioma: solo español (desde 2026-10-27).** Respuestas al usuario, prompts a los agentes, informes de los agentes, enmiendas nuevas de las specs, STATUS y commits van en español de México con tuteo (nunca voseo). Usa la terminología de obra mexicana: firme, relleno compactado, contratrabe, dala de desplante, zapata corrida, castillo, losa de cimentación, estudio de mecánica de suelos; no "slab on grade", "fill" ni "stem". Los IDs de elementos y los nombres de contenedores y etiquetas del modelo no se renombran sin decisión del usuario: las escenas de LayOut dependen de ellos.
- La geometría pasa por `lib/hm.rb`: `load "O:/sketchup-studio/lib/hm.rb"; HM.setup` al inicio de cada sesión de SketchUp. Agrega los helpers faltantes a la biblioteca, no a scripts de un solo uso.
- Crea un punto de control antes de cada fase y antes de cualquier borrado masivo o intercambio: `HM.checkpoint("<fase>")`.
- Unidades, ejes, contenedores, etiquetas y nombres: `docs/conventions.md`.
- Antes de construir o presentar, lee `docs/gotchas.md`; registra las fallas que este entorno ya ha tenido.
- Procedimiento de búsqueda y descarga en 3D Warehouse: `docs/warehouse.md`.
- Si una llamada al servidor MCP de SketchUp reporta una conexión perdida, verifica el estado con `get_model_info` antes de reintentar cualquier cosa que escriba.
