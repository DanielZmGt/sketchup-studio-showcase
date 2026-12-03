# Especificación: <nombre del proyecto>

Todo en mm, en los ejes de docs/conventions.md. El constructor (builder) construye exactamente esto; cualquier cambio regresa por el planificador.

## Supuestos
Una línea por cada campo vacío o ambigüedad del brief, con el valor elegido y por qué. El usuario aprueba estos supuestos antes de que empiece la construcción.

## Sitio
Geolocalización (latitud, longitud, desfase UTC). Nivel de terreno. Contorno del terreno. Deck, albercas, andadores, cochera y árboles como rectángulos o puntos.

## Volúmenes y niveles
| Volumen | Huella x0,y0 → x1,y1 | Nivel de piso z | Altura de muro | Losa de azotea z0 → z1 | Volados N/E/S/W |

## Muros
| Id | Eje | a0 → a1 | b0 → b1 | z0 → z1 | Material | Aberturas |

Las aberturas usan las operaciones de HM.wall: `[start, end, sill, head, kind, swing]`.

## Espacios
| Espacio | Rectángulo x0,y0 → x1,y1 | Área neta m² | Acabado de piso | Tamaño de etiqueta |

## Mobiliario y accesorios
| Elemento | Espacio | Huella x0,y0 → x1,y1 | Altura | Orientación | Fuente (caja o clave de 3D Warehouse) |

## Presentación
Escenas a generar, punto de vista de la cámara (ojo/objetivo) para cada vista exterior, cadenas de cotas, fecha y hora del sol.

## Verificaciones
Indica cada una como aprobada, con sus números:
- cada espacio cumple los mínimos de la tabla del planificador
- el giro de cada puerta queda libre de mobiliario
- circulación ≥ 900 en cada recorrido; pasillo de cocina ≥ 1000
- espacios más muros suman la huella bruta (±1 %)
