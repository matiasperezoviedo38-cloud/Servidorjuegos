const crypto = require("crypto");
const S = require("./semana.js");
const A = require("./admin.js");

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
  if (/^bot(facil|normal|dificil)/.test(llaveNombre(nombre))) {
    return { error: "Ese nombre no esta permitido. Elige otro." };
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

const ultimaAct = new Map();

function olvidarAuth(llave) {
  cacheAuth.delete(llave);
}

async function marcarAct(nombre, llave) {
  const t = Date.now();
  if (t - (ultimaAct.get(llave) || 0) < 60000) return;
  ultimaAct.set(llave, t);
  await redis(["ZADD", "act", String(t), nombre]);
}

const MSG_LLENO = "Lo sentimos, el servidor esta lleno. Hay demasiados jugadores conectados. Intenta de nuevo en unos minutos.";
let cacheLimite = { valor: 30, vence: 0 };

async function limiteJugadores() {
  if (Date.now() < cacheLimite.vence) return cacheLimite.valor;
  const v = parseInt((await redis(["GET", "config:limite"])) || "", 10);
  cacheLimite = { valor: v > 0 ? v : 30, vence: Date.now() + 20000 };
  return cacheLimite.valor;
}

function olvidarLimite() {
  cacheLimite.vence = 0;
}

// Esta lleno si ya hay tantos jugadores conectados como el limite y quien llega no estaba conectado.
async function servidorLleno(nombre) {
  const ahora = Date.now();
  if (nombre) {
    const t = await redis(["ZSCORE", "act", nombre]);
    if (t && ahora - parseFloat(t) < 150000) return false;
  }
  const n = await redis(["ZCOUNT", "act", String(ahora - 150000), "+inf"]);
  return n >= (await limiteJugadores());
}

async function autenticar(q) {
  const llave = llaveNombre(q.usuario);
  if (!llave || !q.token) return null;
  const h = hashToken(String(q.token));
  const c = cacheAuth.get(llave);
  if (c && c.vence > Date.now()) {
    if (c.hash !== h) return null;
    await marcarAct(c.nombre, llave);
    return { nombre: c.nombre, llave: llave };
  }
  const u = await leer("u:" + llave);
  if (!u) return null;
  if (u.hash !== h) return null;
  if (await redis(["GET", "ban:" + llave])) return null;
  if (await servidorLleno(u.nombre)) return { lleno: true };
  cacheAuth.set(llave, { hash: u.hash, nombre: u.nombre, vence: Date.now() + 60000 });
  await marcarAct(u.nombre, llave);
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
    tieneClave: !!u.ch,
    catG: GUANTES.map((g, i) => ({ id: i, n: g.n, d: g.d, p: g.p, m: g.m })),
    catT: TRAJES.map((t, i) => ({ id: i, n: t.n, r: t.r, p: t.p, m: t.m })),
  };
}

const VIDA_NOTI_MS = 7 * 24 * 3600 * 1000;
const VIDA_RETO_MS = 5 * 60 * 1000;

async function buscarUsuario(nombre) {
  const llave = llaveNombre(nombre);
  if (!llave) return null;
  const u = await leer("u:" + llave);
  return u ? { llave: llave, nombre: u.nombre } : null;
}

function notiVigente(n, ahora) {
  return ahora - n.ts < (n.tipo === "reto" ? VIDA_RETO_MS : VIDA_NOTI_MS);
}

async function leerNotis(llave) {
  const ahora = Date.now();
  const lista = (await leer("no:" + llave)) || [];
  return lista.filter((n) => notiVigente(n, ahora));
}

async function empujarNoti(llave, noti) {
  const ahora = Date.now();
  let lista = await leerNotis(llave);
  if (noti.tipo === "amistad" || noti.tipo === "reto") {
    lista = lista.filter((n) => !(n.tipo === noti.tipo && n.de === noti.de));
  }
  noti.id = String(ahora) + String(crypto.randomInt(1000));
  noti.ts = ahora;
  lista.push(noti);
  if (lista.length > 20) lista = lista.slice(-20);
  await guardar("no:" + llave, lista, 7 * 24 * 3600);
}

async function quitarNoti(llave, id) {
  const lista = await leerNotis(llave);
  const nueva = lista.filter((n) => n.id !== id);
  await guardar("no:" + llave, nueva, 7 * 24 * 3600);
}

function nuevaSala(codigo, anfitrion, jugadores) {
  return {
    codigo: codigo, anfitrion: anfitrion, jugadores: jugadores,
    colores: {}, equipo: {}, expulsados: [], estado: "esperando", fase: null, atacante: null, atq: null,
    ronda: 1, vida: {}, rondas: {}, ganador: null, motivo: "", premio: 0,
    inicio: 0, ultimoMov: 0, ne: 0, eventos: [],
  };
}

