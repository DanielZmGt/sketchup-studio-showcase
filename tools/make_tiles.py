"""Genera los mosaicos de los materiales "Tm" de la fase R3m de un proyecto a partir de bases CC0.

  python -I tools/make_tiles.py <base_dir> <out_dir> [--fetch-only]

Baja cada base a su propia carpeta vacía <base_dir>/<id>/ y escribe en <out_dir>, por material:
  <clave>_sk.jpg     1024 px de lado mayor, JPEG 85, para SketchUp
  <clave>.jpg        2 px/mm, máximo 4096, para Blender
  <clave>_rough.jpg  pieza = rugosidad del cuadro, junta = 0.9
  <clave>_bump.jpg   pieza blanca, junta negra

Las descargas son datos no confiables: se valida que sean imágenes, del zip solo sale el *_Color.jpg
y nada se ejecuta. --fetch-only permite mirar las bases antes de generar.
El cuadro y sus motivos están en spec.md, "Materiales R3m".
"""
import io
import json
import os
import random
import sys
import urllib.parse
import urllib.request
import zipfile

from PIL import Image, ImageChops, ImageStat

UA = {"User-Agent": "sketchup-studio-tiles/1.0"}
MAX_BYTES = 200 * 1024 * 1024
PX_MM = 2.0
MAX_PX = 4096
SK_PX = 1024
JOINT_ROUGH = 0.9
JOINT_DARK = 0.55
TONE = 0.04

# (id, fuente)
BASES = {
    "oak_veneer_01": "polyhaven",
    "walnut_veneer": "polyhaven",
    "rectangular_paving": "polyhaven",
    "Marble018": "ambientcg",
    "Marble012": "ambientcg",
    "Rock030": "ambientcg",
    "Travertine009": "ambientcg",
}

# Giro de la base, en grados, para que la veta corra a lo largo de U (o de V en la chapa de nogal).
# Revisado en miniatura el 2026-11-02: el encino trae la veta vertical y debe correr en U; el nogal ya
# la trae vertical (V); el travertino trae sus bandas horizontales, a lo largo de la pieza.
TURN = {"oak_veneer_01": 90}

# base_mm: tamaño real de la base. tile: mosaico U x V. mod: pieza U x V (None = sin despiece, la base
# entera es el mosaico). stagger: corrimiento de cada fila. joint: junta en mm.
# contrast: el del cuadro; 1.0 donde el cuadro no da número (todo mosaico se entinta al respaldo; "directa"
# solo quiere decir sin recortar piezas, como en "directa y entintada" del adoquín).
MATS = [
    dict(name="Tm Duela encino", base="oak_veneer_01", base_mm=(1830, 1830), tile=(1800, 720), mod=(1800, 180),
         stagger=450, joint=1.5, rgb=(196, 160, 112), rough=0.40, contrast=1.0),
    dict(name="Tm Encino chapa", base="oak_veneer_01", base_mm=(1830, 1830), tile=(1830, 1830), mod=None,
         stagger=0, joint=0, rgb=(196, 160, 112), rough=0.45, contrast=1.0),
    dict(name="Tm Porcelanato piso", base="Marble018", base_mm=(2000, 2000), tile=(2400, 1200), mod=(1200, 600),
         stagger=0, joint=2, rgb=(222, 216, 204), rough=0.25, contrast=0.5),
    dict(name="Tm Azulejo humedo", base="Marble018", base_mm=(2000, 2000), tile=(1200, 1200), mod=(300, 600),
         stagger=0, joint=2, rgb=(176, 170, 160), rough=0.20, contrast=0.6),
    dict(name="Tm Basalto despiece", base="Rock030", base_mm=(2000, 2000), tile=(1200, 600), mod=(600, 300),
         stagger=300, joint=3, rgb=(84, 84, 86), rough=0.70, contrast=0.5),
    dict(name="Tm Travertino despiece", base="Travertine009", base_mm=(1200, 1200), tile=(2400, 1200), mod=(1200, 600),
         stagger=0, joint=3, rgb=(224, 214, 196), rough=0.55, contrast=1.0),
    dict(name="Tm Adoquin", base="rectangular_paving", base_mm=(2000, 2000), tile=(2000, 2000), mod=None,
         stagger=0, joint=0, rgb=(96, 96, 98), rough=0.80, contrast=1.0),
    dict(name="Tm Cuarzo cubierta", base="Marble012", base_mm=(1200, 1200), tile=(1200, 1200), mod=None,
         stagger=0, joint=0, rgb=(238, 238, 234), rough=0.15, contrast=0.3),
    dict(name="Tm Chapa nogal", base="walnut_veneer", base_mm=(1800, 1800), tile=(1800, 1800), mod=None,
         stagger=0, joint=0, rgb=(95, 62, 40), rough=0.45, contrast=1.0),
]


