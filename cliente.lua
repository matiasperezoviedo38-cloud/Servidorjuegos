-- VERSION: 2
-- NOTAS: Combate nuevo con guantes y trajes. Eliges hacia donde golpear y hacia donde cubrirte. Tienda, equipamiento y monedas. Eleccion de color rojo o azul. Voz de narrador, sonidos y musica de ambiente. Teclado arreglado.
require "import"
import "android.widget.*"
import "android.view.*"
import "android.graphics.Typeface"
import "android.text.InputType"
import "android.os.Handler"
import "android.os.Looper"
import "android.content.Context"
import "android.media.MediaPlayer"
import "org.json.JSONObject"
import "java.net.URLEncoder"

local SERVIDOR = "https://servidorjuegos.vercel.app"
local URL_SONIDOS = "https://raw.githubusercontent.com/matiasperezoviedo38-cloud/Servidorjuegos/main/sonidos/"
local prefs = service.getSharedPreferences("BoxeoPrefs", 0)
local nombre = tostring(prefs.getString("nombre", ""))
local token = tostring(prefs.getString("token", ""))
local musicaActiva = prefs.getBoolean("musica", true)

local codigoSala = nil
local ultimoEvento = -1
local claveFase = ""
local estadoPrevio = ""
local jugadoresPrevios = -1
local activo = true
local relojIniciado = false
local intervalo = 3500
local ultimoErrorRed = 0
local dlg = nil
local raiz = nil
local vSala = {}
local perfil = nil

local mostrarReglas, mostrarNombre, mostrarMenu, mostrarUnirse, mostrarTop, mostrarSala
local mostrarTienda, mostrarEquipo, listaArticulos
local consultarSala

local DIRECCIONES = {"arriba", "centro", "derecha", "izquierda", "abajo"}

local REGLAS = "Bienvenido al juego de boxeo.\n\n" ..
    "Como se juega:\n" ..
    "- Son dos luchadores por sala. Uno crea la sala y comparte el codigo. El otro se une con ese codigo.\n" ..
    "- Antes de empezar, cada uno elige su color: rojo o azul. Si el otro ya eligio uno, te queda el otro.\n" ..
    "- El anfitrion inicia la pelea.\n" ..
    "- Son 3 rounds. Cada round empieza con 30 de vida. Gana la pelea quien gane 2 rounds.\n" ..
    "- Se pelea por turnos. El que ataca elige hacia donde golpear: arriba, centro, derecha, izquierda o abajo. Despues el que defiende tiene 10 segundos para elegir hacia donde cubrirse.\n" ..
    "- Si cubres la misma direccion del golpe, recibes la mitad del dano. Si no, recibes el dano completo. A veces un golpe falla y a veces es critico.\n" ..
    "- Tus guantes definen cuanto dano haces. Tu traje reduce el dano que recibes.\n" ..
    "- Ganar una pelea en linea te da 3 monedas. Con monedas compras guantes y trajes mejores en la tienda.\n" ..
    "- Si pasas 2 minutos sin atacar en tu turno, pierdes.\n" ..
    "- La pelea dura maximo 10 minutos. Si se acaba el tiempo, gana quien tenga mas rounds. Si empatan, gana quien tenga mas vida. Si todo es igual, queda empate.\n" ..
    "- Cada victoria suma al ranking de los 5 mejores luchadores.\n\n" ..
    "Normas:\n" ..
    "- No se permiten nombres groseros ni sexuales.\n" ..
    "- El administrador puede expulsar a quien no cumpla las reglas."

local function hablar(t)
    service.asyncSpeak(t)
end

local function enc(t)
    return URLEncoder.encode(tostring(t), "UTF-8")
end

local function cad(obj, clave)
    local v = tostring(obj.optString(clave))
    if v == "null" then
        v = ""
    end
    return v
end

local function aLista(jarr)
    local t = {}
    for i = 0, jarr.length() - 1 do
        table.insert(t, jarr.getInt(i))
    end
    return t
end

local function contiene(lista, valor)
    for _, v in ipairs(lista) do
        if v == valor then
            return true
        end
    end
    return false
end

-- ===== Sonidos =====
local reproductores = {}

