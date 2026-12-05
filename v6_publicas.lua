-- ===== Salas publicas y observadores =====
local vObs = {activo = false}
local mostrarObservar, mostrarPublicas
local handlerObs = Handler(Looper.getMainLooper())
local tareaObs = nil

local function botonEn(padre, etiqueta, color, accion)
    local b = Button(service)
    b.setText(etiqueta)
    b.setContentDescription(etiqueta)
    b.setTextSize(16)
    b.setBackgroundColor(color)
    b.setTextColor(0xFFFFFFFF)
    margen(b, 15)
    b.onClick = function()
        accion()
    end
    padre.addView(b)
    return b
end

local function textoObservadores(n)
    if n == 1 then
        return "1 observador"
    end
    return n .. " observadores"
end

local function dibujarObs(s)
    if not vObs.estado then
        return
    end
    local jugadores = s.getJSONArray("jugadores")
    local lista = {}
    for i = 0, jugadores.length() - 1 do
        table.insert(lista, tostring(jugadores.getString(i)))
    end
    local colores = s.getJSONObject("colores")
    local vida = s.getJSONObject("vida")
    local rondas = s.getJSONObject("rondas")
    local estado = cad(s, "estado")
    local fase = cad(s, "fase")
    local atacante = cad(s, "atacante")
    local ne = s.optInt("ne")

    local resumen = ""
    if estado == "jugando" then
        resumen = "Round " .. s.optInt("ronda") .. ". Tiempo restante: " .. formatoTiempo(s.optInt("restante")) .. "."
        for _, j in ipairs(lista) do
            local c = cad(colores, j)
            resumen = resumen .. "\n" .. j .. " (" .. (c == "" and "sin color" or c) .. "): vida " ..
                vida.optInt(j) .. ", rounds ganados " .. rondas.optInt(j) .. "."
        end
    elseif estado == "terminada" then
        local g = cad(s, "ganador")
        resumen = (g == "empate") and "La pelea termino en empate." or ("La pelea termino. Ganador: " .. g .. ".")
        resumen = resumen .. "\n" .. cad(s, "motivo")
    else
        resumen = "Los luchadores se estan preparando."
    end
    if vObs.ultimoResumen ~= resumen then
        vObs.ultimoResumen = resumen
        vObs.estado.setText(resumen)
    end

    local eventos = s.getJSONArray("eventos")
    local lineas = {}
    local nuevos = {}
    local sonidoNuevo = ""
    for i = 0, eventos.length() - 1 do
        local e = eventos.getJSONObject(i)
        local t = tostring(e.getString("t"))
        table.insert(lineas, t)
        if vObs.ultimoEvento >= 0 and e.getInt("id") > vObs.ultimoEvento then
            table.insert(nuevos, t)
            local sn = cad(e, "s")
            if sn ~= "" then
                sonidoNuevo = sn
            end
        end
    end
    local ver = {}
    for i = math.max(1, #lineas - 5), #lineas do
        table.insert(ver, lineas[i])
    end
    vObs.eventos.setText(table.concat(ver, "\n"))
    vObs.ultimoEvento = ne

    local aviso = table.concat(nuevos, " ")
    if sonidoNuevo ~= "" then
        efecto(sonidoNuevo .. ".mp3")
    end
    local clave = estado .. fase .. atacante .. ne
    if estado == "jugando" and clave ~= vObs.clave and vObs.clave ~= "" then
        if fase == "ataque" then
            aviso = aviso .. " Ataca " .. atacante .. "."
        elseif fase == "defensa" then
            aviso = aviso .. " " .. atacante .. " lanzo un golpe. Su rival se defiende."
        end
    end
    vObs.clave = clave
    if estado == "terminada" and vObs.estadoPrevio == "jugando" then
        detenerMusica()
    end
    vObs.estadoPrevio = estado
    if aviso ~= "" then
        hablar(aviso)
    end
end

local function salirObs(avisar)
    vObs.activo = false
    detenerMusica()
    if avisar then
        pedir("dejardemirar", "&codigo=" .. tostring(vObs.codigo), function(obj) end)
    end
    mostrarPublicas()
end

local function consultarObs()
    if not vObs.activo then
        return
    end
    pedir("mirar", "&codigo=" .. vObs.codigo, function(obj)
        if not vObs.activo then
            return
        end
        if obj.optBoolean("sinsala") then
            hablar("La sala ya no existe.")
            salirObs(false)
            return
        end
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            salirObs(false)
            return
        end
        dibujarObs(obj.getJSONObject("sala"))
    end)
end

local function arrancarObs()
    pcall(function()
        if not tareaObs then
            tareaObs = luajava.createProxy("java.lang.Runnable", {
                run = function()
                    if not activo or not vObs.activo then
                        return
                    end
                    consultarObs()
                    handlerObs.postDelayed(tareaObs, 3000)
                end
            })
        end
        handlerObs.removeCallbacks(tareaObs)
        handlerObs.postDelayed(tareaObs, 1500)
    end)
end

mostrarObservar = function(codigo, sala)
    limpiar()
    vObs.activo = true
    vObs.codigo = codigo
    vObs.ultimoEvento = -1
    vObs.ultimoResumen = ""
    vObs.clave = ""
    vObs.estadoPrevio = ""
    texto("Observando la pelea", 22, true, 0xFF2196F3)
    texto("Solo puedes escuchar. Los luchadores no saben cuantos observadores hay.", 14)
    vObs.estado = texto("Cargando la pelea...", 16)
    vObs.eventos = texto("", 14, false, 0xFF444444)
    boton("Abandonar la sala", "Dejar de observar y volver a las salas publicas", 0xFFD32F2F, function()
        salirObs(true)
    end)
    iniciarMusica()
    hablar("Estas observando la pelea. Escucha la narracion en vivo.")
    arrancarObs()
end

local function textoSala(s, max)
    local anf = s.anfitrion
    if s.estado == "jugando" then
        return "Sala de " .. anf .. ". En juego. " .. textoObservadores(s.obs) .. " de " .. max .. "."
    end
    return "Sala de " .. anf .. ". Esperando. " .. s.luchadores .. " de 2 luchadores."
end

mostrarPublicas = function()
    limpiar()
    vObs.activo = false
    texto("Salas publicas", 22, true, 0xFF2196F3)
    texto("Hay hasta 5 salas a la vez. Toca una sala que esta esperando para unirte a pelear, o una que esta en juego para observar la pelea.", 14)
    local resumen = texto("Cargando las salas...", 16)
    boton("Crear sala publica", "Crear una sala publica para que otros se unan", 0xFF4CAF50, function()
        pedir("crearpublica", "", function(obj)
            if obj.optBoolean("ok") then
                hablar("Sala publica creada. Esperando a otro luchador.")
                entrarSala(cad(obj, "codigo"))
            else
                hablar(cad(obj, "mensaje"))
            end
        end)
    end)
    local cont = LinearLayout(service)
    cont.setOrientation(LinearLayout.VERTICAL)
    local function cargar()
        pedir("listapublicas", "", function(obj)
            if not obj.optBoolean("ok") then
                hablar(cad(obj, "mensaje"))
                return
            end
            local max = obj.optInt("max")
            local arr = obj.getJSONArray("salas")
            cont.removeAllViews()
            if arr.length() == 0 then
                resumen.setText("No hay salas publicas ahora. Crea la primera.")
                return
            end
            resumen.setText("Salas publicas: " .. arr.length() .. " de " .. obj.optInt("limite") .. ".")
            for i = 0, arr.length() - 1 do
                local f = arr.getJSONObject(i)
                local s = {
                    codigo = cad(f, "codigo"),
                    anfitrion = cad(f, "anfitrion"),
                    estado = cad(f, "estado"),
                    luchadores = f.optInt("luchadores"),
                    obs = f.optInt("obs"),
                }
                local etiqueta = textoSala(s, max)
                local color = (s.estado == "jugando") and 0xFFEF6C00 or 0xFF1565C0
                botonEn(cont, etiqueta, color, function()
                    if s.estado == "jugando" then
                        if s.obs >= max then
                            hablar("Esa sala ya tiene " .. max .. " observadores. Prueba con otra.")
                            return
                        end
                        menuOpciones("Quieres observar la pelea de " .. s.anfitrion .. "? Solo podras escuchar.", {
                            {"Si, observar", function()
                                pedir("observar", "&codigo=" .. enc(s.codigo), function(obj2)
                                    if obj2.optBoolean("ok") then
                                        mostrarObservar(s.codigo)
                                    else
                                        hablar(cad(obj2, "mensaje"))
                                    end
                                end)
                            end}
                        }, "No, cancelar")
                    else
                        if s.luchadores >= 2 then
                            hablar("Esa sala esta llena.")
                            return
                        end
                        menuOpciones("Seguro que quieres unirte a la sala de " .. s.anfitrion .. "?", {
                            {"Si, unirme", function()
                                pedir("unirse", "&codigo=" .. enc(s.codigo), function(obj2)
                                    if obj2.optBoolean("ok") then
                                        entrarSala(cad(obj2, "codigo"))
                                    else
                                        hablar(cad(obj2, "mensaje"))
                                    end
                                end)
                            end}
                        }, "No, cancelar")
                    end
                end)
            end
        end)
    end
    boton("Actualizar la lista", "Actualizar la lista de salas publicas", 0xFF2196F3, function()
        cargar()
    end)
    raiz.addView(cont)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
    cargar()
end
