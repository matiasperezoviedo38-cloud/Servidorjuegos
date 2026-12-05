const { redis, leer, crearSalaLibre, marcarEnSala, guardarSala, vista } = require("./base.js");

const MAX_SALAS = 5;
const MAX_OBS = 10;
const VIDA_OBS_MS = 30 * 1000;

// Salas publicas que siguen vivas. Quita de la lista las que ya no existen o terminaron.
async function salasVivas() {
  const codigos = (await redis(["SMEMBERS", "pub"])) || [];
  const vivas = [];
  for (const c of codigos) {
    const s = await leer("s:" + c);
    if (!s || !s.publica || s.estado === "terminada") {
      await redis(["SREM", "pub", c]);
      continue;
    }
    vivas.push(s);
  }
  return vivas;
}

// Un observador cuenta mientras su plugin siga preguntando (cada pocos segundos).
async function contarObs(codigo) {
  await redis(["ZREMRANGEBYSCORE", "ob:" + codigo, "-inf", String(Date.now() - VIDA_OBS_MS)]);
  return parseInt(await redis(["ZCARD", "ob:" + codigo]), 10) || 0;
}

async function publicas(q, yo) {
  const fallo = (mensaje) => ({ ok: false, mensaje: mensaje });

  if (q.accion === "crearpublica") {
    if (await redis(["GET", "en:" + yo.llave])) {
      return fallo("Ya estas en una sala. Sal de ella antes de crear otra.");
    }
    const vivas = await salasVivas();
    if (vivas.length >= MAX_SALAS) {
      return fallo("Ya hay " + MAX_SALAS + " salas publicas. Unete a una o espera a que se libere alguna.");
    }
    const codigo = await crearSalaLibre(yo.nombre, [yo.nombre]);
    if (!codigo) return fallo("No pude crear la sala. Intenta otra vez.");
    const sala = await leer("s:" + codigo);
    sala.publica = true;
    await guardarSala(sala);
    await redis(["SADD", "pub", codigo]);
    await marcarEnSala(yo.llave, codigo);
    return { ok: true, codigo: codigo };
  }

  if (q.accion === "listapublicas") {
    const vivas = await salasVivas();
    const salas = [];
    for (const s of vivas) {
      const obs = s.estado === "jugando" ? await contarObs(s.codigo) : 0;
      salas.push({
        codigo: s.codigo,
        anfitrion: s.anfitrion,
        estado: s.estado,
        luchadores: s.jugadores.length,
        obs: obs,
      });
    }
    return { ok: true, salas: salas, max: MAX_OBS, limite: MAX_SALAS };
  }

  if (q.accion === "observar" || q.accion === "mirar" || q.accion === "dejardemirar") {
    const codigo = String(q.codigo || "").trim();
    const sala = codigo ? await leer("s:" + codigo) : null;
    if (q.accion === "dejardemirar") {
      if (codigo) await redis(["ZREM", "ob:" + codigo, yo.nombre]);
      return { ok: true };
    }
    if (!sala || !sala.publica) {
      return { ok: false, sinsala: true, mensaje: "Esa sala ya no existe." };
    }
    if (q.accion === "observar") {
      if (sala.jugadores.includes(yo.nombre)) return fallo("Ya eres luchador de esa sala.");
      if (sala.estado === "esperando") return fallo("Esa pelea todavia no empieza. Puedes unirte como luchador.");
      if (sala.estado !== "jugando") return fallo("Esa pelea ya termino.");
      if (await redis(["GET", "en:" + yo.llave])) {
        return fallo("Ya estas en una sala. Sal de ella antes de observar.");
      }
      const ya = await redis(["ZSCORE", "ob:" + codigo, yo.nombre]);
      if (ya === null || ya === undefined) {
        if ((await contarObs(codigo)) >= MAX_OBS) {
          return fallo("Esa sala ya tiene " + MAX_OBS + " observadores. Prueba con otra.");
        }
      }
    } else {
      const ya = await redis(["ZSCORE", "ob:" + codigo, yo.nombre]);
      if (ya === null || ya === undefined) return fallo("Ya no estas observando esa sala.");
    }
    await redis(["ZADD", "ob:" + codigo, String(Date.now()), yo.nombre]);
    await redis(["EXPIRE", "ob:" + codigo, "3600"]);
    return { ok: true, sala: vista(sala) };
  }

  return null;
}

module.exports = { publicas };
