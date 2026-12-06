// Tabla semanal, premios, misiones diarias y limite contra el mismo rival.
// base.js se pide dentro de las funciones para evitar que dos archivos se esperen entre si.
const PREMIOS = [100, 60, 30];
const MAX_VS_DIA = 3;
const MISIONES = [
  { id: "g", texto: "Gana 1 pelea contra un bot", meta: 1, premio: 2 },
  { id: "r", texto: "Gana 3 rounds", meta: 3, premio: 2 },
  { id: "c", texto: "Haz 2 golpes criticos", meta: 2, premio: 3 },
  { id: "b", texto: "Bloquea 5 golpes", meta: 5, premio: 3 },
];

function B() {
  return require("./base.js");
}

// Hora de Venezuela (UTC-4).
function ahoraVE() {
  return new Date(Date.now() - 4 * 3600 * 1000);
}

function dia() {
  return ahoraVE().toISOString().slice(0, 10);
}

// La semana empieza el lunes a las 12:00 am y termina el domingo a las 11:59 pm.
function semanaId() {
  const v = ahoraVE();
  const atras = (v.getUTCDay() + 6) % 7;
  return new Date(v.getTime() - atras * 86400000).toISOString().slice(0, 10);
}

function segundosParaReinicio() {
  const v = ahoraVE();
  const atras = (v.getUTCDay() + 6) % 7;
  const lunes = Date.UTC(v.getUTCFullYear(), v.getUTCMonth(), v.getUTCDate() - atras);
  return Math.max(0, Math.floor((lunes + 7 * 86400000 - v.getTime()) / 1000));
}

function esBot(sala, nombre) {
  return !!(sala.bot && sala.bot.nombre === nombre);
}

// Cuenta un avance de mision para una persona (no para bots).
async function contar(sala, nombre, campo) {
  if (esBot(sala, nombre)) return;
  const { redis, llaveNombre } = B();
  const clave = "mi:" + llaveNombre(nombre) + ":" + dia();
  await redis(["HINCRBY", clave, campo, "1"]);
  await redis(["EXPIRE", clave, "172800"]);
}

// Devuelve true si esta victoria cuenta (maximo 3 al dia contra el mismo rival) y la suma a la tabla.
async function victoria(ganador, perdedor) {
  const { redis, llaveNombre } = B();
  const clave = "vs:" + dia() + ":" + llaveNombre(ganador) + ":" + llaveNombre(perdedor);
  const n = await redis(["INCR", clave]);
  await redis(["EXPIRE", clave, "172800"]);
  if (n > MAX_VS_DIA) return false;
  await redis(["ZINCRBY", "ranking", "1", ganador]);
  const sem = "rs:" + semanaId();
  await redis(["ZINCRBY", sem, "1", ganador]);
  await redis(["EXPIRE", sem, String(40 * 86400)]);
  return true;
}

async function premiosVigentes() {
  const r = await B().redis(["GET", "config:premios"]);
  return r ? JSON.parse(r) : PREMIOS;
}

async function pagarSemana(id) {
  const { redis, llaveNombre, leerUsuario, guardarUsuario, empujarNoti } = B();
  const premios = await premiosVigentes();
  const lista = await redis(["ZREVRANGE", "rs:" + id, "0", "2", "WITHSCORES"]);
  for (let i = 0; i < lista.length; i += 2) {
    const pos = i / 2;
    const llave = llaveNombre(lista[i]);
    const u = await leerUsuario(llave);
    if (!u) continue;
    u.monedas += premios[pos];
    await guardarUsuario(llave, u);
    await empujarNoti(llave, {
      tipo: "aviso",
      texto: "Termino la semana. Quedaste en el puesto " + (pos + 1) + " con " + lista[i + 1] + " victorias. Ganas " + premios[pos] + " monedas.",
    });
  }
  return lista.length / 2;
}

async function cerrarSemana() {
  const id = semanaId();
  const n = await pagarSemana(id);
  await B().redis(["DEL", "rs:" + id]);
  return n === 0 ? "No habia ganadores esta semana. La tabla ya estaba vacia." : "Semana cerrada. Se pagaron los premios a " + n + " luchadores y la tabla quedo en cero.";
}

async function liquidar() {
  const { redis } = B();
  const actual = semanaId();
  const ultima = await redis(["GET", "sem:liq"]);
  if (ultima === actual) return;
  await redis(["SET", "sem:liq", actual]);
  if (!ultima) return;
  const marca = await redis(["SET", "semliq:" + ultima, "1", "EX", String(40 * 86400), "NX"]);
  if (marca !== "OK") return;
  await pagarSemana(ultima);
}

async function semana(q, yo) {
  const { redis, leerUsuario, guardarUsuario } = B();
  if (q.accion === "topsemana") {
    await liquidar();
    const lista = await redis(["ZREVRANGE", "rs:" + semanaId(), "0", "4", "WITHSCORES"]);
    const top = [];
    for (let i = 0; i < lista.length; i += 2) {
      top.push({ pos: i / 2 + 1, nombre: lista[i], victorias: parseInt(lista[i + 1], 10) });
    }
    return { ok: true, top: top, premios: await premiosVigentes(), faltan: segundosParaReinicio() };
  }
  if (q.accion === "misiones") {
    await liquidar();
    const clave = "mi:" + yo.llave + ":" + dia();
    const plano = (await redis(["HGETALL", clave])) || [];
    const h = {};
    for (let i = 0; i < plano.length; i += 2) h[plano[i]] = parseInt(plano[i + 1], 10) || 0;
    const avisos = [];
    const lista = [];
    for (const m of MISIONES) {
      const hecho = Math.min(h[m.id] || 0, m.meta);
      let cobrada = (h["p" + m.id] || 0) > 0;
      if (hecho >= m.meta && !cobrada) {
        const r = await redis(["HSETNX", clave, "p" + m.id, "1"]);
        if (r === 1) {
          const u = await leerUsuario(yo.llave);
          u.monedas += m.premio;
          await guardarUsuario(yo.llave, u);
          avisos.push("Completaste: " + m.texto + ". Ganas " + m.premio + " monedas.");
          cobrada = true;
        }
      }
      lista.push({ id: m.id, texto: m.texto, hecho: hecho, meta: m.meta, premio: m.premio, cobrada: cobrada });
    }
    return { ok: true, misiones: lista, avisos: avisos };
  }
  return null;
}

module.exports = { semana, contar, victoria, esBot, semanaId, cerrarSemana };
