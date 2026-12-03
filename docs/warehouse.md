# 3D Warehouse: búsqueda, descarga y revisión

## 1. Preselección (sin inicio de sesión)

```
python tools/wh_search.py sofa="modern sectional sofa" wc="wall hung toilet" --out shortlist.json
```

Elige por artículo: el objeto correcto según el título, ≤ 1.5 MB, muchas descargas. Tener varios candidatos por artículo importante es barato; la revisión se hace en el paso 4.

## 2. Las descargas requieren el inicio de sesión del usuario

`/entities/{id}/binaries/s21?download=true` responde 401 si el navegador no tiene sesión iniciada.

- Usa Claude in Chrome (el Chrome real del usuario). El inicio de sesión con Google se rechaza dentro de Firefox automatizado.
- Pide al usuario que inicie sesión en 3D Warehouse dentro del grupo de pestañas de Claude, y luego confírmalo con una descarga de prueba que devuelva 200 y `application/vnd.sketchup.skp`.
- La cuenta está limitada a 100 descargas binarias por día. Al pasar de ese límite, cada descarga responde 403 `RATE_LIMIT_REACHED` con el tiempo de espera en horas (se alcanzó el 2026-09-30 con 81 archivos; las descargas de prueba y las del día anterior cuentan). Mantén un paquete dentro de la cuota restante: reduce los candidatos por clave en lugar de dejar claves enteras sin archivo.
- Chrome permite solo una descarga iniciada por script por página, hasta que el usuario permita las "descargas automáticas" para 3dwarehouse.sketchup.com (concedido el 2026-09-29). Empaca todo en un solo paquete de todos modos.

## 3. Descarga del paquete

Ejecuta en una pestaña de 3dwarehouse.sketchup.com con `javascript_tool`, llenando `picks` con `clave: id`:

```js
const picks = { sofa: '490383705f78d366bf67ac39195100ff' };
const parts = [], index = []; let off = 0;
for (const [k, id] of Object.entries(picks)) {
  const r = await fetch(`/warehouse/v1.0/entities/${id}/binaries/s21?download=true`, {credentials: 'include'});
  if (!r.ok) { index.push({k, err: r.status}); continue; }
  const buf = await r.arrayBuffer();
  index.push({k, off, len: buf.byteLength}); parts.push(buf); off += buf.byteLength;
}
const head = new TextEncoder().encode(JSON.stringify(index));
const len = new Uint8Array(4); new DataView(len.buffer).setUint32(0, head.length, true);
const a = document.createElement('a');
a.href = URL.createObjectURL(new Blob([len, head, ...parts])); a.download = 'wh_bundle.bin';
document.body.appendChild(a); a.click(); a.remove();
index
```

Si no aparece ningún archivo en `D:\Downloads`, Chrome lo bloqueó: pide al usuario que permita las descargas del sitio (icono de la barra de direcciones). Luego ejecuta:

```
python tools/wh_unpack.py D:/Downloads/wh_bundle.bin projects/<slug>/components
```

## 4. Revisión en SketchUp

Para cada archivo: ejecuta `HM.load_component(path)`, luego reporta los límites en mm, el número de caras (incluidas las anidadas) y `definition.save_thumbnail`. Combina las miniaturas en una sola hoja de contactos y revísala. Rechaza un archivo cuando:

- incluya objetos extra (personas, piezas adicionales, escenas completas)
- no esté a escala real y no se pueda corregir con una sola escala uniforme
- sea un recorte 2D plano cuando se necesita un objeto 3D
- tenga cientos de hojas con textura alfa (ver docs/gotchas.md)

## 5. Registro

`components/sources.md` recibe una fila por cada archivo conservado: clave, título, URL de 3D Warehouse, KB, tamaño en mm, nota de orientación (qué lado es el frente) y cualquier escala o espejo aplicado. Borra de `components/` los archivos rechazados.