local function crearReproductor(archivo, volumen, bucle, empezar)
    local entrada = {listo = false, error = false, pendiente = empezar}
    local ok = pcall(function()
        local m = MediaPlayer()
        entrada.m = m
        m.setDataSource(URL_SONIDOS .. archivo)
        m.setVolume(volumen, volumen)
        m.setLooping(bucle)
        m.setOnPreparedListener(luajava.createProxy("android.media.MediaPlayer$OnPreparedListener", {
            onPrepared = function(mp)
                entrada.listo = true
                if entrada.pendiente then
                    mp.start()
                end
            end
        }))
        m.setOnErrorListener(luajava.createProxy("android.media.MediaPlayer$OnErrorListener", {
            onError = function(mp, a, b)
                entrada.error = true
                return true
            end
        }))
        m.prepareAsync()
    end)
    if not ok then
        entrada.error = true
    end
    reproductores[archivo] = entrada
    return entrada
end

local function efecto(archivo)
    pcall(function()
        local e = reproductores[archivo]
        if not e then
            crearReproductor(archivo, 0.8, false, true)
        elseif e.listo and not e.error then
            e.m.seekTo(0)
            e.m.start()
        end
    end)
end

local function precargarEfectos()
    for _, a in ipairs({"golpe.mp3", "bloqueo.mp3", "falla.mp3", "critico.mp3", "campana.mp3"}) do
        if not reproductores[a] then
            crearReproductor(a, 0.8, false, false)
        end
    end
end

local function iniciarMusica()
    if not musicaActiva then
        return
    end
    pcall(function()
        local e = reproductores["ambiente.mp3"]
        if not e then
            crearReproductor("ambiente.mp3", 0.15, true, true)
        elseif e.listo and not e.error and not e.m.isPlaying() then
            e.m.start()
        end
    end)
end

local function detenerMusica()
    pcall(function()
        local e = reproductores["ambiente.mp3"]
        if e then
            e.pendiente = false
            if e.listo and not e.error and e.m.isPlaying() then
                e.m.pause()
            end
        end
    end)
end

local function liberarSonidos()
    for k, e in pairs(reproductores) do
        pcall(function()
            e.pendiente = false
            e.m.release()
        end)
    end
    reproductores = {}
end

-- ===== Red =====
local function pedir(accion, extra, alRecibir)
    local url = SERVIDOR .. "/api?accion=" .. accion
    if nombre ~= "" then
        url = url .. "&usuario=" .. enc(nombre) .. "&token=" .. token
    end
    url = url .. (extra or "")
    Http.get(url, function(codigo, contenido)
        if not activo then
            return
        end
        if (codigo ~= 200 and codigo ~= 400) or not contenido then
            if os.time() - ultimoErrorRed > 15 then
                ultimoErrorRed = os.time()
                hablar("No pude conectar con el servidor. Revisa tu internet.")
            end
            return
        end
        local ok, obj = pcall(function() return JSONObject(tostring(contenido)) end)
        if not ok then
            hablar("El servidor respondio algo que no entiendo.")
            return
        end
        if obj.optBoolean("pausado") then
            hablar(cad(obj, "mensaje"))
            return
        end
        alRecibir(obj)
    end)
end

local function leerPerfil(obj)
    if not obj.has("perfil") then
        return
    end
    local p = obj.getJSONObject("perfil")
    local nuevo = {
        monedas = p.optInt("monedas"),
        guantes = aLista(p.getJSONArray("guantes")),
        trajes = aLista(p.getJSONArray("trajes")),
        eqG = p.optInt("eqG"),
        eqT = p.optInt("eqT"),
        catG = {},
        catT = {},
    }
    local cg = p.getJSONArray("catG")
    for i = 0, cg.length() - 1 do
        local a = cg.getJSONObject(i)
        nuevo.catG[a.getInt("id")] = {n = cad(a, "n"), d = a.optInt("d"), p = a.optInt("p"), m = cad(a, "m")}
    end
    local ct = p.getJSONArray("catT")
    for i = 0, ct.length() - 1 do
        local a = ct.getJSONObject(i)
        nuevo.catT[a.getInt("id")] = {n = cad(a, "n"), r = a.optInt("r"), p = a.optInt("p"), m = cad(a, "m")}
    end
    perfil = nuevo
end

-- ===== Piezas de pantalla =====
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
    b.setBackgroundColor(color or 0xFF2196F3)
    b.setTextColor(0xFFFFFFFF)
    margen(b, 15)
    b.onClick = function()
        accion()
    end
    raiz.addView(b)
    return b
end

local function mostrarTeclado(e)
    pcall(function()
        e.requestFocus()
        local imm = service.getSystemService(Context.INPUT_METHOD_SERVICE)
        imm.showSoftInput(e, 0)
    end)
end

local function campo(pista, numerico)
    local e = EditText(service)
    e.setHint(pista)
    e.setContentDescription(pista)
    e.setFocusable(true)
    e.setFocusableInTouchMode(true)
    if numerico then
        e.setInputType(InputType.TYPE_CLASS_NUMBER)
    end
    e.setPadding(20, 20, 20, 20)
    margen(e, 20)
    e.onClick = function()
        mostrarTeclado(e)
    end
    raiz.addView(e)
    return e
