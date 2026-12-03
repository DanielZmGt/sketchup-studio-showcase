# Convenciones de modelado

## Espacio

- Milímetros en todo: especificaciones, scripts, etiquetas, cotas. `HM.setup` fija las unidades de visualización del modelo en mm.
- +X es este, +Y es norte, +Z es arriba. Origen en la esquina exterior suroeste de la huella principal. El nivel de piso terminado de planta baja es z = 0; las losas quedan por debajo.
- La geolocalización del sitio va en el brief. El presentador fija `shadow_info` Latitude, Longitude y TZOffset a partir de ella.

## Estructura

| Elemento | Valor predeterminado |
|---|---|
| Muro exterior | Espesor 250, cara exterior sobre la línea de huella |
| Muro divisorio interior | Espesor 100, centrado en su eje |
| Muro estructural / muro húmedo | 200 |
| Losa de piso | 300 por debajo de z = 0 |
| Losa de azotea plana | Espesor 300; volado de 600 en norte, este y oeste, de 1200 a 1500 en el lado del sol |
| Altura de plafón / de muro | 3000 estándar; las salas y estancias pueden llegar a 4000 |
| Altura de puerta | 2400 interior, 2700 de acceso |
| Antepechos de ventana | 900 en recámaras, 1050 sobre cubiertas, 1500 en baños, 0 en cancel corredizo |

Las aberturas se escriben como operaciones de HM.wall: `[start, end, sill_z, head_z, :win|:slide|:door|:open, swing_dir]`.

## Contenedores y etiquetas

Toda la geometría está dentro de uno de estos grupos de nivel superior. El contenedor lleva la etiqueta; lo que está dentro no lleva etiqueta, así que al activar o desactivar una etiqueta se oculta todo el contenedor.

| Contenedor / etiqueta | Contiene |
|---|---|
| Estructura | losas, muros, marcos, hojas de puerta, columnas, muros aleta |
| Acristalamiento | paños de vidrio |
| Azotea | losas de azotea, techos de cochera |
| Mobiliario | mobiliario, accesorios, electrodomésticos, vehículos |
| Sitio | terreno, decks, albercas, andadores, árboles |
| Textos | nombres y áreas de cuarto (texto 3D en z = 1000) |
| Cotas | cadenas de cotas lineales en z = 0 |
| Giros de puerta | arcos de piso de 90 grados |
| Terminados | detalle de presentación (fase R3m de un proyecto): placas de piso, zoclos, herrajes, cortinas, instalaciones visibles. Visible en escenas de render y oculto en las de planos (`HM::PLAN_SCENE`). Adentro, ensambles sin etiqueta; no entra en `SEAM_CONTAINERS` |

## Nombres

- Todo grupo o instancia que representa un objeto recibe un nombre: "Sofa", "King bed", "Entry fin wall". Las piezas estructurales creadas con HM.wall no llevan nombre.
- Una definición de componente cargada desde 3D Warehouse se llama `WH <key>` (el nombre base del archivo en `components/`). Sus instancias se nombran según su función ("Nightstand", "WC").
- Escenas: `Floor plan`, `Exterior - <viewpoint>`, `Vista aerea`, más `Section - <name>` o `Elevation - <side>` cuando se hagan.

## Operaciones

- Un `HM.op("<name>") { ... }` por cada paso lógico, para que un solo deshacer lo revierta y un fallo aborte limpiamente.
- `eval_ruby` devuelve el `.to_s` de la última expresión. Termina los scripts con una cadena de resumen breve (conteos, límites), nunca con un volcado de cada entidad.