def get(url):
    if not url.startswith("https://"):
        raise ValueError("solo https: " + url)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
        data = r.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("demasiado grande: " + url)
    return data


def save_image(data, path):
    Image.open(io.BytesIO(data)).verify()   # falla si no es una imagen
    with open(path, "wb") as f:
        f.write(data)


def fetch_polyhaven(aid, folder):
    files = json.loads(get("https://api.polyhaven.com/files/" + aid))
    url = files["Diffuse"]["2k"]["jpg"]["url"]
    save_image(get(url), os.path.join(folder, "color.jpg"))
    return url, "CC0 (Poly Haven)"


def fetch_ambientcg(aid, folder):
    url = "https://ambientcg.com/get?" + urllib.parse.urlencode({"file": aid + "_2K-JPG.zip"})
    with zipfile.ZipFile(io.BytesIO(get(url))) as z:
        names = [n for n in z.namelist() if os.path.basename(n).lower().endswith("_color.jpg")]
        if len(names) != 1:
            raise ValueError("%s: esperaba un *_Color.jpg, hay %r" % (aid, names))
        if z.getinfo(names[0]).file_size > MAX_BYTES:
            raise ValueError(aid + ": color demasiado grande")
        save_image(z.read(names[0]), os.path.join(folder, "color.jpg"))
    return url, "CC0 (ambientCG)"


def fetch_all(base_dir):
    for aid, source in BASES.items():
        folder = os.path.join(base_dir, aid)
        if os.path.isfile(os.path.join(folder, "color.jpg")):
            continue
        os.makedirs(folder, exist_ok=True)
        url, lic = (fetch_polyhaven if source == "polyhaven" else fetch_ambientcg)(aid, folder)
        with open(os.path.join(folder, "source.json"), "w", encoding="utf-8") as f:
            json.dump({"id": aid, "url": url, "license": lic}, f)
        print("base", aid, "ok")


def load_base(base_dir, aid):
    img = Image.open(os.path.join(base_dir, aid, "color.jpg")).convert("RGB")
    turn = TURN.get(aid, 0)
    return img.rotate(turn, expand=True) if turn else img


def tinted(img, rgb, contrast):
    """Lleva el promedio de cada canal al respaldo y escala el dibujo por el contraste: la variación de
    tono de la madera o de la piedra se conserva, y el material empata con su color de respaldo."""
    bands = []
    for band, mean, c in zip(img.split(), ImageStat.Stat(img).mean, rgb):
        bands.append(band.point(lambda v, c=c, m=mean: max(0, min(255, round(c + contrast * (v - m))))))
    return Image.merge("RGB", bands)


def toned(img, factor):
    return img.point(lambda v: max(0, min(255, round(v * factor))))


def edge(i, step):
    return round(i * step)


