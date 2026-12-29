const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");

const raiz = path.join(__dirname, "..");
const { indexes, fieldOverrides } = JSON.parse(
  fs.readFileSync(path.join(raiz, "firestore.indexes.json"), "utf8"));
const excluidos = fieldOverrides
  .filter((o) => o.collectionGroup === "solicitudes" && o.indexes.length === 0)
  .map((o) => o.fieldPath);
/** Excluir un mapa excluye también lo que tiene dentro. */
const excluido = (campo) => excluidos.some((e) => campo === e || campo.startsWith(`${e}.`));

function archivos(dir, ext) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    if (e.name === "node_modules") return [];
    const ruta = path.join(dir, e.name);
    if (e.isDirectory()) return archivos(ruta, ext);
    return e.name.endsWith(ext) && !e.name.endsWith(".test.js") ? [ruta] : [];
  });
}

test("ninguna consulta usa un campo de solicitudes sin índice", () => {
  const usados = new Set(indexes
    .filter((i) => i.collectionGroup === "solicitudes")
    .flatMap((i) => i.fields.map((f) => f.fieldPath)));
  for (const ruta of [...archivos(path.join(raiz, "lib"), ".dart"), ...archivos(__dirname, ".js")]) {
    const codigo = fs.readFileSync(ruta, "utf8");
    for (const m of codigo.matchAll(/(?:where|orderBy)\(\s*(?:\w+ \? )?['"]([^'"]+)['"](?:\s*:\s*['"]([^'"]+)['"])?/g)) {
      usados.add(m[1]);
      if (m[2]) usados.add(m[2]);
    }
  }
  assert.ok(excluidos.length > 0);
  assert.ok(usados.has("conductor.id") && usados.has("cliente.id"));
  assert.deepStrictEqual([...usados].filter(excluido), []);
});
