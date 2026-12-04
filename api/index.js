const crypto = require("crypto");

const SAL = process.env.SAL || "cambia-esta-sal-por-algo-largo-y-secreto";
const REDIS_URL = process.env.UPSTASH_REDIS_REST_URL;
const REDIS_TOKEN = process.env.UPSTASH_REDIS_REST_TOKEN;

const VIDA_ROUND = 30;
const ROUNDS_PARA_GANAR = 2;
const DURACION_PARTIDA_MS = 10 * 60 * 1000;
const TURNO_MAX_MS = 120 * 1000;
const DEFENSA_MS = 10 * 1000;
const PROB_FALLO = 10;
const PROB_CRITICO = 10;
const MONEDAS_VICTORIA = 3;
const DIRECCIONES = ["arriba", "centro", "derecha", "izquierda", "abajo"];
const FRASE_DIR = {
  arriba: "hacia arriba",
  centro: "al centro",
  derecha: "a la derecha",
  izquierda: "a la izquierda",
  abajo: "hacia abajo",
};
const COLORES = ["rojo", "azul"];

const GUANTES = [
  { n: "Guantes de cuero basicos", d: 4, p: 0, m: "cuero gastado" },
  { n: "Guantes de medias", d: 4, p: 20, m: "medias viejas rellenas de trapos" },
  { n: "Guantes de bolsas", d: 4, p: 40, m: "bolsas de plastico" },
  { n: "Guantes de lona", d: 5, p: 80, m: "lona resistente" },
  { n: "Guantes de cuero reforzado", d: 5, p: 150, m: "cuero con costuras dobles" },
  { n: "Guantes de rayos", d: 5, p: 250, m: "cuero con detalles electricos" },
  { n: "Guantes de fuego", d: 6, p: 400, m: "cuero ignifugo rojo" },
  { n: "Guantes de hielo", d: 6, p: 600, m: "cuero endurecido con cristales de hielo" },
  { n: "Guantes de trueno", d: 6, p: 900, m: "cuero con nucleo de acero" },
  { n: "Guantes de diamante", d: 7, p: 1300, m: "cuero con polvo de diamante" },
  { n: "Guantes de campeon", d: 7, p: 1800, m: "cuero de campeon con cinta dorada" },
  { n: "Guantes legendarios", d: 7, p: 2500, m: "material legendario de los antiguos campeones" },
];
const TRAJES = [
  { n: "Camiseta basica", r: 0, p: 0, m: "algodon" },
  { n: "Sudadera", r: 2, p: 30, m: "algodon grueso" },
  { n: "Peto de cuero", r: 4, p: 60, m: "cuero" },
  { n: "Peto reforzado", r: 6, p: 120, m: "cuero con placas" },
  { n: "Casco y peto", r: 8, p: 250, m: "cuero y espuma de alta densidad" },
  { n: "Armadura ligera", r: 10, p: 500, m: "fibras sinteticas" },
  { n: "Armadura de campeon", r: 12, p: 1000, m: "placas livianas de campeon" },
  { n: "Traje legendario", r: 15, p: 2000, m: "material legendario" },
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

// Memoria de esta instancia del servidor, para gastar menos comandos en la base de datos.
const cacheAuth = new Map();
let cachePausa = { valor: false, vence: 0 };

async function estaPausado() {
  if (Date.now() < cachePausa.vence) return cachePausa.valor;
  const v = (await redis(["GET", "config:pausa"])) === "1";
  cachePausa = { valor: v, vence: Date.now() + 5000 };
  return v;
}

async function autenticar(q) {
  const llave = llaveNombre(q.usuario);
  if (!llave || !q.token) return null;
  const h = hashToken(String(q.token));
  const c = cacheAuth.get(llave);
  if (c && c.vence > Date.now()) {
    return c.hash === h ? { nombre: c.nombre, llave: llave } : null;
  }
  const u = await leer("u:" + llave);
  if (!u) return null;
  cacheAuth.set(llave, { hash: u.hash, nombre: u.nombre, vence: Date.now() + 60000 });
  if (u.hash !== h) return null;
  return { nombre: u.nombre, llave: llave };
}

function completarUsuario(u) {
  if (typeof u.monedas !== "number") u.monedas = 0;
  if (!Array.isArray(u.guantes)) u.guantes = [0];
  if (!Array.isArray(u.trajes)) u.trajes = [0];
  if (typeof u.eqG !== "number") u.eqG = 0;
  if (typeof u.eqT !== "number") u.eqT = 0;
  return u;
}

async function leerUsuario(llave) {
  const u = await leer("u:" + llave);
  return u ? completarUsuario(u) : null;
}

async function guardarUsuario(llave, u) {
  await redis(["SET", "u:" + llave, JSON.stringify(u)]);
}

function vistaPerfil(u) {
  return {
    monedas: u.monedas,
    guantes: u.guantes,
    trajes: u.trajes,
    eqG: u.eqG,
    eqT: u.eqT,
    catG: GUANTES.map((g, i) => ({ id: i, n: g.n, d: g.d, p: g.p, m: g.m })),
    catT: TRAJES.map((t, i) => ({ id: i, n: t.n, r: t.r, p: t.p, m: t.m })),
  };
}

function otro(sala, nombre) {
  return sala.jugadores.find((j) => j !== nombre);
}

function evento(sala, texto, sonido) {
  sala.ne += 1;
  sala.eventos.push({ id: sala.ne, t: texto, s: sonido || "" });
  if (sala.eventos.length > 12) sala.eventos.shift();
}

async function terminar(sala, ganador, motivo) {
  sala.estado = "terminada";
  sala.fase = null;
  sala.atq = null;
  sala.ganador = ganador;
  sala.motivo = motivo;
  if (ganador === "empate") {
    evento(sala, "La partida termino en empate. " + motivo, "campana");
  } else {
    evento(sala, "Gano " + ganador + ". " + motivo, "campana");
    await redis(["ZINCRBY", "ranking", "1", ganador]);
    const llaveG = llaveNombre(ganador);
    const u = await leerUsuario(llaveG);
    if (u) {
      u.monedas += MONEDAS_VICTORIA;
      await guardarUsuario(llaveG, u);
      sala.premio = MONEDAS_VICTORIA;
    }
  }
  for (const j of sala.jugadores) {
    await redis(["DEL", "en:" + llaveNombre(j)]);
  }
}

function empezarRound(sala, atacante) {
  sala.fase = "ataque";
  sala.atq = null;
  sala.atacante = atacante;
  sala.ultimoMov = Date.now();
}

async function resolver(sala, defensa) {
  const a = sala.atacante;
  const d = otro(sala, a);
  const dir = sala.atq.dir;
  const eqA = sala.equipo[a];
  const eqD = sala.equipo[d];
  const bloqueo = defensa === dir;
  let texto = a + " lanza un golpe " + FRASE_DIR[dir] + ". ";
  let sonido = "golpe";
  let dano = 0;
  if (crypto.randomInt(100) < PROB_FALLO) {
    texto += d + " esquiva y el golpe no conecta.";
    sonido = "falla";
  } else {
    let x = eqA.d;
    const critico = crypto.randomInt(100) < PROB_CRITICO;
    if (critico) x = x * 1.5;
    if (bloqueo) x = x * 0.5;
    x = x * (1 - eqD.r / 100);
    dano = Math.max(1, Math.round(x));
    sala.vida[d] = Math.max(0, sala.vida[d] - dano);
    if (bloqueo) {
      texto += d + " cubre bien " + FRASE_DIR[dir] + " y amortigua el golpe. ";
      sonido = "bloqueo";
    } else if (defensa) {
      texto += d + " cubre " + FRASE_DIR[defensa] + " y no alcanza. ";
    } else {
      texto += d + " no alcanza a cubrirse. ";
    }
    if (critico) {
      texto += "Golpe critico. ";
      sonido = "critico";
    }
    texto += "Pierde " + dano + " de vida y le quedan " + sala.vida[d] + ".";
  }
  sala.ultimoMov = Date.now();
  evento(sala, texto, sonido);
  if (sala.vida[d] === 0) {
    sala.rondas[a] += 1;
    evento(sala, a + " gana el round " + sala.ronda + ".", "campana");
    if (sala.rondas[a] >= ROUNDS_PARA_GANAR) {
      await terminar(sala, a, "Gano " + sala.rondas[a] + " rounds.");
      return;
    }
    sala.ronda += 1;
    for (const j of sala.jugadores) sala.vida[j] = VIDA_ROUND;
    evento(sala, "Round " + sala.ronda + ". Pelea! Ataca " + d + ".", "campana");
    empezarRound(sala, d);
  } else {
    empezarRound(sala, d);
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
  if (sala.fase === "defensa" && ahora > sala.atq.limite) {
    await resolver(sala, null);
    return true;
  }
  if (sala.fase === "ataque" && ahora - sala.ultimoMov > TURNO_MAX_MS) {
    await terminar(sala, otro(sala, sala.atacante), sala.atacante + " tardo demasiado en atacar.");
    return true;
  }
  return false;
}

function vista(sala) {
  const restante = sala.estado === "jugando"
    ? Math.max(0, Math.floor((DURACION_PARTIDA_MS - (Date.now() - sala.inicio)) / 1000))
    : 0;
  const restDef = sala.fase === "defensa"
    ? Math.max(0, Math.ceil((sala.atq.limite - Date.now()) / 1000))
    : 0;
  return {
    codigo: sala.codigo,
    anfitrion: sala.anfitrion,
    jugadores: sala.jugadores,
    colores: sala.colores,
    estado: sala.estado,
    fase: sala.fase,
    atacante: sala.atacante,
    ronda: sala.ronda,
    vida: sala.vida,
    rondas: sala.rondas,
    ganador: sala.ganador,
    motivo: sala.motivo,
    premio: sala.premio || 0,
    restante: restante,
    restDef: restDef,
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

    if (await estaPausado()) {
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
      const usuario = completarUsuario({ nombre: v.nombre, hash: hashToken(token) });
      const r = await redis(["SET", "u:" + v.llave, JSON.stringify(usuario), "NX"]);
      if (r !== "OK") return fallo("Ese nombre ya esta en uso. Elige otro.");
      await redis(["ZINCRBY", "ranking", "0", v.nombre]);
      return responder({ ok: true, nombre: v.nombre, token: token });
    }

    const yo = await autenticar(q);
    if (!yo) return fallo("No se reconocio tu usuario. Reinstala o registrate de nuevo.");

    if (q.accion === "perfil") {
      const u = await leerUsuario(yo.llave);
      return responder({ ok: true, perfil: vistaPerfil(u) });
    }

    if (q.accion === "comprar" || q.accion === "equipar") {
      const lista = q.tipo === "g" ? GUANTES : q.tipo === "t" ? TRAJES : null;
      const id = parseInt(q.id, 10);
      if (!lista || isNaN(id) || id < 0 || id >= lista.length) return fallo("Ese articulo no existe.");
      const u = await leerUsuario(yo.llave);
      const mios = q.tipo === "g" ? u.guantes : u.trajes;
      const art = lista[id];
      let mensaje = "";
      if (q.accion === "comprar") {
        if (mios.includes(id)) return fallo("Ya tienes " + art.n + ".");
        if (u.monedas < art.p) {
          return fallo("Te faltan " + (art.p - u.monedas) + " monedas para comprar " + art.n + ".");
        }
        u.monedas -= art.p;
        mios.push(id);
        mensaje = "Compraste " + art.n + " por " + art.p + " monedas. Te quedan " + u.monedas + ".";
      } else {
        if (!mios.includes(id)) return fallo("Todavia no tienes " + art.n + ".");
        mensaje = "Equipaste " + art.n + ".";
      }
      if (q.accion === "equipar") {
        if (q.tipo === "g") u.eqG = id;
        else u.eqT = id;
      }
      await guardarUsuario(yo.llave, u);
      return responder({ ok: true, mensaje: mensaje, perfil: vistaPerfil(u) });
    }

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
          colores: {}, equipo: {}, estado: "esperando", fase: null, atacante: null, atq: null,
          ronda: 1, vida: {}, rondas: {}, ganador: null, motivo: "", premio: 0,
          inicio: 0, ultimoMov: 0, ne: 0, eventos: [],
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

    if (q.accion === "color") {
      if (sala.estado !== "esperando") return fallo("La partida ya empezo.");
      const c = String(q.c || "");
      if (!COLORES.includes(c)) return fallo("Ese color no existe.");
      const rival = otro(sala, yo.nombre);
      if (rival && sala.colores[rival] === c) {
        return fallo("Ese color ya lo eligio " + rival + ". Elige el otro.");
      }
      sala.colores[yo.nombre] = c;
      await guardarSala(sala);
      return responder({ ok: true, sala: vista(sala) });
    }

    if (q.accion === "iniciar") {
      if (sala.anfitrion !== yo.nombre) return fallo("Solo el anfitrion puede iniciar.");
      if (sala.estado !== "esperando") return fallo("La partida ya empezo.");
      if (sala.jugadores.length < 2) return fallo("Falta un jugador para empezar.");
      for (const j of sala.jugadores) {
        sala.vida[j] = VIDA_ROUND;
        sala.rondas[j] = 0;
        const u = await leerUsuario(llaveNombre(j));
        const g = GUANTES[u ? u.eqG : 0] || GUANTES[0];
        const t = TRAJES[u ? u.eqT : 0] || TRAJES[0];
        sala.equipo[j] = { d: g.d, r: t.r, g: g.n, t: t.n };
      }
      const [j1, j2] = sala.jugadores;
      if (!sala.colores[j1] && !sala.colores[j2]) {
        sala.colores[j1] = "rojo";
        sala.colores[j2] = "azul";
      } else if (!sala.colores[j1]) {
        sala.colores[j1] = sala.colores[j2] === "rojo" ? "azul" : "rojo";
      } else if (!sala.colores[j2]) {
        sala.colores[j2] = sala.colores[j1] === "rojo" ? "azul" : "rojo";
      }
      sala.estado = "jugando";
      sala.inicio = Date.now();
      const primero = sala.jugadores[crypto.randomInt(2)];
      evento(sala, "Round 1. Pelea! Ataca " + primero + ".", "campana");
      empezarRound(sala, primero);
      await guardarSala(sala);
      return responder({ ok: true, sala: vista(sala) });
    }

    if (q.accion === "atacar") {
      if (await revisarTiempos(sala)) {
        await guardarSala(sala);
        return responder({ ok: true, sala: vista(sala) });
      }
      if (sala.estado !== "jugando") return fallo("La partida no esta en juego.");
      if (sala.fase !== "ataque") return fallo("Ya lanzaste tu golpe. Espera la defensa.");
      if (sala.atacante !== yo.nombre) return fallo("No es tu turno de atacar.");
      const dir = String(q.dir || "");
      if (!DIRECCIONES.includes(dir)) return fallo("Direccion no valida.");
      sala.fase = "defensa";
      sala.atq = { dir: dir, limite: Date.now() + DEFENSA_MS };
      sala.ultimoMov = Date.now();
      await guardarSala(sala);
      return responder({ ok: true, sala: vista(sala) });
    }

    if (q.accion === "defender") {
      if (await revisarTiempos(sala)) {
        await guardarSala(sala);
        return responder({ ok: true, sala: vista(sala) });
      }
      if (sala.estado !== "jugando") return fallo("La partida no esta en juego.");
      if (sala.fase !== "defensa") return fallo("Todavia no te atacan.");
      if (sala.atacante === yo.nombre) return fallo("Tu estas atacando. Espera la defensa del rival.");
      const dir = String(q.dir || "");
      if (!DIRECCIONES.includes(dir)) return fallo("Direccion no valida.");
      await resolver(sala, dir);
      await guardarSala(sala);
      return responder({ ok: true, sala: vista(sala) });
    }

    if (q.accion === "salir") {
      if (sala.estado === "jugando") {
        await terminar(sala, otro(sala, yo.nombre), yo.nombre + " abandono la partida.");
        await guardarSala(sala);
      } else if (sala.estado === "esperando") {
        sala.jugadores = sala.jugadores.filter((j) => j !== yo.nombre);
        delete sala.colores[yo.nombre];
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
