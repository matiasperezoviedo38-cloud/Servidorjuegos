module.exports = (req, res) => {
  const r = {};
  for (const f of ["../lib/base.js", "../lib/chat.js", "./index.js"]) {
    try {
      require(f);
      r[f] = "ok";
    } catch (e) {
      r[f] = String(e && e.message).slice(0, 300);
    }
  }
  r.node = process.version;
  res.status(200).json(r);
};
