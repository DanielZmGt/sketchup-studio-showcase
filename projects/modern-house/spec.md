# Especificación: Modern House (demo)

Escrita después de construir, como registro de lo que contiene el modelo; los proyectos posteriores escriben la especificación primero.

## Supuestos
- Una sola planta, huella principal de 16 × 10 m, porque la solicitud no daba programa: una casa compacta de dos recámaras muestra la mayor variedad.
- Volumen de la sala de 4.0 m de altura y ala de recámaras de 3.0 m, con una franja de clerestorio en el muro de crujía: el escalón de altura hace que la volumetría se lea como moderna y lleva luz al plano profundo.
- Los grandes paños de vidrio miran al sur (sala, suite principal) con un volado de techo de 1.5 m para dar sombra.
- Geolocalización de Guanajuato para las sombras (ubicación de ejemplo).

## Sitio
- Geolocalización 21.019, -101.257, UTC-6. Nivel superior del terreno z = -300.
- Césped -14000,-18000 → 26000,22000.
- Deck (ipe, nivel superior z = 0) 0,-10500 → 11000,0, alrededor de una alberca de 1000,-9000 → 10000,-5500 (nivel del agua z = -150).
- Losa de cochera -6400,4800 → 0,11200 (nivel superior z = -100); acceso -6000,11200 → -800,22000.
- Aleta de acceso (concreto aparente) 9450,-3000 → 9650,0, altura 3000.
- 10 cipreses (3D Warehouse `tree_cypress`, escala 0.62 a 0.74) en grupos de 3 al oeste de la casa, al noroeste, al este, y dos al sureste de la alberca.

## Volúmenes y niveles
| Volumen | Huella | Nivel de piso z | Altura de muro | Losa de azotea | Volados N/E/S/W |
|---|---|---|---|---|---|
| Sala | 0,0 → 7100,10000 | 0 | 4000 | 4000 → 4300 | 600 / – / 1500 / 600 |
| Ala de recámaras | 7100,0 → 16000,10000 | 0 | 3000 | 3000 → 3300 | 600 / 600 / 1200 / – |
| Cochera | -6400,4800 → 0,11200 | -100 | columnas de 150 × 150 | 2700 → 2900 | – |

Losa de piso 0,0 → 16000,10000, z -300 → 0.

## Muros
| Id | Eje | a0 → a1 | b0 → b1 | z0 → z1 | Material | Aberturas |
|---|---|---|---|---|---|---|
| S-living | x | 0 → 7100 | 0 → 250 | 0 → 4000 | aplanado | `[400,6700,0,3600,:slide]` |
| S-entry | x | 7100 → 9500 | 0 → 250 | 0 → 3000 | cedro | `[7800,8900,0,2700,:door,1]`, `[9000,9350,0,2700,:win]` |
| S-wing | x | 9500 → 16000 | 0 → 250 | 0 → 3000 | aplanado | `[10200,11800,900,2400,:win]`, `[13000,15500,0,2700,:slide]` |
| N-living | x | 0 → 7100 | 9750 → 10000 | 0 → 4000 | aplanado | `[900,5600,1050,1650,:win]` |
| N-wing | x | 7100 → 16000 | 9750 → 10000 | 0 → 3000 | aplanado | `[7800,8800,1500,2100,:win]`, `[10300,11700,1500,2100,:win]`, `[12900,14000,1500,2100,:win]` |
| W | y | 250 → 9750 | 0 → 250 | 0 → 4000 | aplanado | `[600,4900,0,3600,:slide]`, `[7000,7950,0,2400,:door,1]` |
| E | y | 250 → 9750 | 15750 → 16000 | 0 → 3000 | aplanado | `[1500,3500,900,2400,:win]` |
| Spine lower | y | 250 → 9750 | 6900 → 7100 | 0 → 3000 | aplanado | `[800,5700,0,2700,:open]` |
| Spine clerestory | y | 250 → 9750 | 6900 → 7100 | 3000 → 4000 | aplanado | `[600,9400,3350,3850,:win]` |
| Hall S | x | 9450 → 12450 | 4450 → 4550 | 0 → 3000 | aplanado | `[10000,10900,0,2400,:door,-1]` |
| Hall N | x | 7100 → 12450 | 5650 → 5750 | 0 → 3000 | aplanado | `[7600,8500,0,2400,:door,1]`, `[10500,11300,0,2400,:door,1]` |
| Foyer/Bed 2 | y | 250 → 4550 | 9450 → 9550 | 0 → 3000 | aplanado | – |
| Utility/Bath | y | 5650 → 9750 | 9450 → 9550 | 0 → 3000 | aplanado | – |
| Suite | y | 250 → 9750 | 12450 → 12550 | 0 → 3000 | aplanado | `[4600,5600,0,2400,:door,1]` |
| Suite N | x | 12550 → 15750 | 5650 → 5750 | 0 → 3000 | aplanado | `[12900,13700,0,2400,:door,1]`, `[14700,15500,0,2400,:open]` |
| En-suite/Closet | y | 5750 → 9750 | 14250 → 14350 | 0 → 3000 | aplanado | – |

