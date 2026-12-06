const { redis, limpiar, PROHIBIDAS } = require("./base.js");
const { publicas } = require("./publicas.js");
const { semana } = require("./semana.js");

const MAX_TEXTO = 200;

function revisarTexto(entrada) {
  const t = String(entrada || "").replace(/\s+/g, " ").trim();
  if (!t) return { error: "Escribe un mensaje primero." };
  if (t.length > MAX_TEXTO) return { error: "El mensaje es muy largo. Maximo " + MAX_TEXTO + " letras." };
  const palabras = limpiar(t)
    .replace(/0/g, "o").replace(/1/g, "i").replace(/3/g, "e")
    .replace(/4/g, "a").replace(/5/g, "s").replace(/7/g, "t")
    .replace(/@/g, "a").replace(/\$/g, "s")
    .split(/[^a-z]+/);
  for (const p of palabras) {
    const raiz = p.replace(/s$/, "");
    for (const mala of PROHIBIDAS) {
      if (p === mala || raiz === mala) return { error: "Ese mensaje no esta permitido." };
    }
  }
  return { texto: t };
}

async function listar(clave) {
  const r = await redis(["LRANGE", clave, "0", "-1"]);
  return (r || []).map((x) => JSON.parse(x));
}

async function agregar(clave, nombre, texto, max, segundos) {
  const m = JSON.stringify({ n: nombre, t: texto, ts: Date.now() });
  await redis(["RPUSH", clave, m]);
  await redis(["LTRIM", clave, String(-max), "-1"]);
  await redis(["EXPIRE", clave, String(segundos)]);
}

async function enviar(yo, clave, entrada, max, segundos) {
  const v = revisarTexto(entrada);
  if (v.error) return { ok: false, mensaje: v.error };
  const libre = await redis(["SET", "rl:" + yo.llave, "1", "EX", "2", "NX"]);
  if (libre !== "OK") return { ok: false, mensaje: "Espera un momento entre mensajes." };
  await agregar(clave, yo.nombre, v.texto, max, segundos);
  return { ok: true, mensajes: await listar(clave) };
}

// Chat mundial. Devuelve un objeto de respuesta o null si la accion no es de chat.
async function chatMundo(q, yo) {
  if (q.accion === "chatmundo") {
    return { ok: true, mensajes: await listar("cm") };
  }
  if (q.accion === "enviarmundo") {
    return enviar(yo, "cm", q.texto, 40, 30 * 24 * 3600);
  }
  if (q.accion === "vaciarmundo") {
    const clave = process.env.ADMIN_CLAVE;
    if (!clave) return { ok: false, mensaje: "El administrador todavia no configuro su clave en el servidor." };
    if (String(q.clave || "") !== clave) return { ok: false, mensaje: "Clave incorrecta." };
    await redis(["DEL", "cm"]);
    return { ok: true, mensajes: [], mensaje: "Chat mundial vaciado." };
  }
  // Las acciones de salas publicas y observadores pasan por aqui para no tocar api/index.js.
  const r = await publicas(q, yo);
  if (r) return r;
  return semana(q, yo);
}

// Chat de una sala. Ya se comprobo que quien llama esta en la sala.
async function chatSala(q, yo, codigo) {
  if (q.accion === "chatsala") {
    return { ok: true, mensajes: await listar("cs:" + codigo) };
  }
  if (q.accion === "enviarsala") {
    return enviar(yo, "cs:" + codigo, q.texto, 30, 3600);
  }
  return null;
}

module.exports = { revisarTexto, chatMundo, chatSala };
