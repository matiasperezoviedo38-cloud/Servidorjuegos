-- VERSION: 1
-- NOTAS: Primera version del juego de boxeo. Salas privadas con codigo, ruleta de 10 armas, 3 rounds de 50 de vida y top 5.
require "import"
import "android.widget.*"
import "android.view.*"
import "android.graphics.Typeface"
import "android.text.InputType"
import "android.os.Handler"
import "android.os.Looper"
import "org.json.JSONObject"
import "java.net.URLEncoder"

local SERVIDOR = "https://servidorjuegos.vercel.app"
local prefs = service.getSharedPreferences("BoxeoPrefs", 0)
local nombre = tostring(prefs.getString("nombre", ""))
local token = tostring(prefs.getString("token", ""))

local codigoSala = nil
local ultimoEvento = -1
local turnoPrevio = ""
local jugadoresPrevios = -1
local activo = true
local relojIniciado = false
local ultimoErrorRed = 0
local dlg = nil
local raiz = nil
local vSala = {}

local mostrarReglas, mostrarNombre, mostrarMenu, mostrarUnirse, mostrarTop, mostrarSala
local consultarSala

local REGLAS = "Bienvenido al juego de boxeo.\n\n" ..
    "Como se juega:\n" ..
    "- Son dos jugadores por sala. Uno crea la sala y comparte el codigo. El otro se une con ese codigo.\n" ..
    "- El anfitrion inicia la partida.\n" ..
    "- Cada round empieza con 50 de vida. Gana la partida quien gane 2 rounds.\n" ..
    "- En tu turno giras la ruleta. Te toca un arma al azar: puno, palo, patada, botella, mancuerna, bate, pistola, martillo, escopeta o canon. Las armas mas fuertes salen muy poco. El arma le quita vida a tu rival.\n" ..
    "- Si pasas 2 minutos sin jugar en tu turno, pierdes la partida.\n" ..
    "- La partida dura maximo 10 minutos. Si se acaba el tiempo, gana quien tenga mas rounds. Si empatan, gana quien tenga mas vida. Si todo es igual, queda empate.\n" ..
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