## Espacios
| Espacio | Rectángulo | Área neta m² | Piso | Altura de etiqueta |
|---|---|---|---|---|
| Sala / cocina / comedor | 250,250 → 6900,9750 | 63.2 | concreto pulido | 260 |
| Vestíbulo | 7100,250 → 9450,4450 | 9.9 | concreto pulido | 240 |
| Pasillo | 7100,4550 → 12450,5650 | – | concreto pulido | 240 |
| Lavandería | 7100,5750 → 9450,9750 | 9.4 | concreto pulido | 220 |
| Baño | 9550,5750 → 12450,9750 | 11.6 | azulejo | 240 |
| Recámara 2 | 9550,250 → 12450,4450 | 12.2 | concreto pulido | 200 |
| Recámara principal | 12550,250 → 15750,5650 | 17.3 | concreto pulido | 180 |
| Baño de la suite | 12550,5750 → 14250,9750 | 6.8 | azulejo | 170 |
| Clóset | 14350,5750 → 15750,9750 | 5.6 | concreto pulido | 170 |

## Mobiliario y accesorios
| Elemento | Espacio | Centro o huella | Orientación | Fuente |
|---|---|---|---|---|
| Sofá en L | Sala | centro 2700,2500 | sur; chaise al oeste | `sofa`, espejeado en X, girado 180 |
| Par de sillones | Sala | centro 5100,2350 | oeste | `armchair`, rot -90 |
| Mesa de centro | Sala | centro 3300,1900 | – | `coffee_table` |
| Tapete | Sala | 900,900 → 4900,3900 | – | caja |
| Juego de comedor (mesa + 8) | Comedor | centro 3300,5400 | eje largo E-W | `dining_table`, rot 90 |
| Isla | Cocina | 1500,7300 → 5000,8200, alt. 900 | – | caja |
| Cubierta lineal | Cocina | 700,9150 → 5800,9750, alt. 900 | sur | caja |
| Muebles altos | Cocina | 6250,7300 → 6900,9750, alt. 2400 | oeste | caja |
| Consola | Vestíbulo | 7200,1400 → 7550,3200 | este | caja |
| Cama queen | Recámara 2 | centro 11205,2200 | cabecera este | `bed_queen`, rot 90 |
| Cama king | Principal | centro 13796,2850 | cabecera oeste | `bed_queen`, escala X 1.12, rot -90 |
| Burós ×4 | Recámaras | centros 12150,950 / 12150,3450 / 12860,1450 / 12860,4250 | – | `modern end table` (de `bed_king`), escala 0.6 |
| Ropero | Recámara 2 | 11000,3850 → 12440,4440, alt. 2200 | sur | caja |
| Banca, silla de descanso | Principal | 15150,2100 → 15550,3600; 15000,700 → 15600,1300 | – | caja |
| Muebles de lavabo ×2 | Baños | centros 9920,7650 / 12920,7550 | este | `vanity` |
| WC ×2 | Baños | centros 9850,9480 / 12850,9480 | sur, apoyados en el muro N | `toilet`, rot 90 |
| Tina | Baño | centro 11670,9360 | – | `bathtub` |
| Charola de regadera + mampara | Baño de la suite | 13450,7800 → 14240,9740 | – | caja |
| Estantería de clóset | Clóset | 14360,6700 → 14900,9740; 15200,6750 → 15740,9740 | – | caja |
| Lavadora y secadora | Lavandería | centro 8845,9470 | sur | `washer_dryer`, escala 0.81 |
| Mesa de lavandería, despensa | Lavandería | 7150,9150 → 8200,9740; 7150,6900 → 7600,9000 | – | caja |
| Par de camastros | Terraza | centro 2900,-3700 | – | `lounger`, rot 90 |
| Auto | Cochera | centro -3350,7900, z -100 | norte | `car`, rot 90 |

## Presentación
- Sol 2026-04-15 16:00 hora local, sombras activadas en las escenas exteriores.
- Escenas: Exterior - Terraza de la alberca (ojo 26000,-27000,6500 → 6000,0,1500), Exterior - Suroeste (-15000,-21000,4200 → 5000,1000,1800), Exterior - Lado de cochera y acceso (-16000,26000,9000 → 3000,6000,1200), Aérea (32000,-30000,30000 → 4000,1500,0), Planta (proyección paralela superior, centro 5300,1500, altura 27500, corte de sección z 1200).
- Cadenas de cotas: cochera 6400 + huella 16000 al norte; malla 7000 / 2500 / 3000 / 3500; lado este 10000 y 4500 / 1200 / 4300; alberca 9000.

## Verificaciones
- Huella bruta de 160 m²; los espacios de arriba más los muros la explican.
- Recámara 2: 12.2 m², lado más corto 2.9 m (mínimo 11 m² / 2.8 m): aprobado. Holguras laterales de cama 1009 (sur) y 709 (lado del ropero): aprobado.
- El pasillo de cocina entre la cubierta de la isla (y 8250) y la cubierta lineal (y 9100) es de 850, por debajo del mínimo de 1000: desviación conocida; corregir moviendo la isla a y 7150 → 8050 la próxima vez.
- Los giros de puerta están libres de mobiliario en la planta.
