const crypto = require("crypto");

const SAL = process.env.SAL || "cambia-esta-sal-por-algo-largo-y-secreto";
const REDIS_URL = process.env.UPSTASH_REDIS_REST_URL;
const REDIS_TOKEN = process.env.UPSTASH_REDIS_REST_TOKEN;

const VIDA_ROUND = 50;
const ROUNDS_PARA_GANAR = 2;
const DURACION_PARTIDA_MS = 10 * 60 * 1000;
const TURNO_MAX_MS = 120 * 1000;
const ARMAS = [
  { n: "Puno", d: 2, p: 25 },
  { n: "Palo", d: 3, p: 20 },
  { n: "Patada", d: 4, p: 15 },
  { n: "Botella", d: 5, p: 12 },
  { n: "Mancuerna", d: 6, p: 10 },
  { n: "Bate", d: 8, p: 7 },
  { n: "Pistola", d: 9, p: 5 },
  { n: "Martillo", d: 10, p: 3 },
  { n: "Escopeta", d: 15, p: 2 },
  { n: "Canon", d: 20, p: 1 },
];
const PROHIBIDAS = [
  "verga", "puta", "puto", "mierda", "culo", "pene", "vagina", "sexo",
  "sexy", "porno", "porn", "xxx", "tetas", "nalgas", "pija", "follar",
  "pendejo", "gonorrea", "marico", "maricon", "cabron", "guevo", "cosita",
];

async function redis(comando) {
  if (!REDIS_URL || !REDIS_TOKEN) {
    throw new Error("Faltan las variables de la base de datos");
  }
  const r = await fetch(REDIS_URL, {
    method: "POST",
    headers: {
      Authorization: "Bearer " + REDIS_TOKEN,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(comando),
  });
  const datos = await r.json();
  if (datos.error) throw new Error(datos.error);
  return datos.result;
}

async function leer(clave) {
  const v = await redis(["GET", clave]);
  return v ? JSON.parse(v) : null;
}

async function guardar(clave, objeto, segundos) {
  await redis(["SET", clave, JSON.stringify(objeto), "EX", String(segundos)]);
}

async function marcarEnSala(llave, codigo) {
  await redis(["SET", "en:" + llave, String(codigo), "EX", "3600"]);
}

function limpiar(texto) {
  return String(texto || "")
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "");
}

function llaveNombre(nombre) {
  return limpiar(nombre).replace(/[^a-z0-9]/g, "");
}

function validarNombre(entrada) {
  const nombre = String(entrada || "").trim().replace(/\s+/g, " ");
  if (nombre.length < 3 || nombre.length > 20) {
    return { error: "El nombre debe tener entre 3 y 20 letras." };
  }
  if (!/^[\p{L}\p{N} _.-]+$/u.test(nombre)) {
    return { error: "El nombre solo puede tener letras, numeros y espacios." };
  }
  const disfrazado = limpiar(nombre)
    .replace(/0/g, "o").replace(/1/g, "i").replace(/3/g, "e")
    .replace(/4/g, "a").replace(/5/g, "s").replace(/7/g, "t")
    .replace(/@/g, "a").replace(/\$/g, "s")
    .replace(/[^a-z]/g, "");
  for (const mala of PROHIBIDAS) {
    if (disfrazado.includes(mala)) {
      return { error: "Ese nombre no esta permitido. Elige otro." };
    }
  }
  return { nombre: nombre, llave: llaveNombre(nombre) };
}

function hashToken(token) {
  return crypto.createHash("sha256").update(token + SAL).digest("hex");
}

async function autenticar(q) {
  const llave = llaveNombre(q.usuario);
  if (!llave || !q.token) return null;
  const u = await leer("u:" + llave);
  if (!u || u.hash !== hashToken(String(q.token))) return null;
  return { nombre: u.nombre, llave: llave };
}

function tirarArma() {
  let n = crypto.randomInt(100);
  for (const a of ARMAS) {
    if (n < a.p) return a;
    n -= a.p;
  }
  return ARMAS[0];
}

function otro(sala, nombre) {
  return sala.jugadores.find((j) => j !== nombre);
}

function evento(sala, texto) {
  sala.ne += 1;
  sala.eventos.push({ id: sala.ne, t: texto });
  if (sala.eventos.length > 12) sala.eventos.shift();
}

async function terminar(sala, ganador, motivo) {
  sala.estado = "terminada";
  sala.ganador = ganador;
  sala.motivo = motivo;
  if (ganador === "empate") {
    evento(sala, "La partida termino en empate. " + motivo);
  } else {
    evento(sala, "Gano " + ganador + ". " + motivo);
    await redis(["ZINCRBY", "ranking", "1", ganador]);
  }
  for (const j of sala.jugadores) {
    await redis(["DEL", "en:" + llaveNombre(j)]);
  }
}