local function campo(pista, numerico)
    local e = EditText(service)
    e.setHint(pista)
    e.setContentDescription(pista)
    if numerico then
        e.setInputType(InputType.TYPE_CLASS_NUMBER)
    end
    e.setPadding(20, 20, 20, 20)
    margen(e, 20)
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
    turnoPrevio = ""
    jugadoresPrevios = -1
    mostrarSala()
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
    local estado = cad(s, "estado")
    local anfitrion = cad(s, "anfitrion")
    local turno = cad(s, "turno")
    local vida = s.getJSONObject("vida")
    local rondas = s.getJSONObject("rondas")
    local soyAnfitrion = (anfitrion == nombre)

    local resumen = "Sala " .. codigoSala .. ". Anfitrion: " .. anfitrion ..
        ".\nJugadores: " .. table.concat(lista, ", ") .. "."
    if estado == "esperando" then
        if #lista < 2 then
            resumen = resumen .. "\nEsperando a otro jugador. Comparte el codigo " .. codigoSala .. "."
        elseif soyAnfitrion then
            resumen = resumen .. "\nYa son dos. Pulsa iniciar partida."
        else
            resumen = resumen .. "\nEsperando a que el anfitrion inicie la partida."
        end
    elseif estado == "jugando" then
        resumen = resumen .. "\nRound " .. s.optInt("ronda") .. ". Tiempo restante: " ..
            formatoTiempo(s.optInt("restante")) .. "."
        for _, j in ipairs(lista) do
            resumen = resumen .. "\n" .. j .. ": vida " .. vida.optInt(j) ..
                ", rounds ganados " .. rondas.optInt(j) .. "."
        end
        resumen = resumen .. "\nTurno de " .. turno .. "."
    else
        local ganador = cad(s, "ganador")
        if ganador == "empate" then
            resumen = resumen .. "\nLa partida termino en empate."
        else
            resumen = resumen .. "\nLa partida termino. Ganador: " .. ganador .. "."
        end
        resumen = resumen .. "\n" .. cad(s, "motivo")
    end
    if vSala.ultimoResumen ~= resumen then
        vSala.ultimoResumen = resumen
        vSala.estado.setText(resumen)
    end

    local eventos = s.getJSONArray("eventos")
    local ne = s.optInt("ne")
    local lineas = {}
    local nuevos = {}
    for i = 0, eventos.length() - 1 do
        local e = eventos.getJSONObject(i)
        local id = e.getInt("id")
        local t = tostring(e.getString("t"))
        table.insert(lineas, t)
        if ultimoEvento >= 0 and id > ultimoEvento then
            table.insert(nuevos, t)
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

    local aviso = table.concat(nuevos, " ")
    if jugadoresPrevios >= 0 and #lista > jugadoresPrevios and estado == "esperando" then
        aviso = aviso .. " Se unio " .. lista[#lista] .. "."
    end
    jugadoresPrevios = #lista
    if estado == "jugando" and turno == nombre and turnoPrevio ~= nombre then
        aviso = aviso .. " Es tu turno. Pulsa girar ruleta y atacar."
    end
    turnoPrevio = turno
    if aviso ~= "" then
        hablar(aviso)
    end

    if estado == "esperando" and soyAnfitrion and #lista == 2 then
        vSala.iniciar.setVisibility(View.VISIBLE)
    else
        vSala.iniciar.setVisibility(View.GONE)
    end
    if estado == "jugando" and turno == nombre then
        vSala.atacar.setVisibility(View.VISIBLE)
    else
        vSala.atacar.setVisibility(View.GONE)
    end
end

consultarSala = function()
    if not codigoSala or not vSala.estado then
        return
    end
    pedir("sala", "&codigo=" .. codigoSala, function(obj)
        if obj.optBoolean("sinsala") then
            hablar("La sala ya no existe.")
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

local function accionSimple(accion)
    pedir(accion, "&codigo=" .. codigoSala, function(obj)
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
                handler.postDelayed(tarea, 2500)
            end
        })
        handler.postDelayed(tarea, 2500)
    end)
end

mostrarSala = function()
    limpiar()
    texto("Sala " .. codigoSala, 22, true, 0xFF2196F3)
    vSala.estado = texto("Cargando la sala...", 16)
    vSala.eventos = texto("", 14, false, 0xFF444444)
    vSala.iniciar = boton("Iniciar partida", "Iniciar la partida", 0xFF4CAF50, function()
        accionSimple("iniciar")
    end)
    vSala.atacar = boton("Girar ruleta y atacar", "Girar la ruleta y atacar a tu rival", 0xFFFF9800, function()
        accionSimple("atacar")
    end)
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
            mostrarMenu()
        end)
    end)
    vSala.iniciar.setVisibility(View.GONE)
    vSala.atacar.setVisibility(View.GONE)
    programarReloj()
    consultarSala()
end

mostrarUnirse = function()
    limpiar()
    texto("Unirse a una sala", 22, true, 0xFF2196F3)
    texto("Escribe el codigo de 5 numeros que te paso el anfitrion.", 14)
    local c = campo("Codigo de la sala", true)
    boton("Unirme", "Unirme a la sala con ese codigo", 0xFF4CAF50, function()
        local codigo = tostring(c.getText())
        if #codigo == 0 then
            hablar("Escribe el codigo primero.")
            return
        end
        pedir("unirse", "&codigo=" .. enc(codigo), function(obj)
            if obj.optBoolean("ok") then
                entrarSala(cad(obj, "codigo"))
            else
                hablar(cad(obj, "mensaje"))
            end
        end)
    end)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
end

