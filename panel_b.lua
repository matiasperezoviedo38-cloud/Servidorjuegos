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
    boton("Pedir cambio de nombre", nil, NA, function()
      confirmar("Pedirle a " .. nom .. " que elija un nombre nuevo?", function()
        hacer("adm_pedirnombre", "&nombre=" .. enc(nom), volver)
      end)
    end)
    boton("Ver su conversacion", nil, AZ, function()
      if EXT.conversacion then
        EXT.conversacion(nom)
      else
        hablar("Todavia cargando. Intenta otra vez en un momento.")
      end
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
    local sn = o.optInt("sopnuevos")
    boton("Mensajes de jugadores" .. (sn > 0 and (". Nuevos: " .. sn) or ""), nil, sn > 0 and VE or AZ, function()
      if EXT.soporte then
        EXT.soporte()
      else
        hablar("Todavia cargando. Intenta otra vez en un momento.")
      end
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
EXT.api = {pedir = pedir, texto = texto, boton = boton, limpiar = limpiar, ventanaTexto = ventanaTexto,
  hablar = hablar, cad = cad, enc = enc, hacer = hacer, AZ = AZ, VE = VE, NA = NA, RO = RO, GR = GR,
  menu = function() menuPrincipal() end, usuario = function(n) pantallaUsuario(n) end}
Http.get("https://raw.githubusercontent.com/matiasperezoviedo38-cloud/Servidorjuegos/main/panel_soporte.lua?t=" .. os.time(), function(codigo, contenido)
  local c = contenido and tostring(contenido) or ""
  if codigo == 200 and #c > 100 then
    local f = (loadstring or load)(c)
    if f then
      pcall(function() f()(EXT, EXT.api) end)
    end
  end
end)
abrir()
