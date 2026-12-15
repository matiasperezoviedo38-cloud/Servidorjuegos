const { claveBuena, poner } = require("./clave.js");
// Panel de administracion. Todas las acciones empiezan con "adm_" y piden la clave del administrador.
function B() {
  return require("./base.js");
}
function SM() {
  return require("./semana.js");
}
function SO() {
  return require("./soporte.js");
}

function dia() {
  return new Date(Date.now() - 4 * 3600 * 1000).toISOString().slice(0, 10);
}

// Estadisticas del dia (peleas, registros nuevos).
async function est(campo) {
  const { redis } = B();
  const k = "est:" + dia();
  await redis(["HINCRBY", k, campo, "1"]);
  await redis(["EXPIRE", k, String(40 * 86400)]);
}

async function claveValida(clave) {
  const { redis, hashToken, crypto } = B();
  const fallos = parseInt((await redis(["GET", "adm:f"])) || "0", 10);
  if (fallos >= 8) return false;
  const guardada = await redis(["GET", "config:adminhash"]);
  const dada = String(clave || "");
  let bien = false;
  if (guardada) {
    bien = hashToken(dada) === guardada;
  } else {
    const env = process.env.ADMIN_CLAVE || "";
    const a = crypto.createHash("sha256").update(dada).digest();
    const b = crypto.createHash("sha256").update(env).digest();
    bien = env.length > 0 && crypto.timingSafeEqual(a, b);
  }
  if (!bien) {
    await redis(["INCR", "adm:f"]);
    await redis(["EXPIRE", "adm:f", "600"]);
  }
  return bien;
}

async function anotar(accion, detalle) {
  const { redis } = B();
  await redis(["RPUSH", "admlog", JSON.stringify({ ts: Date.now(), a: accion, d: detalle })]);
  await redis(["LTRIM", "admlog", "-200", "-1"]);
}

