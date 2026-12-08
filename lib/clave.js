const crypto = require("crypto");

function claveBuena(c) {
  const s = String(c || "");
  return s.length >= 6 && s.length <= 40;
}

function hashClave(clave, sal) {
  return crypto.scryptSync(String(clave), String(sal), 32).toString("hex");
}

function igual(clave, sal, hash) {
  if (!sal || !hash) return false;
  const a = Buffer.from(hashClave(clave, sal), "hex");
  const b = Buffer.from(String(hash), "hex");
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

// Guarda la clave dentro del objeto del usuario (con su propia sal).
function poner(u, clave) {
  u.cs = crypto.randomBytes(8).toString("hex");
  u.ch = hashClave(clave, u.cs);
}

module.exports = { claveBuena, hashClave, igual, poner };