end

local function limpiar()
    raiz.removeAllViews()
    vSala = {}
end

local function guardarUsuario()
    local ed = prefs.edit()
    ed.putString("nombre", nombre)
    ed.putString("token", token)
    ed.commit()
end

local function formatoTiempo(seg)
    return math.floor(seg / 60) .. " minutos y " .. (seg % 60) .. " segundos"
end

local function espaciar(codigo)
    return (tostring(codigo):gsub("(%d)", "%1 "))
end

local function entrarSala(codigo)
    codigoSala = tostring(codigo)
    ultimoEvento = -1
    claveFase = ""
    estadoPrevio = ""
    jugadoresPrevios = -1
    intervalo = 3500
    mostrarSala()
end

-- ===== Sala y combate =====
local function colorDe(colores, jugador)
    local c = cad(colores, jugador)
    if c == "" then
        return "sin color"
    end
    return c
end

local function introCombate(lista, colores)
    local rojo, azul = nil, nil
    for _, j in ipairs(lista) do
        if cad(colores, j) == "rojo" then
            rojo = j
        else
            azul = j
        end
    end
    rojo = rojo or lista[1]
    azul = azul or lista[2]
    return "Comienza el combate de boxeo. En la esquina roja, el luchador " .. rojo ..
        ". En la esquina azul, el luchador " .. azul ..
        ". Los luchadores entran al cuadrilatero y se encuentran. El luchador rojo, " .. rojo ..
        ", camina hacia adelante, y el luchador azul, " .. azul ..
        ", se pone enfrente de el. La pelea empieza en. Tres. Dos. Uno. "
end

