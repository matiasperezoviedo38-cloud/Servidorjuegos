require "import"
import "android.widget.*"
import "android.view.*"
import "android.graphics.Typeface"
import "android.text.InputType"
import "android.content.Context"
import "org.json.JSONObject"
import "java.net.URLEncoder"
local AZ, VE, NA, RO, GR = 0xFF2196F3, 0xFF2E7D32, 0xFFF57C00, 0xFFD32F2F, 0xFF757575
local SERVIDOR = "https://servidorjuegos.vercel.app"
local clave = ""
local dlg = nil
local raiz = nil
local activo = true
local ultimaLista = {pag = 0, buscar = ""}
local NOM_G = {
  "Guantes de cuero basicos", "Guantes de medias", "Guantes de bolsas", "Guantes de lona",
  "Guantes de cuero reforzado", "Guantes de rayos", "Guantes de fuego", "Guantes de hielo",
  "Guantes de trueno", "Guantes de diamante", "Guantes de campeon", "Guantes legendarios",
}
local NOM_T = {
  "Camiseta basica", "Sudadera", "Peto de cuero", "Peto reforzado",
  "Casco y peto", "Armadura ligera", "Armadura de campeon", "Traje legendario",
}
local pantallaEntrada, menuPrincipal, pantallaUsuarios, pantallaUsuario
local EXT = {}
local function hablar(t)
  service.asyncSpeak(t)
end
local function enc(t)
  return URLEncoder.encode(tostring(t), "UTF-8")
end
local function cad(obj, k)
  local v = tostring(obj.optString(k))
  if v == "null" then
    v = ""
  end
  return v
end
local function unir(jarr)
  local t = {}
  for i = 0, jarr.length() - 1 do
    table.insert(t, tostring(jarr.getString(i)))
  end
  if #t == 0 then
    return "ninguno"
  end
  return table.concat(t, ", ")
end
local function tiempoMin(m)
  if m < 1 then
    return "menos de un minuto"
  elseif m < 60 then
    return m .. " minutos"
  elseif m < 1440 then
    return math.floor(m / 60) .. " horas"
  end
  return math.floor(m / 1440) .. " dias"
end
local function margen(vista, abajo)
  local p = LinearLayout.LayoutParams(-1, -2)
  p.setMargins(0, 0, 0, abajo or 15)
  vista.setLayoutParams(p)
end
local function texto(contenido, tam, negrita, color)
  local t = TextView(service)
  t.setText(contenido)
  t.setTextSize(tam or 16)
  t.setTextColor(color or 0xFF000000)
  if negrita then
    t.setTypeface(Typeface.DEFAULT_BOLD)
  end
  margen(t, 15)
  raiz.addView(t)
  return t
end
local function boton(etiqueta, descripcion, color, accion)
  local b = Button(service)
  b.setText(etiqueta)
  b.setContentDescription(descripcion or etiqueta)
  b.setTextSize(16)
  b.setBackgroundColor(color or AZ)
  b.setTextColor(0xFFFFFFFF)
  margen(b, 15)
  b.onClick = function()
    accion()
  end
  raiz.addView(b)
  return b
end
local atras
local function limpiar()
  raiz.removeAllViews()
end
local function menuOpciones(titulo, opciones, textoCancelar)
  local layout = LinearLayout(service)
  layout.setOrientation(LinearLayout.VERTICAL)
  layout.setPadding(30, 30, 30, 30)
  layout.setBackgroundColor(0xFFFFFFFF)
  local t = TextView(service)
  t.setText(titulo)
  t.setTextSize(18)
  t.setTextColor(0xFF000000)
  layout.addView(t)
  local d = LuaDialog(service)
  for _, op in ipairs(opciones) do
    local b = Button(service)
    b.setText(op[1])
    b.onClick = function()
      d.dismiss()
      op[2]()
    end
    layout.addView(b)
  end
  local c = Button(service)
  c.setText(textoCancelar or "Cancelar")
  c.onClick = function()
    d.dismiss()
  end
  layout.addView(c)
  local sv = ScrollView(service)
  sv.addView(layout)
  d.setView(sv)
  d.show()
  hablar(titulo)
