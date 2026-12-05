// Genera la versión .br (Brotli, calidad máxima) de cada archivo comprimible de
// la web compilada. Nginx la entrega tal cual con brotli_static a los
// navegadores que la aceptan (todos los actuales) y gzip al resto.
//
// Brotli deja los .wasm ~22 % más livianos que gzip -9 (unos 640 KB menos en la
// primera visita). Se comprime en este PC y no en la VPS (1 CPU) porque la
// calidad máxima es lenta.
//
// Uso (lo llama desplegar.ps1):  node deploy/precomprimir_brotli.mjs app/build/web
import { brotliCompress, constants } from 'node:zlib';
import { promisify } from 'node:util';
import { readdir, readFile, writeFile, stat } from 'node:fs/promises';
import { join, extname } from 'node:path';

const comprimir = promisify(brotliCompress);
const raiz = process.argv[2];
if (!raiz) {
  console.error('Falta la carpeta de la web compilada.');
  process.exit(1);
}
// Los mismos tipos que precomprime gzip en desplegar.ps1 (las imágenes ya vienen comprimidas).
const extensiones = new Set(['.wasm', '.js', '.mjs', '.json', '.html', '.otf', '.ttf', '.bin', '.xml', '.txt', '.svg']);

async function* archivos(dir) {
  for (const e of await readdir(dir, { withFileTypes: true })) {
    const ruta = join(dir, e.name);
    if (e.isDirectory()) yield* archivos(ruta);
    else if (extensiones.has(extname(e.name)) || e.name === 'NOTICES') yield ruta;
  }
}

const inicio = Date.now();
const tareas = [];
let original = 0;
let final = 0;
for await (const ruta of archivos(raiz)) {
  tareas.push((async () => {
    const datos = await readFile(ruta);
    if (datos.length < 512) return; // no vale la pena
    const br = await comprimir(datos, {
      params: {
        [constants.BROTLI_PARAM_QUALITY]: 11,
        [constants.BROTLI_PARAM_SIZE_HINT]: datos.length,
      },
    });
    await writeFile(ruta + '.br', br);
    original += datos.length;
    final += br.length;
  })());
}
// zlib comprime en el pool de hilos de Node: los archivos se procesan en paralelo.
await Promise.all(tareas);
const mb = (n) => (n / 1048576).toFixed(1);
console.log(`Brotli: ${tareas.length} archivos, ${mb(original)} MB -> ${mb(final)} MB en ${((Date.now() - inicio) / 1000).toFixed(0)} s`);
await stat(raiz);
