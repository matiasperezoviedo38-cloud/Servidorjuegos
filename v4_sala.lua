-- ===== Sala y combate =====
local accionSala
local refrescarChatSala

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

local estadoGesto = {enPelea = false, fase = "", soyAtacante = false, sin = false, resumen = ""}
local ultimoGesto = 0
local pidioAbandonar = 0

local function gestoPelea(dir)
    if dir == "uno" then
        return
    end
    if dir == "estado" then
        hablar(estadoGesto.resumen)
        return
    end
    local t = ahoraMs()
    if t - ultimoGesto < 700 then
        return
    end
    ultimoGesto = t
    if not estadoGesto.enPelea then
        return
    end
    if estadoGesto.fase == "ataque" and estadoGesto.soyAtacante then
        accionSala("atacar", "&dir=" .. dir)
    elseif estadoGesto.fase == "defensa" and not estadoGesto.soyAtacante then
        accionSala("defender", "&dir=" .. dir)
    else
        hablar("Todavia no puedes hacer eso. Espera tu turno.")
    end
end

local function abrirPeleaGestos()
    if ventanaGestos then
        return
    end
    local ayuda = "Pelea con dos dedos. Desliza con dos dedos hacia arriba, abajo, izquierda o derecha. Toca con dos dedos para el centro. Toca con tres dedos para escuchar como va la pelea."
    local abierto = abrirGestos(ayuda, gestoPelea, {
        {"Usar los botones normales", function()
            estadoGesto.sin = true
            cerrarGestos()
            hablar("Botones normales activados para esta pelea.")
        end},
        {"Abandonar la pelea", function()
            local t = ahoraMs()
            if t - pidioAbandonar < 6000 then
                cerrarGestos()
                pedir("salir", "&codigo=" .. tostring(codigoSala), function(obj)
                    hablar("Abandonaste la pelea.")
                    detenerMusica()
                    mostrarMenu()
                end)
            else
                pidioAbandonar = t
                hablar("Si abandonas, pierdes la partida. Toca otra vez en menos de 6 segundos para confirmar.")
            end
        end}
    }, false)
    if not abierto then
        estadoGesto.sin = true
        hablar("No pude abrir los gestos de dos dedos. Usa los botones.")
    end
end

local function mostrarSi(vista, cond)
    vista.setVisibility(cond and View.VISIBLE or View.GONE)
end

