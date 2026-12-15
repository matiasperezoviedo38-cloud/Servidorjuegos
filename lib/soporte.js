// Hablar con el administrador y cambio de nombre pedido por el administrador.
function B() {
  return require("./base.js");
}
function SM() {
  return require("./semana.js");
}

const MAX_TEXTO = 300;
const MAX_MSG = 40;
const DIAS30 = 30 * 86400;

function limpio(t) {
  return String(t || "").replace(/\s+/g, " ").trim();
}

async function mensajes(llave) {
  const { redis } = B();
  const l = (await redis(["LRANGE", "sop:" + llave, "0", "-1"])) || [];
  return l.map((x) => JSON.parse(x));
}

async function agregar(llave, nombre, de, t) {
  const { redis } = B();
  const k = "sop:" + llave;
  const ahora = Date.now();
  await redis(["RPUSH", k, JSON.stringify({ de: de, t: t, ts: ahora })]);
  await redis(["LTRIM", k, String(-MAX_MSG), "-1"]);
  await redis(["EXPIRE", k, String(DIAS30)]);
  await redis(["ZADD", "sopidx", String(ahora), nombre]);
  if (de === "j") await redis(["SADD", "sopnuevo", nombre]);
}

function vista(lista) {
  return lista.map((m) => ({ de: m.de, t: m.t }));
}

// Acciones del jugador. yo = { nombre, llave }
async function jugador(q, yo) {
  const { redis, validarNombre, leerUsuario, llaveNombre, olvidarAuth, leerNotis } = B();
  if (q.accion === "soporte_leer") {
    return { ok: true, mensajes: vista(await mensajes(yo.llave)) };
  }
  if (q.accion === "soporte_enviar") {
    const t = limpio(q.texto);
    if (!t) return { ok: false, mensaje: "Escribe un mensaje primero." };
    if (t.length > MAX_TEXTO) return { ok: false, mensaje: "El mensaje es muy largo. Maximo " + MAX_TEXTO + " letras." };
    const rl = "sr:" + yo.llave;
    const n = await redis(["INCR", rl]);
    if (n === 1) await redis(["EXPIRE", rl, "600"]);
    if (n > 8) return { ok: false, mensaje: "Has enviado muchos mensajes. Espera unos minutos." };
    await agregar(yo.llave, yo.nombre, "j", t);
    return { ok: true, mensajes: vista(await mensajes(yo.llave)) };
  }
  if (q.accion === "cambiarnombre") {
    const u = await leerUsuario(yo.llave);
    if (!u || !u.renom) return { ok: false, mensaje: "No tienes un cambio de nombre pendiente." };
    const v = validarNombre(q.nuevo);
    if (v.error) return { ok: false, mensaje: v.error };
    if (v.llave === yo.llave) return { ok: false, mensaje: "Elige un nombre distinto al actual." };
    if (await redis(["GET", "en:" + yo.llave])) return { ok: false, mensaje: "Sal de tu sala primero y vuelve a intentarlo." };
    if (await redis(["GET", "ban:" + v.llave])) return { ok: false, mensaje: "Ese nombre no esta permitido. Elige otro." };
    const viejo = yo.nombre;
    const nuevoU = Object.assign({}, u, { nombre: v.nombre });
    delete nuevoU.renom;
    const ok = await redis(["SET", "u:" + v.llave, JSON.stringify(nuevoU), "NX"]);
    if (ok !== "OK") return { ok: false, mensaje: "Ese nombre ya esta en uso. Elige otro." };
    for (const z of ["ranking", "rs:" + SM().semanaId(), "act", "sopidx"]) {
      const s = await redis(["ZSCORE", z, viejo]);
      if (s !== null && s !== undefined) {
        await redis(["ZREM", z, viejo]);
        await redis(["ZADD", z, String(s), v.nombre]);
      }
    }
    if (await redis(["SREM", "sopnuevo", viejo])) await redis(["SADD", "sopnuevo", v.nombre]);
    const amigos = (await redis(["SMEMBERS", "am:" + yo.llave])) || [];
    for (const f of amigos) {
      const fl = llaveNombre(f);
      await redis(["SREM", "am:" + fl, viejo]);
      await redis(["SADD", "am:" + fl, v.nombre]);
      await redis(["SADD", "am:" + v.llave, f]);
    }
    await redis(["DEL", "am:" + yo.llave]);
    const notis = (await leerNotis(yo.llave)).filter((x) => x.tipo !== "renombrar");
    if (notis.length) await redis(["SET", "no:" + v.llave, JSON.stringify(notis), "EX", String(7 * 86400)]);
    const conv = await mensajes(yo.llave);
    for (const m of conv) await redis(["RPUSH", "sop:" + v.llave, JSON.stringify(m)]);
    await redis(["DEL", "sop:" + yo.llave]);
    await redis(["DEL", "no:" + yo.llave]);
    await redis(["DEL", "u:" + yo.llave]);
    await redis(["SET", "ban:" + yo.llave, "nombre no permitido"]);
    olvidarAuth(yo.llave);
    await redis(["RPUSH", "admlog", JSON.stringify({ ts: Date.now(), a: "nombre", d: viejo + " ahora es " + v.nombre })]);
    await redis(["LTRIM", "admlog", "-200", "-1"]);
    return { ok: true, nombre: v.nombre, mensaje: "Listo. Tu nombre ahora es " + v.nombre + "." };
  }
  return null;
}

// Acciones del administrador (la clave ya fue revisada). u = usuario ya leido, llave = su llave.
async function admin(a, q, u, llave) {
  const { redis, empujarNoti, guardarUsuario } = B();
  if (a === "adm_soporte") {
    const nombres = (await redis(["ZREVRANGE", "sopidx", "0", "29"])) || [];
    const nuevos = (await redis(["SMEMBERS", "sopnuevo"])) || [];
    return { ok: true, lista: nombres.map((n) => ({ n: n, nuevo: nuevos.includes(n) })) };
  }
  if (a === "adm_soporte_ver") {
    await redis(["SREM", "sopnuevo", u.nombre]);
    return { ok: true, nombre: u.nombre, mensajes: vista(await mensajes(llave)).reverse() };
  }
  if (a === "adm_soporte_resp") {
    const rapidas = { "1": "\uD83D\uDC4D", "2": "\uD83D\uDC4E" };
    const t = rapidas[String(q.rapida || "")] || limpio(q.texto).slice(0, MAX_TEXTO);
    if (!t) return { ok: false, mensaje: "Escribe la respuesta." };
    await agregar(llave, u.nombre, "a", t);
    await empujarNoti(llave, { tipo: "soporte", texto: "El administrador te respondio: " + t });
    return { ok: true, mensaje: "Respuesta enviada a " + u.nombre + "." };
  }
  if (a === "adm_pedirnombre") {
    u.renom = Date.now();
    await guardarUsuario(llave, u);
    await empujarNoti(llave, { tipo: "renombrar", texto: "El administrador dice que tu nombre no esta permitido. Debes elegir un nombre nuevo." });
    await redis(["RPUSH", "admlog", JSON.stringify({ ts: Date.now(), a: "pedir nombre", d: u.nombre })]);
    await redis(["LTRIM", "admlog", "-200", "-1"]);
    return { ok: true, mensaje: "Le pediste a " + u.nombre + " que cambie su nombre." };
  }
  return { ok: false, mensaje: "Accion desconocida." };
}

module.exports = { jugador, admin };