local function dibujarSala(s)
    if not vSala.estado then
        return
    end
    local jugadores = s.getJSONArray("jugadores")
    local lista = {}
    for i = 0, jugadores.length() - 1 do
        table.insert(lista, tostring(jugadores.getString(i)))
    end
    local colores = s.getJSONObject("colores")
    local estado = cad(s, "estado")
    local fase = cad(s, "fase")
    local anfitrion = cad(s, "anfitrion")
    local atacante = cad(s, "atacante")
    local vida = s.getJSONObject("vida")
    local rondas = s.getJSONObject("rondas")
    local soyAnfitrion = (anfitrion == nombre)
    local rival = ""
    for _, j in ipairs(lista) do
        if j ~= nombre then
            rival = j
        end
    end

    local descJug = {}
    for _, j in ipairs(lista) do
        table.insert(descJug, j .. " (" .. colorDe(colores, j) .. ")")
    end
    local resumen = "Sala " .. codigoSala .. ". Anfitrion: " .. anfitrion ..
        ".\nLuchadores: " .. table.concat(descJug, ", ") .. "."
    if estado == "esperando" then
        if #lista < 2 then
            resumen = resumen .. "\nEsperando a otro luchador. Comparte el codigo " .. codigoSala .. "."
        elseif soyAnfitrion then
            resumen = resumen .. "\nYa son dos. Elijan su color y pulsa iniciar pelea."
        else
            resumen = resumen .. "\nElige tu color. Esperando a que el anfitrion inicie la pelea."
        end
    elseif estado == "jugando" then
        resumen = resumen .. "\nRound " .. s.optInt("ronda") .. ". Tiempo restante: " ..
            formatoTiempo(s.optInt("restante")) .. "."
        for _, j in ipairs(lista) do
            resumen = resumen .. "\n" .. j .. ": vida " .. vida.optInt(j) ..
                ", rounds ganados " .. rondas.optInt(j) .. "."
        end
        if fase == "ataque" then
            resumen = resumen .. "\nAtaca " .. atacante .. "."
        else
            resumen = resumen .. "\n" .. atacante .. " lanzo un golpe. " ..
                (atacante == nombre and ("Esperando la defensa de " .. rival .. ".")
                    or ("Elige hacia donde cubrirte. Te quedan " .. s.optInt("restDef") .. " segundos."))
        end
    else
        local ganador = cad(s, "ganador")
        if ganador == "empate" then
            resumen = resumen .. "\nLa pelea termino en empate."
        else
            resumen = resumen .. "\nLa pelea termino. Ganador: " .. ganador .. "."
        end
        resumen = resumen .. "\n" .. cad(s, "motivo")
        if s.optInt("premio") > 0 and ganador == nombre then
            resumen = resumen .. "\nGanaste " .. s.optInt("premio") .. " monedas."
        end
    end
    if vSala.ultimoResumen ~= resumen then
        vSala.ultimoResumen = resumen
        vSala.estado.setText(resumen)
    end

    local eventos = s.getJSONArray("eventos")
    local ne = s.optInt("ne")
    local lineas = {}
    local nuevos = {}
    local sonidoNuevo = ""
    for i = 0, eventos.length() - 1 do
        local e = eventos.getJSONObject(i)
        local id = e.getInt("id")
        local t = tostring(e.getString("t"))
        table.insert(lineas, t)
        if ultimoEvento >= 0 and id > ultimoEvento then
            table.insert(nuevos, t)
            local sn = cad(e, "s")
            if sn ~= "" then
                sonidoNuevo = sn
            end
        end
    end
    local verLineas = {}
    for i = math.max(1, #lineas - 5), #lineas do
        table.insert(verLineas, lineas[i])
    end
    local textoEventos = table.concat(verLineas, "\n")
    if vSala.ultimoEventos ~= textoEventos then
        vSala.ultimoEventos = textoEventos
        vSala.eventos.setText(textoEventos)
    end
    ultimoEvento = ne

    local aviso = ""
    local esIntro = (estadoPrevio == "esperando" and estado == "jugando")
    if esIntro then
        aviso = introCombate(lista, colores) .. "Round 1. Pelea! "
        iniciarMusica()
        efecto("campana.mp3")
    else
        aviso = table.concat(nuevos, " ")
        if sonidoNuevo ~= "" then
            efecto(sonidoNuevo .. ".mp3")
        end
    end
    if estado == "jugando" and estadoPrevio == "" then
        iniciarMusica()
    end
    if estado == "terminada" and estadoPrevio == "jugando" then
        detenerMusica()
    end
    if jugadoresPrevios >= 0 and #lista > jugadoresPrevios and estado == "esperando" then
        aviso = aviso .. " Se unio " .. lista[#lista] .. "."
    end
    jugadoresPrevios = #lista
    estadoPrevio = estado

    local clave = estado .. fase .. atacante .. ne
    if estado == "jugando" and clave ~= claveFase then
        if fase == "ataque" and atacante == nombre then
            aviso = aviso .. " Te toca atacar. Elige hacia donde golpear."
        elseif fase == "ataque" then
            aviso = aviso .. " Ataca " .. atacante .. ". Preparate para cubrirte."
        elseif fase == "defensa" and atacante ~= nombre then
            aviso = aviso .. " Te atacan! Elige hacia donde cubrirte. Tienes " .. s.optInt("restDef") .. " segundos."
        elseif fase == "defensa" then
            aviso = aviso .. " Golpe lanzado. Esperando la defensa de " .. rival .. "."
        end
    end
    claveFase = clave
    if aviso ~= "" then
        hablar(aviso)
    end

    if estado == "jugando" then
        intervalo = 2000
    else
        intervalo = 3500
    end

    local esperando = (estado == "esperando")
    for _, b in ipairs(vSala.colorBotones) do
        b.setVisibility(esperando and View.VISIBLE or View.GONE)
    end
    if esperando and soyAnfitrion and #lista == 2 then
        vSala.iniciar.setVisibility(View.VISIBLE)
    else
        vSala.iniciar.setVisibility(View.GONE)
    end
    local puedoAtacar = (estado == "jugando" and fase == "ataque" and atacante == nombre)
    local puedoDefender = (estado == "jugando" and fase == "defensa" and atacante ~= nombre)
    for _, b in ipairs(vSala.botonesAtaque) do
        b.setVisibility(puedoAtacar and View.VISIBLE or View.GONE)
    end
    for _, b in ipairs(vSala.botonesDefensa) do
        b.setVisibility(puedoDefender and View.VISIBLE or View.GONE)
    end
end

consultarSala = function()
    if not codigoSala or not vSala.estado then
        return
    end
    pedir("sala", "&codigo=" .. codigoSala, function(obj)
        if obj.optBoolean("sinsala") then
            hablar("La sala ya no existe.")
            detenerMusica()
            mostrarMenu()
            return
        end
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        dibujarSala(obj.getJSONObject("sala"))
    end)
end

local function accionSala(accion, extra)
    pedir(accion, "&codigo=" .. codigoSala .. (extra or ""), function(obj)
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        dibujarSala(obj.getJSONObject("sala"))
    end)
end

local handler = Handler(Looper.getMainLooper())

local function programarReloj()
    if relojIniciado then
        return
    end
    relojIniciado = true
    pcall(function()
        local tarea
        tarea = luajava.createProxy("java.lang.Runnable", {
            run = function()
                if not activo then
                    return
                end
                consultarSala()
                handler.postDelayed(tarea, intervalo)
            end
        })
        handler.postDelayed(tarea, intervalo)
    end)
end

mostrarSala = function()
    limpiar()
    texto("Sala " .. codigoSala, 22, true, 0xFF2196F3)
    vSala.estado = texto("Cargando la sala...", 16)
    vSala.eventos = texto("", 14, false, 0xFF444444)
    vSala.colorBotones = {}
    table.insert(vSala.colorBotones, boton("Elegir color rojo", "Elegir el color rojo", 0xFFC62828, function()
        accionSala("color", "&c=rojo")
    end))
    table.insert(vSala.colorBotones, boton("Elegir color azul", "Elegir el color azul", 0xFF1565C0, function()
        accionSala("color", "&c=azul")
    end))
    vSala.iniciar = boton("Iniciar pelea", "Iniciar la pelea", 0xFF4CAF50, function()
        accionSala("iniciar")
    end)
    vSala.botonesAtaque = {}
    for _, d in ipairs(DIRECCIONES) do
        table.insert(vSala.botonesAtaque, boton("Golpear " .. d, "Golpear hacia " .. d, 0xFFFF9800, function()
            accionSala("atacar", "&dir=" .. d)
        end))
    end
    vSala.botonesDefensa = {}
    for _, d in ipairs(DIRECCIONES) do
        table.insert(vSala.botonesDefensa, boton("Cubrir " .. d, "Cubrirte hacia " .. d, 0xFF6A1B9A, function()
            accionSala("defender", "&dir=" .. d)
        end))
    end
    boton("Actualizar", "Actualizar la sala", 0xFF2196F3, function()
        consultarSala()
    end)
    boton("Cerrar y dejar la sala en segundo plano", "Cerrar el juego pero dejar tu sala abierta", 0xFF757575, function()
        hablar("Cerrado. Tu sala sigue abierta. Al volver, regresas a ella.")
        dlg.dismiss()
    end)
    boton("Salir de la sala", "Salir de la sala y volver al menu", 0xFFD32F2F, function()
        pedir("salir", "&codigo=" .. codigoSala, function(obj)
            hablar("Saliste de la sala.")
            detenerMusica()
            mostrarMenu()
        end)
    end)
    vSala.iniciar.setVisibility(View.GONE)
    for _, b in ipairs(vSala.colorBotones) do
        b.setVisibility(View.GONE)
    end
    for _, b in ipairs(vSala.botonesAtaque) do
        b.setVisibility(View.GONE)
    end
    for _, b in ipairs(vSala.botonesDefensa) do
        b.setVisibility(View.GONE)
    end
    precargarEfectos()
    programarReloj()
    consultarSala()
end

-- ===== Tienda y equipamiento =====
local function textoArticulo(tipo, a)
    if tipo == "g" then
        return a.n .. ". Dano " .. a.d .. " por golpe. Material: " .. a.m .. ". Precio: " .. a.p .. " monedas."
    end
    return a.n .. ". Reduce " .. a.r .. " por ciento del dano. Material: " .. a.m .. ". Precio: " .. a.p .. " monedas."
end

local function detalleArticulo(tipo, id, esCompra)
    limpiar()
    local cat = (tipo == "g") and perfil.catG or perfil.catT
    local a = cat[id]
    texto(esCompra and "Comprar" or "Equipar", 22, true, 0xFF2196F3)
    texto(textoArticulo(tipo, a), 16)
    if esCompra then
        texto("Tienes " .. perfil.monedas .. " monedas. Quieres comprarlo?", 16)
    else
        texto("Quieres equiparlo?", 16)
    end
    boton("Si", esCompra and "Si, comprar" or "Si, equipar", 0xFF4CAF50, function()
        pedir(esCompra and "comprar" or "equipar", "&tipo=" .. tipo .. "&id=" .. id, function(obj)
            hablar(cad(obj, "mensaje"))
            if obj.optBoolean("ok") then
                leerPerfil(obj)
            end
            listaArticulos(tipo, esCompra)
        end)
    end)
    boton("No", "No, volver a la lista", 0xFFD32F2F, function()
        listaArticulos(tipo, esCompra)
    end)
end

listaArticulos = function(tipo, esTienda)
    limpiar()
    local titulo = esTienda and "Tienda de " or "Equipamiento de "
    titulo = titulo .. ((tipo == "g") and "guantes de boxeo" or "traje de defensa")
    texto(titulo, 22, true, 0xFF2196F3)
    texto("Tus monedas del luchador: " .. perfil.monedas, 16)
    local