local function mostrarLista(lista, cond)
    for _, b in ipairs(lista) do
        mostrarSi(b, cond)
    end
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
    local esperando = (estado == "esperando")
    local enPelea = (estado == "jugando")
    local fin = (estado == "terminada")
    local esBot = (cad(s, "bot") ~= "")
    local rival = ""
    for _, j in ipairs(lista) do
        if j ~= nombre then
            rival = j
        end
    end

    local titulo = "Fin de la pelea"
    if esperando then
        titulo = "Sala " .. codigoSala
    elseif enPelea then
        titulo = "Pelea. Round " .. s.optInt("ronda")
    end
    if vSala.ultimoTitulo ~= titulo then
        vSala.ultimoTitulo = titulo
        vSala.titulo.setText(titulo)
    end

    local resumen = ""
    if esperando then
        if #lista < 2 then
            resumen = "Esperando a otro luchador. Comparte el codigo " .. codigoSala .. "."
        elseif soyAnfitrion then
            resumen = "Ya son dos. Elijan su color. Toca un jugador para ver sus opciones. Cuando esten listos, pulsa iniciar pelea."
        else
            resumen = "Elige tu color y espera a que el anfitrion inicie la pelea. Toca un jugador para ver sus opciones."
        end
    elseif enPelea then
        resumen = "Tiempo restante: " .. formatoTiempo(s.optInt("restante")) .. "."
        for _, j in ipairs(lista) do
            resumen = resumen .. "\n" .. j .. " (" .. colorDe(colores, j) .. "): vida " .. vida.optInt(j) ..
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
            resumen = "La pelea termino en empate."
        else
            resumen = "La pelea termino. Ganador: " .. ganador .. "."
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

    local firma = anfitrion .. "|" .. estado
    for _, j in ipairs(lista) do
        firma = firma .. "|" .. j .. ":" .. colorDe(colores, j)
    end
    if vSala.firmaJug ~= firma then
        vSala.firmaJug = firma
        vSala.listaJug.removeAllViews()
        for _, j in ipairs(lista) do
            local rol = (j == anfitrion) and "Anfitrion" or "Jugador"
            local etiqueta = rol .. ": " .. j .. ". Color " .. colorDe(colores, j) .. "."
            local alExpulsar = nil
            if soyAnfitrion and j ~= nombre and esperando then
                alExpulsar = function()
                    accionSala("expulsar", "&a=" .. enc(j))
                end
            end
            botonJugador(vSala.listaJug, etiqueta, 0xFF37474F, j, {amistad = true, expulsar = alExpulsar})
        end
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
    local esIntro = (estadoPrevio == "esperando" and estado == "jugando") or
        (esBot and estadoPrevio == "" and estado == "jugando" and ne <= 1)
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
    if jugadoresPrevios >= 0 and #lista > jugadoresPrevios and esperando then
        aviso = aviso .. " Se unio " .. lista[#lista] .. "."
    end
    if jugadoresPrevios >= 0 and #lista < jugadoresPrevios and esperando then
        aviso = aviso .. " Un jugador salio de la sala."
    end
    jugadoresPrevios = #lista
    estadoPrevio = estado

    local clave = estado .. fase .. atacante .. ne
    if enPelea and clave ~= claveFase then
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

    if enPelea then
        intervalo = 2000
    else
        intervalo = 3500
    end

    vSala.hayChat = (not enPelea) and (not esBot)
    mostrarSi(vSala.chatTitulo, vSala.hayChat)
    mostrarSi(vSala.bEscribir, vSala.hayChat)
    mostrarSi(vSala.chat, vSala.hayChat)
    mostrarSi(vSala.listaJug, esperando)
    mostrarSi(vSala.eventos, not esperando)
    mostrarLista(vSala.colorBotones, esperando)
    mostrarSi(vSala.iniciar, esperando and soyAnfitrion and #lista == 2)
    mostrarLista(vSala.botonesAtaque, enPelea and fase == "ataque" and atacante == nombre)
    mostrarLista(vSala.botonesDefensa, enPelea and fase == "defensa" and atacante ~= nombre)
    mostrarSi(vSala.actualizar, esperando)
    mostrarSi(vSala.cerrar, esperando)
    mostrarSi(vSala.salir, esperando)
    mostrarSi(vSala.abandonar, enPelea)
    mostrarSi(vSala.volver, fin)

    estadoGesto.enPelea = enPelea
    estadoGesto.fase = fase
    estadoGesto.soyAtacante = (atacante == nombre)
    estadoGesto.resumen = resumen
    if enPelea and gestosActivos and not estadoGesto.sin then
        abrirPeleaGestos()
    elseif not enPelea then
        estadoGesto.sin = false
        cerrarGestos()
    end
end

local function pintarChatSala(arr)
    local f = firmaChat(arr)
    if not vSala.chat or f == vSala.firmaChat then
        return
    end
    vSala.firmaChat = f
    nuevosMensajes(arr, vSala.estChat)
    pintarChat(vSala.chat, arr, 6, {amistad = true})
end

refrescarChatSala = function()
    if not codigoSala or not vSala.chat then
        return
    end
    pedir("chatsala", "&codigo=" .. codigoSala, function(obj)
        if obj.optBoolean("ok") and vSala.chat then
            pintarChatSala(obj.getJSONArray("mensajes"))
        end
    end)
end

consultarSala = function()
    if not codigoSala or not vSala.estado then
        return
    end
    pedir("sala", "&codigo=" .. codigoSala, function(obj)
        if obj.optBoolean("sinsala") then
            hablar("La sala ya no existe.")
            cerrarGestos()
            detenerMusica()
            mostrarMenu()
            return
        end
        if obj.optBoolean("expulsado") then
            hablar(cad(obj, "mensaje"))
            cerrarGestos()
            detenerMusica()
            mostrarMenu()
            return
        end
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        dibujarSala(obj.getJSONObject("sala"))
        if vSala.hayChat then
            refrescarChatSala()
        end
    end)
end

accionSala = function(accion, extra)
    pedir(accion, "&codigo=" .. codigoSala .. (extra or ""), function(obj)
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        dibujarSala(obj.getJSONObject("sala"))
    end)
end

local handler = Handler(Looper.getMainLooper())
local tareaReloj = nil

local function programarReloj()
    if relojIniciado then
        return
    end
    relojIniciado = true
    pcall(function()
        tareaReloj = luajava.createProxy("java.lang.Runnable", {
            run = function()
                if not activo then
                    return
                end
                -- Si pasan minutos sin tocar nada, se consulta mas despacio para gastar menos.
                local ocioso = os.time() - ultimoToque
                local espera = 20000
                if ocioso > 180 then
                    espera = 60000
                end
                if codigoSala and vSala.estado then
                    consultarSala()
                    espera = intervalo
                    if intervalo > 2000 then
                        if ocioso > 240 then
                            espera = 8000
                        else
                            espera = 4000
                        end
                    end
                elseif vMundo.activo then
                    refrescarMundo()
                    espera = 5000
                    if ocioso > 120 then
                        espera = 15000
                    end
                elseif vSoporte.activo then
                    refrescarSoporte()
                    espera = 8000
                    if ocioso > 120 then
                        espera = 30000
                    end
                else
                    consultarNotis()
                end
                handler.postDelayed(tareaReloj, espera)
            end
        })
        handler.postDelayed(tareaReloj, 3000)
    end)
end

local function acelerarReloj()
    pcall(function()
        handler.removeCallbacks(tareaReloj)
        handler.postDelayed(tareaReloj, 1500)
    end)
end

mostrarSala = function()
    limpiar()
    estadoGesto.sin = false
    estadoGesto.enPelea = false
    vSala.titulo = texto("Sala " .. codigoSala, 22, true, 0xFF2196F3)
    vSala.estado = texto("Cargando la sala...", 16)
    vSala.eventos = texto("", 14, false, 0xFF444444)
    local lj = LinearLayout(service)
    lj.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(lj)
    vSala.listaJug = lj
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
    vSala.estChat = {}
    vSala.chatTitulo = texto("Chat de la sala", 18, true, 0xFF2196F3)
    vSala.bEscribir = boton("Escribir en el chat de la sala", "Escribir un mensaje en el chat de la sala", 0xFF4CAF50, function()
        ventanaTexto("Mensaje para la sala", "Escribe tu mensaje", false, function(v)
            pedir("enviarsala", "&codigo=" .. codigoSala .. "&texto=" .. enc(v), function(obj)
                if obj.optBoolean("ok") then
                    hablar("Mensaje enviado.")
                    pintarChatSala(obj.getJSONArray("mensajes"))
                else
                    hablar(cad(obj, "mensaje"))
                end
            end)
        end)
    end)
    local cc = LinearLayout(service)
    cc.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(cc)
    vSala.chat = cc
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
    vSala.actualizar = boton("Actualizar", "Actualizar la sala", 0xFF2196F3, function()
        consultarSala()
    end)
    vSala.cerrar = boton("Cerrar y dejar la sala en segundo plano", "Cerrar el juego pero dejar tu sala abierta", 0xFF757575, function()
        hablar("Cerrado. Tu sala sigue abierta. Al volver, regresas a ella.")
        dlg.dismiss()
    end)
    vSala.salir = boton("Salir de la sala", "Salir de la sala y volver al menu", 0xFFD32F2F, function()
        pedir("salir", "&codigo=" .. codigoSala, function(obj)
            hablar("Saliste de la sala.")
            detenerMusica()
            mostrarMenu()
        end)
    end)
    vSala.abandonar = boton("Abandonar la pelea", "Abandonar la pelea. Perderas la partida", 0xFFD32F2F, function()
        menuOpciones("Seguro que quieres abandonar la pelea? Perderas la partida.", {
            {"Si, abandonar", function()
                pedir("salir", "&codigo=" .. codigoSala, function(obj)
                    hablar("Abandonaste la pelea.")
                    detenerMusica()
                    mostrarMenu()
                end)
            end}
        }, "No, seguir peleando")
    end)
    vSala.volver = boton("Volver al menu", "Volver al menu principal", 0xFF4CAF50, function()
        pedir("salir", "&codigo=" .. codigoSala, function(obj)
            detenerMusica()
            mostrarMenu()
        end)
    end)
    mostrarSi(vSala.chatTitulo, false)
    mostrarSi(vSala.bEscribir, false)
    mostrarSi(vSala.chat, false)
    mostrarSi(vSala.iniciar, false)
    mostrarLista(vSala.colorBotones, false)
    mostrarLista(vSala.botonesAtaque, false)
    mostrarLista(vSala.botonesDefensa, false)
    mostrarSi(vSala.eventos, false)
    mostrarSi(vSala.abandonar, false)
    mostrarSi(vSala.volver, false)
    precargarEfectos()
    programarReloj()
    acelerarReloj()
    consultarSala()
end
