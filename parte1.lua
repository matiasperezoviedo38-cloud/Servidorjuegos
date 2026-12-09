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
local musicaMenuActiva = prefs.getBoolean("musicaMenu", true)

local codigoSala = nil
local ultimoEvento = -1
local claveFase = ""
local estadoPrevio = ""
local jugadoresPrevios = -1
local activo = true
local relojIniciado = false
local ultimoToque = os.time()
local intervalo = 3500
local ultimoErrorRed = 0
local dlg = nil
local raiz = nil
local vSala = {}
local perfil = nil

local mostrarReglas, mostrarBienvenida, mostrarMenu, mostrarUnirse, mostrarTop, mostrarSala
local mostrarCrearCuenta, mostrarIniciarSesion, mostrarPonerClave, mostrarCerrarSesion, mostrarLleno
local llenoMostrado = false
local mostrarTienda, mostrarEquipo, listaArticulos
local consultarSala

local DIRECCIONES = {"arriba", "centro", "derecha", "izquierda", "abajo"}

local REGLAS = "Bienvenido al juego de boxeo.\n\n" ..
    "Que es este juego:\n" ..
    "- Es un juego de boxeo en linea para Jieshuo. Peleas por turnos contra amigos, otras personas o bots, ganas monedas y mejoras tus guantes y trajes.\n\n" ..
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
    "- Cada victoria suma al ranking. Cada semana hay un top 5 con premios, y hay misiones diarias.\n\n" ..
    "Normas:\n" ..
    "- Respeta a los demas. No se permiten nombres ni mensajes groseros o sexuales.\n" ..
    "- No compartas datos personales en los chats: telefono, direccion, contrasenas.\n" ..
    "- Pon una contrasena a tu cuenta para poder recuperarla si cambias de telefono. No uses una contrasena que uses en otros sitios.\n" ..
    "- Solo cuentan 3 victorias al dia contra el mismo rival.\n" ..
    "- El administrador puede advertir o expulsar a quien no cumpla las reglas.\n\n" ..
    "Aviso importante sobre el servidor:\n" ..
    "- Este juego es gratuito y usa un servidor con cupo limitado. Si hay demasiados jugadores a la vez, veras el aviso de servidor lleno. Intenta de nuevo en unos minutos.\n" ..
    "- A veces puede haber mantenimiento, y puede haber errores. Es un proyecto hecho por un aficionado. Gracias por tu paciencia."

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
local PREFIJO_SON = "ElevenLabs_audio_elevenlabs-sound-effects-v3_"
local SONIDOS = {
    ambiente = {"Boxing arena cr_2026-12-05T23_50_29 (1).mp3", "Boxing arena cr_2026-12-05T23_50_29.mp3"},
    campana = {"Boxing ring bel_2026-12-05T23_50_30.mp3"},
    falla = {"Fast whoosh of _2026-12-05T23_41_43 (1).mp3", "Fast whoosh of _2026-12-05T23_41_43.mp3", "Fast whoosh of _2026-12-05T23_41_40.mp3"},
    bloqueo = {"Boxing defense _2026-12-06T00_40_19.mp3"},
    quejido = {"Male boxer grun_2026-12-06T01_12_24.mp3"},
    golpe_basico = {"Basic boxing gl_2026-12-05T23_51_46.mp3"},
    golpe_pesado = {"Heavy boxing gl_2026-12-06T01_12_25.mp3"},
    golpe_rayos = {"Punch with elec_2026-12-05T23_51_47.mp3"},
    golpe_fuego = {"Punch with fire_2026-12-05T23_51_48.mp3"},
    golpe_elite = {"Legendary boxin_2026-12-06T00_25_27 (1).mp3", "Legendary boxin_2026-12-06T00_25_27.mp3"},
    critico_basico = {"Powerful critic_2026-12-06T00_32_29.mp3"},
    critico_pesado = {"Critical heavy _2026-12-06T01_12_27.mp3"},
    critico_rayos = {"Critical lightn_2026-12-05T23_53_03.mp3"},
    critico_fuego = {"Critical fire p_2026-12-05T23_53_04.mp3"},
    critico_elite = {"Critical elite _2026-12-05T23_53_32.mp3"}
}
SONIDOS.golpe = SONIDOS.golpe_basico
SONIDOS.critico = SONIDOS.critico_basico

local function codificarNombre(n)
    local completo = n:find("^ElevenLabs_") and n or (PREFIJO_SON .. n)
    return completo:gsub("[^%w%-%._~]", function(c)
        return string.format("%%%02X", string.byte(c))
    end)
end