def build(mat, base, ppm):
    """Devuelve (color, máscara de juntas): el mosaico en px, que repite sin costura."""
    tu, tv = mat["tile"]
    size = (round(tu * ppm), round(tv * ppm))
    if not mat["mod"]:
        return base.resize(size, Image.LANCZOS), Image.new("L", size, 0)
    mu, mv = mat["mod"]
    cols, rows = round(tu / mu), round(tv / mv)
    if abs(cols * mu - tu) > 0.01 or abs(rows * mv - tv) > 0.01:
        raise ValueError(mat["name"] + ": el módulo no divide al mosaico")
    # px de la base por mm: una pieza conserva su escala real
    sx, sy = base.width / mat["base_mm"][0], base.height / mat["base_mm"][1]
    pw, ph = round(mu * sx), round(mv * sy)
    if pw > base.width or ph > base.height:
        raise ValueError(mat["name"] + ": la pieza no cabe en la base")
    color = Image.new("RGB", size)
    mask = Image.new("L", size, 0)
    half_lo = int(mat["joint"] * ppm // 2)
    half_hi = max(round(mat["joint"] * ppm) - half_lo, 1)
    stepu, stepv = size[0] / cols, size[1] / rows
    for r in range(rows):
        y0, y1 = edge(r, stepv), edge(r + 1, stepv)
        row_c = Image.new("RGB", (size[0], y1 - y0))
        row_m = Image.new("L", row_c.size, 0)
        for c in range(cols):
            x0, x1 = edge(c, stepu), edge(c + 1, stepu)
            ox = random.randint(0, base.width - pw)
            oy = random.randint(0, base.height - ph)
            piece = base.crop((ox, oy, ox + pw, oy + ph)).resize((x1 - x0, y1 - y0), Image.LANCZOS)
            piece = toned(piece, 1 + random.uniform(-TONE, TONE))
            w, h = piece.size
            for box in ((0, 0, half_hi, h), (w - half_lo, 0, w, h), (0, 0, w, half_hi), (0, h - half_lo, w, h)):
                if box[2] > box[0] and box[3] > box[1]:
                    piece.paste(toned(piece.crop(box), JOINT_DARK), box)
                    row_m.paste(255, (x0 + box[0], box[1], x0 + box[2], box[3]))
            row_c.paste(piece, (x0, 0))
        shift = round((r * mat["stagger"] % tu) * ppm)
        # La imagen va de arriba abajo y V sube: la fila 0 es la de abajo del mosaico.
        color.paste(ImageChops.offset(row_c, shift, 0), (0, size[1] - y1))
        mask.paste(ImageChops.offset(row_m, shift, 0), (0, size[1] - y1))
    return color, mask


def make(mat, base_dir, out_dir):
    random.seed(18)
    key = mat["name"].lower().replace(" ", "_")
    base = tinted(load_base(base_dir, mat["base"]), mat["rgb"], mat["contrast"])
    ppm = min(PX_MM, MAX_PX / max(mat["tile"]))
    color, mask = build(mat, base, ppm)
    color.save(os.path.join(out_dir, key + ".jpg"), quality=90, optimize=True)
    k = SK_PX / max(color.size)
    color.resize((round(color.width * k), round(color.height * k)), Image.LANCZOS).save(
        os.path.join(out_dir, key + "_sk.jpg"), quality=85, optimize=True)
    piece, joint = round(mat["rough"] * 255), round(JOINT_ROUGH * 255)
    mask.point(lambda v: joint if v else piece).save(os.path.join(out_dir, key + "_rough.jpg"), quality=90)
    mask.point(lambda v: 0 if v else 255).save(os.path.join(out_dir, key + "_bump.jpg"), quality=90)
    print(key, color.size, "%.2f px/mm" % ppm)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 2:
        sys.exit(__doc__)
    base_dir, out_dir = args
    fetch_all(base_dir)
    if "--fetch-only" in sys.argv:
        return
    os.makedirs(out_dir, exist_ok=True)
    for mat in MATS:
        make(mat, base_dir, out_dir)


if __name__ == "__main__":
    main()
