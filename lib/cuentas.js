const crypto = require("crypto");
const base = require("./base.js");
const { claveBuena, igual, poner } = require("./clave.js");

const MAX_INTENTOS = 10;

// Iniciar sesion con nombre y contrasena. Entrega un token nuevo y cierra la sesion anterior.
async function iniciar(q) {
  const llave = base.llaveNombre(q.nombre);
  if (!llave) return { ok: false, mensaje: "Escribe tu nombre de usuario." };
  const fk = "lf:" + llave;
  const n = parseInt((await base.redis(["GET", fk])) || "0", 10);
  if (n >= MAX_INTENTOS) {
    return { ok: false, mensaje: "Demasiados intentos fallidos. Espera 10 minutos e intenta de nuevo." };
  }
  const mal = async () => {
    await base.redis(["INCR", fk]);
    await base.redis(["EXPIRE", fk, "600"]);
    return { ok: false, mensaje: "Nombre o contrasena incorrectos." };
  };
  const u = await base.leerUsuario(llave);
  if (!u) return mal();
  if (!u.ch) {
    return { ok: false, mensaje: "Esa cuenta todavia no tiene contrasena. Entra desde el telefono donde jugabas y ponle una." };
  }
  if (!igual(q.clave, u.cs, u.ch)) return mal();
  if (await base.redis(["GET", "ban:" + llave])) return { ok: false, mensaje: "Esta cuenta fue expulsada." };
  if (await base.servidorLleno(u.nombre)) return { ok: false, mensaje: base.MSG_LLENO };
  const token = crypto.randomBytes(12).toString("hex");
  u.hash = base.hashToken(token);
  await base.guardarUsuario(llave, u);
  base.olvidarAuth(llave);
  await base.redis(["DEL", fk]);
  return { ok: true, nombre: u.nombre, token: token };
}

// Poner o cambiar la contrasena de quien ya esta dentro. Si ya tenia una, pide la actual.
async function ponerClave(yo, q) {
  if (!claveBuena(q.clave)) return { ok: false, mensaje: "La contrasena debe tener entre 6 y 40 caracteres." };
  const u = await base.leerUsuario(yo.llave);
  if (u.ch && !igual(q.actual, u.cs, u.ch)) return { ok: false, mensaje: "La contrasena actual no es correcta." };
  poner(u, q.clave);
  await base.guardarUsuario(yo.llave, u);
  return { ok: true, mensaje: "Contrasena guardada. Ya puedes iniciar sesion desde cualquier telefono con tu nombre y esa contrasena." };
}

module.exports = { iniciar, ponerClave };