local function crearReproductor(archivo, volumen, bucle, empezar)
    local entrada = {listo = false, error = false, pendiente = empezar}
    local ok = pcall(function()
        local m = MediaPlayer()
        entrada.m = m
        m.setDataSource(URL_SONIDOS .. codificarNombre(archivo))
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

local function tocarArchivo(archivo)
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

local function elegirArchivo(clave)
    local lista = SONIDOS[clave]
    if not lista or #lista == 0 then
        return nil
    end
    return lista[math.random(1, #lista)]
end

-- clave: nombre del sonido, con o sin ".mp3" (golpe_rayos, critico_fuego, bloqueo, falla, campana...)
local function efecto(clave)
    clave = tostring(clave):gsub("%.mp3$", "")
    local archivo = elegirArchivo(clave)
    if archivo then
        tocarArchivo(archivo)
    end
    -- Si el golpe no fue bloqueado, el rival se queja un instante despues.
    if clave:find("^golpe") or clave:find("^critico") then
        pcall(function()
            local h = Handler(Looper.getMainLooper())
            h.postDelayed(luajava.createProxy("java.lang.Runnable", {
                run = function()
                    local q = elegirArchivo("quejido")
                    if q then
                        tocarArchivo(q)
                    end
                end
            }), 450)
        end)
    end
end

local function precargarEfectos()
    for clave, lista in pairs(SONIDOS) do
        if clave ~= "ambiente" and clave ~= "golpe" and clave ~= "critico" then
            for _, a in ipairs(lista) do
                if not reproductores[a] then
                    crearReproductor(a, 0.8, false, false)
                end
            end
        end
    end
end

local MUSICAS = {
    "ElevenLabs_audio_elevenlabs-music-v2-5_Energetic motiv_2026-12-07T20_49_00 (1).mp3",
    "ElevenLabs_audio_elevenlabs-music-v2-5_Energetic motiv_2026-12-07T20_49_17 (1).mp3"
}
local mm = nil
local menuSuena = false
local menuIdx = 0
local siguienteMenu

local function detenerMusicaMenu()
    menuSuena = false
    if mm then
        pcall(function() mm.release() end)
        mm = nil
    end
end

siguienteMenu = function()
    pcall(function()
        if mm then
            pcall(function() mm.release() end)
            mm = nil
        end
        if not menuSuena then
            return
        end
        menuIdx = menuIdx % #MUSICAS + 1
        local m = MediaPlayer()
        mm = m
        m.setDataSource(URL_SONIDOS .. codificarNombre(MUSICAS[menuIdx]))
        m.setVolume(0.2, 0.2)
        m.setOnPreparedListener(luajava.createProxy("android.media.MediaPlayer$OnPreparedListener", {
            onPrepared = function(mp)
                if menuSuena then
                    mp.start()
                end
            end
        }))
        m.setOnCompletionListener(luajava.createProxy("android.media.MediaPlayer$OnCompletionListener", {
            onCompletion = function(mp)
                siguienteMenu()
            end
        }))
        m.setOnErrorListener(luajava.createProxy("android.media.MediaPlayer$OnErrorListener", {
            onError = function(mp, a, b)
                return true
            end
        }))
        m.prepareAsync()
    end)
end

local function iniciarMusicaMenu()
    if not musicaMenuActiva or menuSuena then
        return
    end
    menuSuena = true
    menuIdx = math.random(0, #MUSICAS - 1)
    siguienteMenu()
end

local archivoAmbiente = nil

local function iniciarMusica()
    detenerMusicaMenu()
    if not musicaActiva then
        return
    end
    pcall(function()
        archivoAmbiente = archivoAmbiente or elegirArchivo("ambiente")
        local e = reproductores[archivoAmbiente]
        if not e then
            crearReproductor(archivoAmbiente, 0.2, true, true)
        elseif e.listo and not e.error and not e.m.isPlaying() then
            e.m.start()
        end
    end)
end

local function detenerMusica()
    pcall(function()
        local e = archivoAmbiente and reproductores[archivoAmbiente]
        if e then
            e.pendiente = false
            if e.listo and not e.error and e.m.isPlaying() then
                e.m.pause()
            end
        end
    end)
end

local function liberarSonidos()
    detenerMusicaMenu()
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
        if obj.optBoolean("lleno") then
            if not llenoMostrado then
                llenoMostrado = true
                mostrarLleno(cad(obj, "mensaje"))
            end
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
        tieneClave = p.optBoolean("tieneClave"),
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
        ultimoToque = os.time()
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
        ultimoToque = os.time()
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
    detenerMusicaMenu()
    codigoSala = tostring(codigo)
    ultimoEvento = -1
    claveFase = ""
    estadoPrevio = ""
    jugadoresPrevios = -1
    intervalo = 3500
    mostrarSala()
end
