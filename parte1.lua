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
