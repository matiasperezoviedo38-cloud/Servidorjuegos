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