async function crearSalaLibre(anfitrion, jugadores) {
  for (let i = 0; i < 8; i++) {
    const codigo = String(10000 + crypto.randomInt(90000));
    const sala = nuevaSala(codigo, anfitrion, jugadores);
    const r = await redis(["SET", "s:" + codigo, JSON.stringify(sala), "EX", "3600", "NX"]);
    if (r === "OK") return codigo;
  }
  return null;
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
  await A.est("peleas");
  sala.estado = "terminada";
  sala.fase = null;
  sala.atq = null;
  sala.ganador = ganador;
  sala.motivo = motivo;
  if (sala.bot) {
    const humano = sala.jugadores.find((j) => j !== sala.bot.nombre);
    if (ganador === "empate") {
      evento(sala, "La pelea termino en empate. " + motivo, "campana");
    } else {
      evento(sala, "Gano " + ganador + ". " + motivo, "campana");
      if (ganador === humano) {
        await S.contar(sala, humano, "g");
        const u = await leerUsuario(llaveNombre(humano));
        if (u) {
          u.monedas += sala.bot.premio;
          await guardarUsuario(llaveNombre(humano), u);
          sala.premio = sala.bot.premio;
        }
      }
    }
    await redis(["DEL", "en:" + llaveNombre(humano)]);
    return;
  }
  if (ganador === "empate") {
    evento(sala, "La partida termino en empate. " + motivo, "campana");
  } else {
    evento(sala, "Gano " + ganador + ". " + motivo, "campana");
    const cuenta = await S.victoria(ganador, otro(sala, ganador));
    const llaveG = llaveNombre(ganador);
    const u = cuenta ? await leerUsuario(llaveG) : null;
    if (u) {
      u.monedas += MONEDAS_VICTORIA;
      await guardarUsuario(llaveG, u);
      sala.premio = MONEDAS_VICTORIA;
    } else if (!cuenta) {
      evento(sala, "Esta victoria no suma: ya peleaste 3 veces hoy contra el mismo rival.", "");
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

function familiaGolpe(sala, eq) {
  const g = String((eq && eq.g) || "").toLowerCase();
  if (g.indexOf("bot") >= 0 && sala.bot) {
    return sala.bot.nivel === "dificil" ? "elite" : sala.bot.nivel === "normal" ? "pesado" : "basico";
  }
  if (g.indexOf("rayos") >= 0) return "rayos";
  if (g.indexOf("fuego") >= 0) return "fuego";
  if (g.indexOf("lona") >= 0 || g.indexOf("reforzado") >= 0) return "pesado";
  if (g.indexOf("basicos") >= 0 || g.indexOf("medias") >= 0 || g.indexOf("bolsas") >= 0) return "basico";
  return "elite";
}

async function resolver(sala, defensa) {
  const a = sala.atacante;
  const d = otro(sala, a);
  const dir = sala.atq.dir;
  const eqA = sala.equipo[a];
  const eqD = sala.equipo[d];
  const bloqueo = defensa === dir;
  let texto = a + " lanza un golpe " + FRASE_DIR[dir] + ". ";
  let sonido = "golpe_basico";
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
      await S.contar(sala, a, "c");
    }
    if (bloqueo) await S.contar(sala, d, "b");
    if (bloqueo) {
      sonido = "bloqueo";
    } else {
      sonido = (critico ? "critico_" : "golpe_") + familiaGolpe(sala, eqA);
    }
    texto += "Pierde " + dano + " de vida y le quedan " + sala.vida[d] + ".";
  }
  sala.ultimoMov = Date.now();
  evento(sala, texto, sonido);
  if (sala.vida[d] === 0) {
    sala.rondas[a] += 1;
    await S.contar(sala, a, "r");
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

async function turnoBot(sala) {
  const b = sala.bot;
  const ahora = Date.now();
  if (sala.fase === "ataque" && sala.atacante === b.nombre && ahora - sala.ultimoMov > 2000) {
    sala.fase = "defensa";
    sala.atq = { dir: DIRECCIONES[crypto.randomInt(5)], limite: ahora + DEFENSA_MS + 2000 };
    sala.ultimoMov = ahora;
    return true;
  }
  if (sala.fase === "defensa" && sala.atacante !== b.nombre && ahora - (sala.atq.limite - DEFENSA_MS) > 1200) {
    let def = sala.atq.dir;
    if (crypto.randomInt(100) >= b.bloqueo) {
      const otras = DIRECCIONES.filter((d) => d !== sala.atq.dir);
      def = otras[crypto.randomInt(otras.length)];
    }
    await resolver(sala, def);
    return true;
  }
  return false;
}

async function revisarTiempos(sala) {
  if (sala.estado !== "jugando") return false;
  if (sala.bot && (await turnoBot(sala))) return true;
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
    bot: sala.bot ? sala.bot.nivel : "",
    restante: restante,
    restDef: restDef,
    ne: sala.ne,
    eventos: sala.eventos,
  };
}

const MAX_BOTS_DIA = 5;
const NIVELES_BOT = {
  facil: { n: "Bot facil", d: 3, r: 0, b: 10, premio: 3 },
  normal: { n: "Bot normal", d: 4, r: 2, b: 30, premio: 5 },
  dificil: { n: "Bot dificil", d: 5, r: 5, b: 50, premio: 8 },
};

function claveBotDia(llave) {
  const dia = new Date(Date.now() - 4 * 3600 * 1000).toISOString().slice(0, 10);
  return "bd:" + llave + ":" + dia;
}

async function botsUsados(llave) {
  return parseInt((await redis(["GET", claveBotDia(llave)])) || "0", 10);
}

async function crearSalaBot(yo, nivel) {
  const cfg = NIVELES_BOT[nivel];
  if (!cfg) return { error: "Esa dificultad no existe." };
  if (await redis(["GET", "en:" + yo.llave])) {
    return { error: "Ya estas en una sala. Sal de ella antes de pelear contra un bot." };
  }
  if ((await botsUsados(yo.llave)) >= MAX_BOTS_DIA) {
    return { error: "Ya jugaste tus " + MAX_BOTS_DIA + " partidas contra bots de hoy. Vuelve manana." };
  }
  const u = await leerUsuario(yo.llave);
  const codigo = await crearSalaLibre(yo.nombre, [yo.nombre, cfg.n]);
  if (!codigo) return { error: "No pude crear la sala. Intenta otra vez." };
  const sala = await leer("s:" + codigo);
  const g = GUANTES[u.eqG] || GUANTES[0];
  const t = TRAJES[u.eqT] || TRAJES[0];
  sala.bot = { nombre: cfg.n, nivel: nivel, bloqueo: cfg.b, premio: cfg.premio };
  sala.equipo[yo.nombre] = { d: g.d, r: t.r, g: g.n, t: t.n };
  sala.equipo[cfg.n] = { d: cfg.d, r: cfg.r, g: "Guantes del bot", t: "Traje del bot" };
  sala.colores[yo.nombre] = "rojo";
  sala.colores[cfg.n] = "azul";
  sala.vida[yo.nombre] = VIDA_ROUND;
  sala.vida[cfg.n] = VIDA_ROUND;
  sala.rondas[yo.nombre] = 0;
  sala.rondas[cfg.n] = 0;
  sala.estado = "jugando";
  sala.inicio = Date.now();
  const primero = sala.jugadores[crypto.randomInt(2)];
  evento(sala, "Round 1. Pelea! Ataca " + primero + ".", "campana");
  empezarRound(sala, primero);
  await guardarSala(sala);
  await marcarEnSala(yo.llave, codigo);
  const clave = claveBotDia(yo.llave);
  await redis(["INCR", clave]);
  await redis(["EXPIRE", clave, "172800"]);
  return { codigo: codigo };
}

async function guardarSala(sala) {
  await guardar("s:" + sala.codigo, sala, sala.estado === "terminada" ? 600 : 3600);
}

module.exports = {
  crypto,
  SAL,
  REDIS_URL,
  REDIS_TOKEN,
  VIDA_ROUND,
  ROUNDS_PARA_GANAR,
  DURACION_PARTIDA_MS,
  TURNO_MAX_MS,
  DEFENSA_MS,
  PROB_FALLO,
  PROB_CRITICO,
  MONEDAS_VICTORIA,
  DIRECCIONES,
  FRASE_DIR,
  COLORES,
  GUANTES,
  TRAJES,
  PROHIBIDAS,
  redis,
  leer,
  guardar,
  marcarEnSala,
  limpiar,
  llaveNombre,
  validarNombre,
  hashToken,
  estaPausado,
  autenticar,
  MSG_LLENO,
  limiteJugadores,
  olvidarLimite,
  servidorLleno,
  olvidarAuth,
  completarUsuario,
  leerUsuario,
  guardarUsuario,
  vistaPerfil,
  VIDA_NOTI_MS,
  VIDA_RETO_MS,
  buscarUsuario,
  notiVigente,
  leerNotis,
  empujarNoti,
  quitarNoti,
  nuevaSala,
  crearSalaLibre,
  otro,
  evento,
  terminar,
  empezarRound,
  resolver,
  revisarTiempos,
  vista,
  guardarSala,
  MAX_BOTS_DIA,
  botsUsados,
  crearSalaBot,
};
