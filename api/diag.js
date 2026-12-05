const r = {};
try {
  require("../lib/base.js");
  r.base = "ok";
} catch (e) {
  r.base = String(e && e.message).slice(0, 300);
}
try {
  require("../lib/chat.js");
  r.chat = "ok";
} catch (e) {
  r.chat = String(e && e.message).slice(0, 300);
}
try {
  require("./index.js");
  r.index = "ok";
} catch (e) {
  r.index = String(e && e.message).slice(0, 300);
}
r.node = process.version;

module.exports = (req, res) => {
  res.status(200).json(r);
};