end
atras = function()
  boton("Atras", nil, GR, function()
    menuPrincipal()
  end)
end
local function confirmar(titulo, alSi)
  menuOpciones(titulo, {{"Si, continuar", alSi}}, "No, cancelar")
end
local function ventanaTexto(titulo, pista, numerico, alAceptar)
  local layout = LinearLayout(service)
  layout.setOrientation(LinearLayout.VERTICAL)
  layout.setPadding(30, 30, 30, 30)
  layout.setBackgroundColor(0xFFFFFFFF)
  local t = TextView(service)
  t.setText(titulo)
  t.setTextSize(18)
  t.setTextColor(0xFF000000)
  layout.addView(t)
  local e = EditText(service)
  e.setHint(pista)
  e.setContentDescription(pista)
  e.setFocusable(true)
  e.setFocusableInTouchMode(true)
  if numerico then
    e.setInputType(InputType.TYPE_CLASS_NUMBER)
  end
  layout.addView(e)
  local bOk = Button(service)
  bOk.setText("Aceptar")
  layout.addView(bOk)
  local bNo = Button(service)
  bNo.setText("Cancelar")
  layout.addView(bNo)
  local d = LuaDialog(service)
  d.setView(layout)
  bOk.onClick = function()
    local v = tostring(e.getText())
    d.dismiss()
    alAceptar(v)
  end
  bNo.onClick = function()
    d.dismiss()
  end
  d.show()
  hablar(titulo .. ". Toca dos veces el cuadro para escribir.")
end
local function pedir(accion, extra, alRecibir)
  local url = SERVIDOR .. "/api?accion=" .. accion .. "&clave=" .. enc(clave) .. (extra or "")
  Http.get(url, function(codigo, contenido)
    if not activo then
      return
    end
    if (codigo ~= 200 and codigo ~= 400) or not contenido then
      hablar("No pude conectar con el servidor. Revisa tu internet.")
      return
    end
    local ok, obj = pcall(function() return JSONObject(tostring(contenido)) end)
    if not ok then
      hablar("Respuesta rara del servidor.")
      return
    end
    if not obj.optBoolean("ok") then
      local m = cad(obj, "mensaje")
      hablar(m)
      if string.find(m, "^Clave") or string.find(m, "^Demasiados") then
        clave = ""
        pantallaEntrada()
      end
      return
    end
    local ok2, e = pcall(alRecibir, obj)
    if not ok2 then
      hablar("Error. " .. tostring(e))
    end
  end)
end
local function hacer(accion, extra, volver)
  pedir(accion, extra, function(o)
    hablar(cad(o, "mensaje"))
    if volver then
      volver()
    end
  end)
end
pantallaEntrada = function()
  limpiar()
  texto("Panel de administracion del juego de boxeo", 20, true)
  texto("Escribe tu clave. No se guarda en el telefono.", 16)
  boton("Escribir mi clave", nil, AZ, function()
    ventanaTexto("Clave de administrador", "Escribe la clave", false, function(v)
      clave = (tostring(v):gsub("^%s*(.-)%s*$", "%1"))
      pedir("adm_entrar", "", function(o)
        hablar(cad(o, "mensaje"))
        menuPrincipal()
      end)
    end)
  end)
  boton("Salir", nil, RO, function()
    dlg.dismiss()
  end)
