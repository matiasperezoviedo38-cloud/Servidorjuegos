const crypto = require("crypto");

const SAL = process.env.SAL || "cambia-esta-sal-por-algo-largo-y-secreto";

function numeroSecreto(partida) {
  const hash = crypto.createHash("sha256").update(partida + SAL).digest();
  return (hash.readUInt32BE(0) % 100) + 1;
}

module.exports = (req, res) => {
  res.setHeader("Content-Type", "application/json; charset=utf-8");
  const q = req.query || {};

  if (q.accion === "nuevo") {
    const partida = crypto.randomBytes(6).toString("hex");
    return res.status(200).json({
      ok: true,
      partida: partida,
      mensaje: "Nueva partida. Estoy pensando un numero del 1 al 100.",
    });
  }

  if (q.accion === "adivinar") {
    const partida = String(q.partida || "");
    const numero = parseInt(q.numero, 10);

    if (!partida || isNaN(numero)) {
      return res.status(400).json({ ok: false, mensaje: "Faltan datos." });
    }
    if (numero < 1 || numero > 100) {
      return res
        .status(200)
        .json({ ok: false, mensaje: "El numero debe estar entre 1 y 100." });
    }

    const secreto = numeroSecreto(partida);
    if (numero === secreto) {
      return res.status(200).json({
        ok: true,
        resultado: "correcto",
        mensaje: "Correcto, era el " + secreto + ".",
      });
    }
    if (numero < secreto) {
      return res.status(200).json({
        ok: true,
        resultado: "mas_alto",
        mensaje: "El " + numero + " es muy bajo. Prueba con uno mas alto.",
      });
    }
    return res.status(200).json({
      ok: true,
      resultado: "mas_bajo",
      mensaje: "El " + numero + " es muy alto. Prueba con uno mas bajo.",
    });
  }

  return res
    .status(200)
    .json({ ok: true, mensaje: "El servidor esta funcionando." });
};
