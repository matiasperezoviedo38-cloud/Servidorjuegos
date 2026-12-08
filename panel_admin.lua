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
local function listaObjetos(nom, tipo, modo)
  local nombres = tipo == "g" and NOM_G or NOM_T
  local ops = {}
  for i, n in ipairs(nombres) do
    if not (modo == "quitar" and i == 1) then
      table.insert(ops, {n, function()
        hacer("adm_objeto", "&nombre=" .. enc(nom) .. "&tipo=" .. tipo .. "&id=" .. (i - 1) .. "&modo=" .. modo, function()
          pantallaUsuario(nom)
        end)
      end})
    end
  end
  menuOpciones(modo == "quitar" and "Que objeto le quitas?" or "Que objeto le das?", ops)
end
local function elegirObjeto(nom, modo)
  menuOpciones("Tipo de objeto", {
    {"Guantes", function() listaObjetos(nom, "g", modo) end},
    {"Trajes", function() listaObjetos(nom, "t", modo) end},
  })
end
pantallaUsuario = function(n)
  pedir("adm_usuario", "&nombre=" .. enc(n), function(o)
    limpiar()
    local nom = cad(o, "nombre")
    local volver = function()
      pantallaUsuario(nom)
    end
    texto("Usuario: " .. nom, 20, true)
    texto("Monedas: " .. o.optInt("monedas"), 16)
    texto("Victorias: " .. o.optInt("victorias"), 16)
    local visto = o.optInt("visto")
    if o.optBoolean("conectado") then
      texto("Esta conectado ahora.", 16, true, VE)
    elseif visto >= 0 then
      texto("Desconectado. Visto hace " .. tiempoMin(visto) .. ".", 16)
    else
      texto("Desconectado. Sin actividad registrada.", 16)
    end
    local expulsado = o.optBoolean("expulsado")
    if expulsado then
      local mot = cad(o, "motivo")
      texto("EXPULSADO" .. (mot ~= "" and (". Motivo: " .. mot) or "."), 16, true, RO)
    end
    texto("Guantes: " .. unir(o.getJSONArray("guantes")), 16)
    texto("Trajes: " .. unir(o.getJSONArray("trajes")), 16)
    texto(o.optBoolean("tieneClave") and "Tiene contrasena." or "No tiene contrasena.", 16)
    boton("Dar monedas", nil, VE, function()
      ventanaTexto("Cuantas monedas le das?", "Monedas", true, function(v)
        hacer("adm_monedas", "&nombre=" .. enc(nom) .. "&modo=sumar&cantidad=" .. enc(v), volver)
      end)
    end)
    boton("Quitar monedas", nil, NA, function()
      ventanaTexto("Cuantas monedas le quitas?", "Monedas", true, function(v)
        hacer("adm_monedas", "&nombre=" .. enc(nom) .. "&modo=sumar&cantidad=-" .. enc(v), volver)
      end)
    end)
    boton("Dejar sus monedas en una cantidad", nil, AZ, function()
      ventanaTexto("Cuantas monedas va a tener?", "Monedas", true, function(v)
        hacer("adm_monedas", "&nombre=" .. enc(nom) .. "&modo=fijar&cantidad=" .. enc(v), volver)
      end)
    end)
    boton("Borrar sus victorias", nil, NA, function()
      confirmar("Borrar todas las victorias de " .. nom .. "?", function()
        hacer("adm_victorias", "&nombre=" .. enc(nom), volver)
      end)
    end)
    boton("Dar un objeto", nil, VE, function()
      elegirObjeto(nom, "dar")
    end)
    boton("Quitar un objeto", nil, NA, function()
      elegirObjeto(nom, "quitar")
    end)
    boton("Advertir", nil, NA, function()
      ventanaTexto("Escribe el motivo de la advertencia", "Motivo", false, function(v)
        hacer("adm_advertir", "&nombre=" .. enc(nom) .. "&texto=" .. enc(v), volver)
      end)
    end)
    if expulsado then
      boton("Perdonar", nil, VE, function()
        confirmar("Perdonar a " .. nom .. "?", function()
          hacer("adm_perdonar", "&nombre=" .. enc(nom), volver)
        end)
      end)
    else
      boton("Expulsar", nil, RO, function()
        confirmar("Expulsar a " .. nom .. "?", function()
          ventanaTexto("Motivo de la expulsion", "Motivo", false, function(v)
            hacer("adm_expulsar", "&nombre=" .. enc(nom) .. "&motivo=" .. enc(v), volver)
          end)
        end)
      end)
    end
    boton("Ponerle una contrasena nueva", nil, NA, function()
      ventanaTexto("Contrasena nueva para " .. nom .. ", de 6 a 40 caracteres", "Contrasena", false, function(v)
        hacer("adm_ponerclave", "&nombre=" .. enc(nom) .. "&clavenueva=" .. enc(v), volver)
      end)
    end)
    boton("Borrar la cuenta para siempre", nil, RO, function()
      confirmar("Borrar la cuenta de " .. nom .. " para siempre? Se pierde todo y el nombre queda libre.", function()
        confirmar("Seguro? Esto no se puede deshacer.", function()
          hacer("adm_borrarcuenta", "&nombre=" .. enc(nom), function()
            pantallaUsuarios(0, "")
          end)
        end)
      end)
    end)
    boton("Atras", nil, GR, function()
      pantallaUsuarios(ultimaLista.pag, ultimaLista.buscar)
    end)
    hablar("Usuario " .. nom)
  end)