mostrarTop = function()
    limpiar()
    texto("Top 5 mejores luchadores", 22, true, 0xFF2196F3)
    local cuerpo = texto("Cargando...", 16)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
    pedir("top", "", function(obj)
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        local top = obj.getJSONArray("top")
        local lineas = {}
        for i = 0, top.length() - 1 do
            local f = top.getJSONObject(i)
            table.insert(lineas, "Top " .. f.optInt("pos") .. ": " .. cad(f, "nombre") ..
                ", " .. f.optInt("victorias") .. " victorias.")
        end
        if #lineas == 0 then
            cuerpo.setText("Todavia no hay luchadores.")
        else
            cuerpo.setText(table.concat(lineas, "\n"))
        end
    end)
end

mostrarMenu = function()
    limpiar()
    codigoSala = nil
    texto("Boxeo. Hola, " .. nombre, 22, true, 0xFF2196F3)
    boton("Crear sala privada", "Crear una sala privada con codigo", 0xFF4CAF50, function()
        pedir("crear", "", function(obj)
            if obj.optBoolean("ok") then
                local codigo = cad(obj, "codigo")
                hablar("Sala lista. El codigo es " .. espaciar(codigo) .. ". Compartelo con tu amigo.")
                entrarSala(codigo)
            else
                hablar(cad(obj, "mensaje"))
            end
        end)
    end)
    boton("Unirse a una sala con codigo", "Unirse a una sala con codigo", 0xFF2196F3, function()
        mostrarUnirse()
    end)
    boton("Top 5 mejores luchadores", "Ver los 5 mejores luchadores", 0xFFFF9800, function()
        mostrarTop()
    end)
    boton("Ver reglas", "Ver las reglas del juego", 0xFF757575, function()
        mostrarReglas(false)
    end)
    boton("Salir del juego", "Cerrar el juego", 0xFFD32F2F, function()
        hablar("Saliendo del juego")
        dlg.dismiss()
    end)
end

mostrarNombre = function()
    limpiar()
    texto("Elige tu nombre de usuario", 22, true, 0xFF2196F3)
    texto("Debe tener entre 3 y 20 caracteres. No se permiten nombres groseros ni sexuales.", 14)
    local c = campo("Escribe tu nombre de usuario", false)
    boton("Confirmar nombre", "Confirmar mi nombre de usuario", 0xFF4CAF50, function()
        local n = tostring(c.getText())
        if #n < 3 then
            hablar("Escribe un nombre de al menos 3 letras.")
            return
        end
        pedir("registrar", "&nombre=" .. enc(n), function(obj)
            if obj.optBoolean("ok") then
                nombre = cad(obj, "nombre")
                token = cad(obj, "token")
                guardarUsuario()
                hablar("Listo, " .. nombre .. ". Ya puedes jugar.")
                mostrarMenu()
            else
                hablar(cad(obj, "mensaje"))
            end
        end)
    end)
end

mostrarReglas = function(primeraVez)
    limpiar()
    texto("Reglas del juego de boxeo", 22, true, 0xFF2196F3)
    texto(REGLAS, 15)
    if primeraVez then
        boton("Iniciar", "Iniciar y elegir mi nombre de usuario", 0xFF4CAF50, function()
            mostrarNombre()
        end)
    else
        boton("Atras", "Volver al menu", 0xFF757575, function()
            mostrarMenu()
        end)
    end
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
    dlg.setOnDismissListener(function()
        activo = false
    end)
    dlg.show()
    hablar("Bienvenido al juego de boxeo")
    if nombre == "" then
        mostrarReglas(true)
    else
        pedir("misala", "", function(obj)
            local codigo = cad(obj, "codigo")
            if obj.optBoolean("ok") and codigo ~= "" then
                hablar("Volviendo a tu sala.")
                entrarSala(codigo)
            else
                if not obj.optBoolean("ok") then
                    hablar(cad(obj, "mensaje"))
                end
                mostrarMenu()
            end
        end)
    end
end

abrir()