async function revisarTiempos(sala) {
  if (sala.estado !== "jugando") return false;
  const ahora = Date.now();
  const [a, b] = sala.jugadores;
  if (ahora - sala.inicio > DURACION_PARTIDA_MS) {
    const ra = sala.rondas[a], rb = sala.rondas[b];
    const va = sala.vida[a], vb = sala.vida[b];
    let g = "empate";
    if (ra !== rb) g = ra > rb ? a : b;
    else if (va !== vb) g = va > vb ? a : b;
    await terminar(sala, g, "Se acabo el tiempo.");
    return true;
  }
  if (ahora - sala.ultimoMov > TURNO_MAX_MS) {
    await terminar(sala, otro(sala, sala.turno), sala.turno + " tardo demasiado en jugar.");
    return true;
  }
  return false;
}

function vista(sala) {
  const restante = sala.estado === "jugando"
    ? Math.max(0, Math.floor((DURACION_PARTIDA_MS - (Date.now() - sala.inicio)) / 1000))
    : 0;
  return {
    codigo: sala.codigo,
    anfitrion: sala.anfitrion,
    jugadores: sala.jugadores,
    estado: sala.estado,
    ronda: sala.ronda,
    vida: sala.vida,
    rondas: sala.rondas,
    turno: sala.turno,
    ganador: sala.ganador,
    motivo: sala.motivo,
    restante: restante,
    ne: sala.ne,
    eventos: sala.eventos,
  };
}

async function guardarSala(sala) {
  await guardar("s:" + sala.codigo, sala, sala.estado === "terminada" ? 600 : 3600);
}

