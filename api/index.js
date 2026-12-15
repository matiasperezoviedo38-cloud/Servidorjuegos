const {
  crypto,
  VIDA_ROUND,
  DEFENSA_MS,
  DIRECCIONES,
  COLORES,
  GUANTES,
  TRAJES,
  redis,
  leer,
  marcarEnSala,
  llaveNombre,
  validarNombre,
  hashToken,
  estaPausado,
  autenticar,
  completarUsuario,
  leerUsuario,
  guardarUsuario,
  vistaPerfil,
  buscarUsuario,
  leerNotis,
  empujarNoti,
  quitarNoti,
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
  MSG_LLENO,
  servidorLleno,
} = require("../lib/base.js");
const { chatMundo, chatSala } = require("../lib/chat.js");
const { admin, est } = require("../lib/admin.js");
const { iniciar, ponerClave } = require("../lib/cuentas.js");
const soporte = require("../lib/soporte.js");
const { claveBuena, poner } = require("../lib/clave.js");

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

    if (String(q.accion).indexOf("adm_") === 0) {
      return responder(await admin(q));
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
      if (!claveBuena(q.clave)) return fallo("La contrasena debe tener entre 6 y 40 caracteres.");
      if (await redis(["GET", "ban:" + v.llave])) {
        return fallo("Ese nombre no esta permitido. Elige otro.");
      }
      if (await servidorLleno(null)) return fallo(MSG_LLENO);
      const token = crypto.randomBytes(12).toString("hex");
      const usuario = completarUsuario({ nombre: v.nombre, hash: hashToken(token) });
      poner(usuario, q.clave);
      const r = await redis(["SET", "u:" + v.llave, JSON.stringify(usuario), "NX"]);
      if (r !== "OK") return fallo("Ese nombre ya esta en uso. Elige otro.");
      await redis(["ZINCRBY", "ranking", "0", v.nombre]);
      await est("nuevos");
      return responder({ ok: true, nombre: v.nombre, token: token });
    }

    if (q.accion === "login") {
      return responder(await iniciar(q));
    }

    const yo = await autenticar(q);
    if (yo && yo.lleno) return responder({ ok: false, lleno: true, mensaje: MSG_LLENO });
    if (!yo) return fallo("No se reconocio tu usuario. Reinstala o registrate de nuevo.");

    if (q.accion === "perfil") {
      const u = await leerUsuario(yo.llave);
      return responder({ ok: true, perfil: vistaPerfil(u) });
    }

    if (q.accion === "ponerclave") {
      return responder(await ponerClave(yo, q));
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

    if (q.accion === "soporte_enviar" || q.accion === "soporte_leer" || q.accion === "cambiarnombre") {
      return responder(await soporte.jugador(q, yo));
    }

    if (q.accion === "notis") {
      const lista = await leerNotis(yo.llave);
      return responder({
        ok: true,
        notis: lista.map((n) => ({ id: n.id, tipo: n.tipo, de: n.de, texto: n.texto || "", codigo: n.codigo || "" })),
      });
    }

    if (q.accion === "amigos") {
      const lista = await redis(["SMEMBERS", "am:" + yo.llave]);
      return responder({ ok: true, amigos: (lista || []).sort() });
    }

    if (q.accion === "solicitar" || q.accion === "reto") {
      const objetivo = await buscarUsuario(q.a);
      if (!objetivo) return fallo("Ese usuario no existe.");
      if (objetivo.llave === yo.llave) return fallo("No puedes hacerlo contigo mismo.");
      if (q.accion === "solicitar") {
        if (await redis(["SISMEMBER", "am:" + yo.llave, objetivo.nombre])) {
          return fallo("Ya eres amigo de " + objetivo.nombre + ".");
        }
        await empujarNoti(objetivo.llave, { tipo: "amistad", de: yo.nombre });
        return responder({ ok: true, mensaje: "Solicitud de amistad enviada a " + objetivo.nombre + "." });
      }
      if (await redis(["GET", "en:" + yo.llave])) {
        return fallo("Ya estas en una sala. Sal de ella antes de retar a alguien.");
      }
      await empujarNoti(objetivo.llave, { tipo: "reto", de: yo.nombre });
      return responder({
        ok: true,
        mensaje: "Reto enviado a " + objetivo.nombre + ". Si lo acepta, entraras a una sala con esa persona.",
      });
    }

    if (q.accion === "responder") {
      const id = String(q.id || "");
      const acepta = q.acepta === "1";
      const lista = await leerNotis(yo.llave);
      const noti = lista.find((n) => n.id === id);
      if (!noti) return fallo("Ese aviso ya no existe.");
      if (noti.tipo === "amistad") {
        await quitarNoti(yo.llave, id);
        if (!acepta) return responder({ ok: true, mensaje: "Rechazaste la solicitud de " + noti.de + "." });
        const otroU = await buscarUsuario(noti.de);
        if (otroU) {
          await redis(["SADD", "am:" + yo.llave, otroU.nombre]);
          await redis(["SADD", "am:" + otroU.llave, yo.nombre]);
          await empujarNoti(otroU.llave, {
            tipo: "info", de: yo.nombre, texto: yo.nombre + " acepto tu solicitud de amistad.",
          });
        }
        return responder({ ok: true, mensaje: "Ahora eres amigo de " + noti.de + "." });
      }
      if (noti.tipo === "reto") {
        const retador = await buscarUsuario(noti.de);
        if (!acepta || !retador) {
          await quitarNoti(yo.llave, id);
          if (retador) {
            await empujarNoti(retador.llave, {
              tipo: "info", de: yo.nombre, texto: yo.nombre + " rechazo tu reto.",
            });
          }
          return responder({ ok: true, mensaje: "Rechazaste el reto de " + noti.de + "." });
        }
        if (await redis(["GET", "en:" + yo.llave])) {
          return fallo("Ya estas en una sala. Sal de ella para aceptar el reto.");
        }
        if (await redis(["GET", "en:" + retador.llave])) {
          await quitarNoti(yo.llave, id);
          return fallo("El retador ya esta en otra sala. El reto se cancelo.");
        }
        const codigo = await crearSalaLibre(retador.nombre, [retador.nombre, yo.nombre]);
        if (!codigo) return fallo("No pude crear la sala. Intenta otra vez.");
        await marcarEnSala(yo.llave, codigo);
        await marcarEnSala(retador.llave, codigo);
        await quitarNoti(yo.llave, id);
        await empujarNoti(retador.llave, {
          tipo: "retoaceptado", de: yo.nombre, codigo: codigo,
          texto: yo.nombre + " acepto tu reto.",
        });
        return responder({ ok: true, codigo: codigo, mensaje: "Reto aceptado. Entrando a la sala." });
      }
      await quitarNoti(yo.llave, id);
      return responder({ ok: true });
    }

    const rm = await chatMundo(q, yo);
    if (rm) return responder(rm);

    if (q.accion === "botinfo") {
      const usadas = await botsUsados(yo.llave);
      return responder({ ok: true, max: MAX_BOTS_DIA, restantes: Math.max(0, MAX_BOTS_DIA - usadas) });
    }

    if (q.accion === "bot") {
      const r = await crearSalaBot(yo, String(q.nivel || ""));
      if (r.error) return fallo(r.error);
      return responder({ ok: true, codigo: r.codigo });
    }

    if (q.accion === "misala") {
      const cod = await redis(["GET", "en:" + yo.llave]);
      return responder({ ok: true, codigo: cod || null });
    }

    if (q.accion === "crear") {
      const previa = await redis(["GET", "en:" + yo.llave]);
      if (previa) return responder({ ok: true, codigo: previa, reanudar: true });
      const codigo = await crearSalaLibre(yo.nombre, [yo.nombre]);
      if (!codigo) return fallo("No pude crear la sala. Intenta otra vez.");
      await marcarEnSala(yo.llave, codigo);
      return responder({ ok: true, codigo: codigo });
    }

    const codigo = String(q.codigo || "").trim();
    const sala = codigo ? await leer("s:" + codigo) : null;

    if (q.accion === "unirse") {
      if (!sala) return fallo("Esa sala no existe. Revisa el codigo.");
      if (sala.jugadores.includes(yo.nombre)) return responder({ ok: true, codigo: codigo });
      if ((sala.expulsados || []).includes(yo.nombre)) return fallo("El anfitrion te expulso de esa sala.");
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
    if (!sala.jugadores.includes(yo.nombre)) {
      if ((sala.expulsados || []).includes(yo.nombre)) {
        return responder({ ok: false, expulsado: true, mensaje: "El anfitrion te expulso de la sala." });
      }
      return fallo("No estas en esa sala.");
    }

    const rs = await chatSala(q, yo, codigo);
    if (rs) return responder(rs);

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

    if (q.accion === "expulsar") {
      if (sala.anfitrion !== yo.nombre) return fallo("Solo el anfitrion puede expulsar.");
      if (sala.estado !== "esperando") return fallo("Solo puedes expulsar antes de empezar la pelea.");
      const objetivo = sala.jugadores.find((j) => llaveNombre(j) === llaveNombre(q.a));
      if (!objetivo || objetivo === yo.nombre) return fallo("Ese jugador no esta en la sala.");
      sala.jugadores = sala.jugadores.filter((j) => j !== objetivo);
      delete sala.colores[objetivo];
      sala.expulsados = (sala.expulsados || []).concat(objetivo);
      await guardarSala(sala);
      await redis(["DEL", "en:" + llaveNombre(objetivo)]);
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