end
pantallaUsuarios = function(pag, buscar)
  ultimaLista = {pag = pag, buscar = buscar}
  pedir("adm_usuarios", "&pagina=" .. pag .. "&buscar=" .. enc(buscar), function(o)
    limpiar()
    local total = o.optInt("total")
    local paginas = math.max(1, math.ceil(total / 15))
    texto("Usuarios registrados", 20, true)
    local t = "Hay " .. total .. " usuarios"
    if buscar ~= "" then
      t = t .. " que coinciden con " .. buscar
    end
    texto(t .. ". Pagina " .. (pag + 1) .. " de " .. paginas .. ".", 16)
    local l = o.getJSONArray("usuarios")
    for i = 0, l.length() - 1 do
      local u = l.getJSONObject(i)
      local n = cad(u, "n")
      local et = n .. (u.optBoolean("en") and ", conectado" or ", desconectado") .. (u.optBoolean("ban") and ", expulsado" or "")
      boton(et, nil, u.optBoolean("en") and VE or AZ, function()
        pantallaUsuario(n)
      end)
    end
    boton("Buscar por nombre", nil, AZ, function()
      ventanaTexto("Nombre o parte del nombre", "Nombre", false, function(v)
        pantallaUsuarios(0, (tostring(v):gsub("^%s*(.-)%s*$", "%1")))
      end)
    end)
    if buscar ~= "" then
      boton("Quitar la busqueda", nil, GR, function()
        pantallaUsuarios(0, "")
      end)
    end
    if pag + 1 < paginas then
      boton("Pagina siguiente", nil, AZ, function()
        pantallaUsuarios(pag + 1, buscar)
      end)
    end
    if pag > 0 then
      boton("Pagina anterior", nil, AZ, function()
        pantallaUsuarios(pag - 1, buscar)
      end)
    end
    atras()
    hablar("Pagina " .. (pag + 1) .. " de " .. paginas)
  end)
end
local function cambiarLimite()
  ventanaTexto("Maximo de jugadores conectados a la vez, de 5 a 10000", "Numero", true, function(v)
    hacer("adm_limite", "&valor=" .. enc(v), menuPrincipal)
  end)
end
menuPrincipal = function()
  pedir("adm_resumen", "", function(o)
    limpiar()
    local con = o.optInt("conectados")
    local reg = o.optInt("registrados")
    local pausado = o.optBoolean("pausado")
    texto("Panel de administracion", 20, true)
    boton("Conectados: " .. con .. ". Registrados: " .. reg .. ". Toca para actualizar.",
      "Usuarios conectados " .. con .. ". Usuarios registrados " .. reg .. ". Toca para actualizar.",
      VE, function()
        menuPrincipal()
      end)
    texto("Activos en las ultimas 24 horas: " .. o.optInt("activosHoy"), 16)
    texto("Peleas de hoy: " .. o.optInt("peleasHoy"), 16)
    texto("Registros nuevos hoy: " .. o.optInt("nuevosHoy"), 16)
    texto("Expulsados: " .. o.optInt("expulsados"), 16)
    texto("Limite de jugadores conectados: " .. o.optInt("limite"), 16)
    texto(pausado and "El servidor esta PAUSADO." or "El servidor esta funcionando.", 16, true, pausado and RO or VE)
    boton("Usuarios registrados", nil, AZ, function()
      pantallaUsuarios(0, "")
    end)
    boton("Advertencias", nil, AZ, pantallaAdvertencias)
    boton("Expulsados", nil, AZ, pantallaExpulsados)
    boton("Salas activas", nil, AZ, pantallaSalas)
    boton("Premios del top 5", nil, AZ, pantallaPremios)
    boton("Limite de jugadores", nil, AZ, cambiarLimite)
    boton("Registro de acciones", nil, AZ, pantallaRegistro)
    if pausado then
      boton("Reanudar el servidor", nil, VE, function()
        confirmar("Reanudar el servidor?", function()
          hacer("adm_pausa", "&valor=0", menuPrincipal)
        end)
      end)
    else
      boton("Pausar el servidor", nil, NA, function()
        confirmar("Pausar el servidor? Nadie podra jugar.", function()
          hacer("adm_pausa", "&valor=1", menuPrincipal)
        end)
      end)
    end
    boton("Vaciar el chat mundial", nil, NA, function()
      confirmar("Borrar todo el chat mundial?", function()
        hacer("adm_vaciarchat", "", nil)
      end)
    end)
    boton("Cambiar mi clave", nil, GR, pantallaCambiarClave)
    boton("Salir del panel", nil, RO, function()
      hablar("Saliendo del panel")
      dlg.dismiss()
    end)
    hablar("Conectados " .. con .. ". Registrados " .. reg .. ".")
  end)
end
local function abrir()
  raiz = LinearLayout(service)
  raiz.setOrientation(LinearLayout.VERTICAL)
  raiz.setPadding(30, 30, 30, 30)
  raiz.setBackgroundColor(0xFFFFFFFF)
  local scroll = ScrollView(service)
  scroll.addView(raiz)
  dlg = LuaDialog(service)
  dlg.setView(scroll)
  pcall(function()
    local w = dlg.getWindow()
    w.clearFlags(WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE)
    w.clearFlags(WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM)
    w.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE)
  end)
  dlg.setOnDismissListener(function()
    activo = false
    clave = ""
  end)
  dlg.show()
  hablar("Panel de administracion")
  pantallaEntrada()
end
abrir()