end
local function pantallaPremios()
  limpiar()
  texto("Premios del top 5 de la semana", 20, true)
  texto("El top se paga solo el domingo a las 11:59 pm, hora de Venezuela.", 16)
  boton("Cambiar los premios", nil, AZ, function()
    ventanaTexto("Premio del primer lugar en monedas", "Monedas", true, function(a)
      ventanaTexto("Premio del segundo lugar", "Monedas", true, function(b)
        ventanaTexto("Premio del tercer lugar", "Monedas", true, function(c)
          hacer("adm_premios", "&p1=" .. enc(a) .. "&p2=" .. enc(b) .. "&p3=" .. enc(c), nil)
        end)
      end)
    end)
  end)
  boton("Cerrar la semana ahora", nil, NA, function()
    confirmar("Pagar premios y reiniciar el top?", function()
      hacer("adm_cerrarsemana", "", nil)
    end)
  end)
  boton("Atras", nil, GR, function()
    menuPrincipal()
  end)
end
local function pantallaCambiarClave()
  ventanaTexto("Clave nueva, minimo 8 letras o numeros", "Clave nueva", false, function(a)
    local nueva = (tostring(a):gsub("^%s*(.-)%s*$", "%1"))
    ventanaTexto("Repite la clave nueva", "Repite la clave", false, function(b)
      local rep = (tostring(b):gsub("^%s*(.-)%s*$", "%1"))
      if nueva ~= rep then
        hablar("No son iguales. No se cambio nada.")
        return
      end
      pedir("adm_cambiarclave", "&nueva=" .. enc(nueva), function(o)
        clave = nueva
        hablar(cad(o, "mensaje"))
      end)
    end)
  end)
end
local function listaSimple(accion, titulo, vacio, armar)
  pedir(accion, "", function(o)
    limpiar()
    texto(titulo, 20, true)
    local l = o.getJSONArray("lista")
    if l.length() == 0 then
      texto(vacio, 16)
    end
    for i = 0, l.length() - 1 do
      armar(l, i)
    end
    atras()
    hablar(titulo)
  end)
end
local function pantallaAdvertencias()
  listaSimple("adm_advertencias", "Advertencias enviadas", "No hay advertencias.", function(l, i)
    local x = l.getJSONObject(i)
    local n = cad(x, "n")
    local estado = x.optBoolean("vencida") and "plazo vencido, decide si expulsar" or ("faltan " .. x.optInt("horas") .. " horas")
    local et = n .. ": " .. cad(x, "t") .. ". " .. estado
    boton(et, nil, NA, function()
      pantallaUsuario(n)
    end)
  end)
end
local function pantallaExpulsados()
  pedir("adm_expulsados", "", function(o)
    limpiar()
    texto("Usuarios expulsados", 20, true)
    local l = o.getJSONArray("lista")
    if l.length() == 0 then
      texto("No hay usuarios expulsados.", 16)
    end
    for i = 0, l.length() - 1 do
      local n = tostring(l.getString(i))
      boton(n, nil, RO, function()
        pantallaUsuario(n)
      end)
    end
    atras()
    hablar("Usuarios expulsados")
  end)
end
local function pantallaRegistro()
  listaSimple("adm_registro", "Registro de acciones del administrador", "Todavia no hay acciones.", function(l, i)
    local x = l.getJSONObject(i)
    texto(cad(x, "cuando") .. ". " .. cad(x, "a") .. ". " .. cad(x, "d"), 16)
  end)
end
local function pantallaSalas()
  pedir("adm_salas", "", function(o)
    limpiar()
    texto("Salas activas", 20, true)
    local l = o.getJSONArray("salas")
    if l.length() == 0 then
      texto("No hay salas ahora mismo.", 16)
    end
    for i = 0, l.length() - 1 do
      local s = l.getJSONObject(i)
      local cod = cad(s, "codigo")
      local js = s.getJSONArray("jugadores")
      local et = "Sala " .. cod .. ", " .. cad(s, "estado") .. ", " .. unir(js)
      if s.optBoolean("bot") then
        et = et .. ", contra bot"
      end
      boton(et, et .. ". Toca para borrarla.", AZ, function()
        confirmar("Borrar la sala " .. cod .. "?", function()
          hacer("adm_borrarsala", "&codigo=" .. enc(cod), pantallaSalas)
        end)
      end)
    end
    atras()
    hablar("Salas activas")
  end)
end