async function admin(q) {
  const b = B();
  const { redis, leer, leerUsuario, guardarUsuario, llaveNombre, GUANTES, TRAJES, empujarNoti } = b;
  if (!(await claveValida(q.clave))) {
    const f = parseInt((await redis(["GET", "adm:f"])) || "0", 10);
    return { ok: false, mensaje: f >= 8 ? "Demasiados intentos. Espera 10 minutos." : "Clave incorrecta." };
  }
  await redis(["DEL", "adm:f"]);
  const a = q.accion;
  const nombre = String(q.nombre || "").trim();
  const llave = llaveNombre(nombre);
  const necesitaUsuario = ["adm_usuario", "adm_monedas", "adm_victorias", "adm_objeto", "adm_advertir", "adm_expulsar", "adm_perdonar", "adm_ponerclave", "adm_borrarcuenta", "adm_soporte_ver", "adm_soporte_resp", "adm_pedirnombre"];
  let u = null;
  if (necesitaUsuario.includes(a)) {
    u = llave ? await leerUsuario(llave) : null;
    if (!u) return { ok: false, mensaje: "No existe ese usuario." };
  }

  if (a === "adm_entrar") return { ok: true, mensaje: "Bienvenido, administrador." };

  if (a === "adm_resumen") {
    const ahora = Date.now();
    const registrados = await redis(["ZCARD", "ranking"]);
    const conectados = await redis(["ZCOUNT", "act", String(ahora - 150000), "+inf"]);
    const activosHoy = await redis(["ZCOUNT", "act", String(ahora - 86400000), "+inf"]);
    const plano = (await redis(["HGETALL", "est:" + dia()])) || [];
    const h = {};
    for (let i = 0; i < plano.length; i += 2) h[plano[i]] = plano[i + 1];
    const expulsados = await redis(["SCARD", "expulsados"]);
    const pausado = (await redis(["GET", "config:pausa"])) === "1";
    const sopnuevos = await redis(["SCARD", "sopnuevo"]);
    return {
      sopnuevos,
      ok: true, registrados, conectados, activosHoy, peleasHoy: parseInt(h.peleas || "0", 10),
      nuevosHoy: parseInt(h.nuevos || "0", 10), expulsados, pausado, limite: await b.limiteJugadores(),
    };
  }

  if (a === "adm_usuarios") {
    const todos = (await redis(["ZRANGE", "ranking", "0", "-1"])) || [];
    const buscar = llaveNombre(q.buscar || "");
    const filtrados = buscar ? todos.filter((n) => llaveNombre(n).includes(buscar)) : todos;
    const pag = Math.max(0, parseInt(q.pagina || "0", 10) || 0);
    const trozo = filtrados.slice(pag * 15, pag * 15 + 15);
    const ahora = Date.now();
    const lista = [];
    for (const n of trozo) {
      const t = await redis(["ZSCORE", "act", n]);
      const ban = await redis(["GET", "ban:" + llaveNombre(n)]);
      lista.push({ n: n, en: !!t && ahora - parseFloat(t) < 150000, ban: !!ban });
    }
    return { ok: true, total: filtrados.length, pagina: pag, usuarios: lista };
  }

  if (a === "adm_usuario") {
    const t = await redis(["ZSCORE", "act", u.nombre]);
    const ban = await redis(["GET", "ban:" + llave]);
    const vic = await redis(["ZSCORE", "ranking", u.nombre]);
    return {
      ok: true, nombre: u.nombre, monedas: u.monedas, victorias: parseInt(vic || "0", 10),
      guantes: u.guantes.map((i) => (GUANTES[i] ? GUANTES[i].n : "?")),
      trajes: u.trajes.map((i) => (TRAJES[i] ? TRAJES[i].n : "?")),
      conectado: !!t && Date.now() - parseFloat(t) < 150000,
      visto: t ? Math.floor((Date.now() - parseFloat(t)) / 60000) : -1,
      expulsado: !!ban, motivo: ban && ban !== "1" ? ban : "", tieneClave: !!u.ch,
    };
  }

  if (a === "adm_monedas") {
    const n = parseInt(q.cantidad, 10);
    if (isNaN(n) || Math.abs(n) > 1000000) return { ok: false, mensaje: "Cantidad no valida." };
    u.monedas = q.modo === "fijar" ? Math.max(0, n) : Math.max(0, u.monedas + n);
    await guardarUsuario(llave, u);
    await anotar("monedas", u.nombre + " " + (q.modo === "fijar" ? "fijadas en " : "cambio ") + n + ", ahora " + u.monedas);
    return { ok: true, mensaje: u.nombre + " ahora tiene " + u.monedas + " monedas." };
  }

  if (a === "adm_victorias") {
    await redis(["ZADD", "ranking", "0", u.nombre]);
    await redis(["ZREM", "rs:" + SM().semanaId(), u.nombre]);
    await anotar("victorias", "borradas las de " + u.nombre);
    return { ok: true, mensaje: "Victorias de " + u.nombre + " borradas." };
  }

  if (a === "adm_objeto") {
    const lista = q.tipo === "g" ? GUANTES : q.tipo === "t" ? TRAJES : null;
    const id = parseInt(q.id, 10);
    if (!lista || isNaN(id) || id < 0 || id >= lista.length) return { ok: false, mensaje: "Ese objeto no existe." };
    const mios = q.tipo === "g" ? u.guantes : u.trajes;
    if (q.modo === "quitar") {
      if (id === 0) return { ok: false, mensaje: "No se puede quitar el objeto inicial." };
      const i = mios.indexOf(id);
      if (i >= 0) mios.splice(i, 1);
      if (q.tipo === "g" && u.eqG === id) u.eqG = 0;
      if (q.tipo === "t" && u.eqT === id) u.eqT = 0;
    } else if (!mios.includes(id)) {
      mios.push(id);
    }
    await guardarUsuario(llave, u);
    await anotar("objeto", (q.modo === "quitar" ? "quitado " : "dado ") + lista[id].n + " a " + u.nombre);
    return { ok: true, mensaje: (q.modo === "quitar" ? "Quitaste " : "Diste ") + lista[id].n + (q.modo === "quitar" ? " a " : " a ") + u.nombre + "." };
  }

  if (a === "adm_advertir") {
    const texto = String(q.texto || "").trim().slice(0, 200);
    if (!texto) return { ok: false, mensaje: "Escribe el motivo de la advertencia." };
    const hasta = Date.now() + 24 * 3600 * 1000;
    await empujarNoti(llave, { tipo: "advertencia", texto: "Advertencia del administrador: " + texto + ". Tienes 24 horas para corregirlo o seras expulsado." });
    await redis(["RPUSH", "advlog", JSON.stringify({ n: u.nombre, t: texto, hasta: hasta })]);
    await redis(["LTRIM", "advlog", "-50", "-1"]);
    await anotar("advertencia", u.nombre + ": " + texto);
    return { ok: true, mensaje: "Advertencia enviada a " + u.nombre + ". Tiene 24 horas." };
  }

  if (a === "adm_advertencias") {
    const l = ((await redis(["LRANGE", "advlog", "0", "-1"])) || []).map((x) => JSON.parse(x)).reverse();
    return { ok: true, lista: l.map((x) => ({ n: x.n, t: x.t, vencida: Date.now() > x.hasta, horas: Math.max(0, Math.ceil((x.hasta - Date.now()) / 3600000)) })) };
  }

  if (a === "adm_expulsar") {
    const motivo = String(q.motivo || "").trim().slice(0, 100) || "1";
    await redis(["SET", "ban:" + llave, motivo]);
    await redis(["SADD", "expulsados", u.nombre]);
    await redis(["ZREM", "ranking", u.nombre]);
    await redis(["ZREM", "rs:" + SM().semanaId(), u.nombre]);
    await redis(["DEL", "en:" + llave]);
    b.olvidarAuth(llave);
    await anotar("expulsion", u.nombre + (motivo !== "1" ? ": " + motivo : ""));
    return { ok: true, mensaje: u.nombre + " fue expulsado. Pierde el acceso en menos de un minuto." };
  }

  if (a === "adm_ponerclave") {
    if (!claveBuena(q.clavenueva)) return { ok: false, mensaje: "La contrasena debe tener entre 6 y 40 caracteres." };
    poner(u, q.clavenueva);
    await guardarUsuario(llave, u);
    await redis(["DEL", "lf:" + llave]);
    await anotar("clave", "contrasena nueva para " + u.nombre);
    return { ok: true, mensaje: "Le pusiste una contrasena nueva a " + u.nombre + "." };
  }

  if (a === "adm_borrarcuenta") {
    for (const k of ["u:", "en:", "no:", "am:", "ban:"]) await redis(["DEL", k + llave]);
    await redis(["SREM", "expulsados", u.nombre]);
    for (const z of ["ranking", "rs:" + SM().semanaId(), "act"]) await redis(["ZREM", z, u.nombre]);
    b.olvidarAuth(llave);
    await anotar("borrado", "cuenta de " + u.nombre);
    return { ok: true, mensaje: "La cuenta de " + u.nombre + " fue borrada para siempre." };
  }

  if (a === "adm_perdonar") {
    await redis(["DEL", "ban:" + llave]);
    await redis(["SREM", "expulsados", u.nombre]);
    await redis(["ZADD", "ranking", "NX", "0", u.nombre]);
    await anotar("perdon", u.nombre);
    return { ok: true, mensaje: u.nombre + " fue perdonado y puede volver a entrar." };
  }

  if (a === "adm_expulsados") {
    return { ok: true, lista: (await redis(["SMEMBERS", "expulsados"])) || [] };
  }

  if (a === "adm_salas") {
    const claves = [];
    let cur = "0";
    for (let i = 0; i < 15; i++) {
      const r = await redis(["SCAN", cur, "MATCH", "s:*", "COUNT", "100"]);
      cur = String(r[0]);
      for (const k of r[1]) claves.push(k);
      if (cur === "0") break;
    }
    const salas = [];
    for (const k of claves.slice(0, 40)) {
      const s = await leer(k);
      if (s) salas.push({ codigo: s.codigo, estado: s.estado, jugadores: s.jugadores, bot: !!s.bot });
    }
    return { ok: true, salas: salas };
  }

  if (a === "adm_borrarsala") {
    const cod = String(q.codigo || "").replace(/\D/g, "");
    const s = await leer("s:" + cod);
    if (!s) return { ok: false, mensaje: "No existe esa sala." };
    for (const j of s.jugadores) await redis(["DEL", "en:" + llaveNombre(j)]);
    await redis(["DEL", "s:" + cod]);
    await redis(["DEL", "ob:" + cod]);
    await redis(["DEL", "cs:" + cod]);
    await redis(["SREM", "pub", cod]);
    await anotar("sala borrada", cod);
    return { ok: true, mensaje: "Sala " + cod + " borrada." };
  }

  if (a === "adm_vaciarchat") {
    await redis(["DEL", "cm"]);
    await anotar("chat", "chat mundial vaciado");
    return { ok: true, mensaje: "Chat mundial vaciado." };
  }

  if (a === "adm_pausa") {
    const pausar = q.valor === "1";
    await redis(["SET", "config:pausa", pausar ? "1" : "0"]);
    await anotar("servidor", pausar ? "pausado" : "reanudado");
    return { ok: true, mensaje: pausar ? "Servidor pausado. En unos segundos nadie podra jugar." : "Servidor reanudado." };
  }

  if (a === "adm_premios") {
    const p = [q.p1, q.p2, q.p3].map((x) => parseInt(x, 10));
    if (p.some((x) => isNaN(x) || x < 0 || x > 100000) || !(p[0] >= p[1] && p[1] >= p[2])) {
      return { ok: false, mensaje: "Los premios deben ser numeros y de mayor a menor." };
    }
    await redis(["SET", "config:premios", JSON.stringify(p)]);
    await anotar("premios", p.join(", "));
    return { ok: true, mensaje: "Premios del top: " + p.join(", ") + " monedas." };
  }

  if (a === "adm_cerrarsemana") {
    const quedo = await SM().cerrarSemana();
    await anotar("semana", "cerrada a mano");
    return { ok: true, mensaje: quedo };
  }

  if (a === "adm_limite") {
    const n = parseInt(q.valor, 10);
    if (isNaN(n) || n < 5 || n > 10000) return { ok: false, mensaje: "El limite debe ser un numero entre 5 y 10000." };
    await redis(["SET", "config:limite", String(n)]);
    b.olvidarLimite();
    await anotar("limite", "jugadores conectados maximo " + n);
    return { ok: true, mensaje: "Limite de jugadores conectados: " + n + "." };
  }

  if (a === "adm_cambiarclave") {
    const nueva = String(q.nueva || "");
    if (nueva.length < 8) return { ok: false, mensaje: "La clave nueva debe tener al menos 8 caracteres." };
    await redis(["SET", "config:adminhash", b.hashToken(nueva)]);
    await anotar("clave", "cambiada");
    return { ok: true, mensaje: "Clave cambiada. Guardala bien." };
  }

  if (a === "adm_registro") {
    const l = ((await redis(["LRANGE", "admlog", "0", "-1"])) || []).map((x) => JSON.parse(x)).reverse().slice(0, 40);
    return { ok: true, lista: l.map((x) => ({ cuando: new Date(x.ts - 4 * 3600 * 1000).toISOString().slice(0, 16).replace("T", " "), a: x.a, d: x.d })) };
  }

  if (a === "adm_soporte" || a.indexOf("adm_soporte_") === 0 || a === "adm_pedirnombre") {
    return SO().admin(a, q, u, llave);
  }

  return { ok: false, mensaje: "Accion desconocida." };
}

module.exports = { admin, claveValida, est };