module.exports = async (req, res) => {
  res.setHeader("Content-Type", "application/json; charset=utf-8");
  const q = req.query || {};
  const responder = (obj, codigo) => res.status(codigo || 200).json(obj);
  const fallo = (mensaje) => responder({ ok: false, mensaje: mensaje });

  try {
    if (q.accion === "estado") {
      const marca = String(Date.now());
      await redis(["SET", "prueba:conexion", marca, "EX", "60"]);
      const leido = await redis(["GET", "prueba:conexion"]);
      return responder({
        ok: leido === marca,
        mensaje: leido === marca ? "La base de datos funciona." : "Respuesta inesperada.",
      });
    }

    if (!q.accion) {
      return responder({ ok: true, mensaje: "El servidor esta funcionando." });
    }

    if ((await redis(["GET", "config:pausa"])) === "1") {
      return responder({
        ok: false,
        pausado: true,
        mensaje: "El servidor esta en mantenimiento. Intenta mas tarde.",
      });
    }

    if (q.accion === "top") {
      const lista = await redis(["ZREVRANGE", "ranking", "0", "4", "WITHSCORES"]);
      const top = [];
      for (let i = 0; i < lista.length; i += 2) {
        top.push({ pos: i / 2 + 1, nombre: lista[i], victorias: parseInt(lista[i + 1], 10) });
      }
      return responder({ ok: true, top: top });
    }

    if (q.accion === "registrar") {
      const v = validarNombre(q.nombre);
      if (v.error) return fallo(v.error);
      if (await redis(["GET", "ban:" + v.llave])) {
        return fallo("Ese nombre no esta permitido. Elige otro.");
      }
      const token = crypto.randomBytes(12).toString("hex");
      const usuario = { nombre: v.nombre, hash: hashToken(token) };
      const r = await redis(["SET", "u:" + v.llave, JSON.stringify(usuario), "NX"]);
      if (r !== "OK") return fallo("Ese nombre ya esta en uso. Elige otro.");
      await redis(["ZINCRBY", "ranking", "0", v.nombre]);
      return responder({ ok: true, nombre: v.nombre, token: token });
    }

    const yo = await autenticar(q);
    if (!yo) return fallo("No se reconocio tu usuario. Reinstala o registrate de nuevo.");

    if (q.accion === "misala") {
      const cod = await redis(["GET", "en:" + yo.llave]);
      return responder({ ok: true, codigo: cod || null });
    }

    if (q.accion === "crear") {
      const previa = await redis(["GET", "en:" + yo.llave]);
      if (previa) return responder({ ok: true, codigo: previa, reanudar: true });
      for (let i = 0; i < 8; i++) {
        const codigo = String(10000 + crypto.randomInt(90000));
        const sala = {
          codigo: codigo, anfitrion: yo.nombre, jugadores: [yo.nombre],
          estado: "esperando", ronda: 1, vida: {}, rondas: {}, turno: null,
          ganador: null, motivo: "", inicio: 0, ultimoMov: 0, ne: 0, eventos: [],
        };
        const r = await redis(["SET", "s:" + codigo, JSON.stringify(sala), "EX", "3600", "NX"]);
        if (r === "OK") {
          await marcarEnSala(yo.llave, codigo);
          return responder({ ok: true, codigo: codigo });
        }
      }
      return fallo("No pude crear la sala. Intenta otra vez.");
    }

    const codigo = String(q.codigo || "").trim();
    const sala = codigo ? await leer("s:" + codigo) : null;

    if (q.accion === "unirse") {
      if (!sala) return fallo("Esa sala no existe. Revisa el codigo.");
      if (sala.jugadores.includes(yo.nombre)) return responder({ ok: true, codigo: codigo });
      const previa = await redis(["GET", "en:" + yo.llave]);
      if (previa) return fallo("Ya estas en otra sala. Sal de ella primero.");
      if (sala.estado !== "esperando") return fallo("Esa partida ya empezo.");
      if (sala.jugadores.length >= 2) return fallo("La sala esta llena.");
      sala.jugadores.push(yo.nombre);
      await guardarSala(sala);
      await marcarEnSala(yo.llave, codigo);
      return responder({ ok: true, codigo: codigo });
    }

    if (!sala) return responder({ ok: false, sinsala: true, mensaje: "La sala ya no existe." });
    if (!sala.jugadores.includes(yo.nombre)) return fallo("No estas en esa sala.");

    if (q.accion === "sala") {
      if (await revisarTiempos(sala)) await guardarSala(sala);
      return responder({ ok: true, sala: vista(sala) });
    }

    if (q.accion === "iniciar") {
      if (sala.anfitrion !== yo.nombre) return fallo("Solo el anfitrion puede iniciar.");
      if (sala.estado !== "esperando") return fallo("La partida ya empezo.");
      if (sala.jugadores.length < 2) return fallo("Falta un jugador para empezar.");
      for (const j of sala.jugadores) {
        sala.vida[j] = VIDA_ROUND;
        sala.rondas[j] = 0;
      }
      sala.estado = "jugando";
      sala.inicio = Date.now();
      sala.ultimoMov = Date.now();
      sala.turno = sala.jugadores[crypto.randomInt(2)];
      evento(sala, "Empieza el round 1. Le toca a " + sala.turno + ".");
      await guardarSala(sala);
      return responder({ ok: true, sala: vista(sala) });
    }

    if (q.accion === "atacar") {
      if (await revisarTiempos(sala)) {
        await guardarSala(sala);
        return responder({ ok: true, sala: vista(sala) });
      }
      if (sala.estado !== "jugando") return fallo("La partida no esta en juego.");
      if (sala.turno !== yo.nombre) return fallo("No es tu turno.");
      const rival = otro(sala, yo.nombre);
      const arma = tirarArma();
      sala.vida[rival] = Math.max(0, sala.vida[rival] - arma.d);
      sala.ultimoMov = Date.now();
      evento(sala, yo.nombre + " giro la ruleta y salio " + arma.n + ". Le quita " +
        arma.d + " de vida a " + rival + ". A " + rival + " le quedan " + sala.vida[rival] + ".");
      if (sala.vida[rival] === 0) {
        sala.rondas[yo.nombre] += 1;
        evento(sala, yo.nombre + " gana el round " + sala.ronda + ".");
        if (sala.rondas[yo.nombre] >= ROUNDS_PARA_GANAR) {
          await terminar(sala, yo.nombre, "Gano " + sala.rondas[yo.nombre] + " rounds.");
        } else {
          sala.ronda += 1;
          for (const j of sala.jugadores) sala.vida[j] = VIDA_ROUND;
          sala.turno = rival;
          evento(sala, "Empieza el round " + sala.ronda + ". Le toca a " + rival + ".");
        }
      } else {
        sala.turno = rival;
      }
      await guardarSala(sala);
      return responder({ ok: true, sala: vista(sala), arma: arma.n, dano: arma.d });
    }

    if (q.accion === "salir") {
      if (sala.estado === "jugando") {
        await terminar(sala, otro(sala, yo.nombre), yo.nombre + " abandono la partida.");
        await guardarSala(sala);
      } else if (sala.estado === "esperando") {
        sala.jugadores = sala.jugadores.filter((j) => j !== yo.nombre);
        if (sala.jugadores.length === 0) {
          await redis(["DEL", "s:" + codigo]);
        } else {
          if (sala.anfitrion === yo.nombre) sala.anfitrion = sala.jugadores[0];
          await guardarSala(sala);
        }
      }
      await redis(["DEL", "en:" + yo.llave]);
      return responder({ ok: true });
    }

    return fallo("Accion desconocida.");
  } catch (e) {
    return responder({ ok: false, mensaje: "Error del servidor: " + e.message });
  }
};
