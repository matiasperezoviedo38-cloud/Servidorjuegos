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
    local cat = (tipo == "g") and perfil.catG or perfil.catT
    local mios = (tipo == "g") and perfil.guantes or perfil.trajes
    local equipado = (tipo == "g") and perfil.eqG or perfil.eqT
    local orden = {}
    if esTienda then
        for id = 0, 100 do
            if cat[id] then
                table.insert(orden, id)
            end
        end
    else
        table.insert(orden, equipado)
        for id = 0, 100 do
            if cat[id] and contiene(mios, id) and id ~= equipado then
                table.insert(orden, id)
            end
        end
    end
    for _, id in ipairs(orden) do
        local a = cat[id]
        local estado = ""
        if id == equipado then
            estado = "Equipado. "
        elseif contiene(mios, id) then
            estado = "Ya lo tienes. "
        end
        local detalle = (tipo == "g") and ("Dano " .. a.d) or ("Reduce " .. a.r .. " por ciento")
        local etiqueta = estado .. a.n .. ". " .. detalle .. ". " .. (esTienda and (a.p .. " monedas.") or "")
        boton(etiqueta, etiqueta, esTienda and 0xFF2196F3 or 0xFF00897B, function()
            if esTienda then
                if contiene(mios, id) then
                    hablar("Ya tienes " .. a.n .. ".")
                else
                    detalleArticulo(tipo, id, true)
                end
            else
                if id == equipado then
                    hablar("Ya tienes equipado " .. a.n .. ".")
                else
                    detalleArticulo(tipo, id, false)
                end
            end
        end)
    end
    boton("Atras", "Volver", 0xFF757575, function()
        if esTienda then
            mostrarTienda()
        else
            mostrarEquipo()
        end
    end)
end

local function conPerfil(siguiente)
    pedir("perfil", "", function(obj)
        if obj.optBoolean("ok") then
            leerPerfil(obj)
            siguiente()
        else
            hablar(cad(obj, "mensaje"))
        end
    end)
end

mostrarTienda = function()
    limpiar()
    texto("Tienda", 22, true, 0xFF2196F3)
    local m = texto("Tus monedas del luchador: ...", 16)
    conPerfil(function()
        m.setText("Tus monedas del luchador: " .. perfil.monedas)
    end)
    boton("Guantes de boxeo", "Ver los guantes de boxeo en venta", 0xFF2196F3, function()
        conPerfil(function() listaArticulos("g", true) end)
    end)
    boton("Traje de defensa", "Ver los trajes de defensa en venta", 0xFF2196F3, function()
        conPerfil(function() listaArticulos("t", true) end)
    end)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
end

mostrarEquipo = function()
    limpiar()
    texto("Equipamiento", 22, true, 0xFF2196F3)
    texto("Aqui solo ves lo que ya tienes. Lo equipado aparece primero.", 14)
    boton("Guantes de boxeo", "Ver mis guantes de boxeo", 0xFF00897B, function()
        conPerfil(function() listaArticulos("g", false) end)
    end)
    boton("Traje de defensa", "Ver mis trajes de defensa", 0xFF00897B, function()
        conPerfil(function() listaArticulos("t", false) end)
    end)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
end

-- ===== Menus =====
mostrarUnirse = function()
    limpiar()
    texto("Unirse a una sala", 22, true, 0xFF2196F3)
    texto("Escribe el codigo de 5 numeros que te paso el anfitrion.", 14)
    local codigo = ""
    local etiqueta = texto("Codigo: todavia no escrito", 16)
    boton("Escribir el codigo", "Escribir el codigo de la sala", 0xFF2196F3, function()
        ventanaTexto("Codigo de la sala", "Codigo de la sala", true, function(v)
            codigo = (v:gsub("%s+", ""))
            etiqueta.setText("Codigo: " .. codigo)
            hablar("Codigo " .. espaciar(codigo))
        end)
    end)
    boton("Unirme", "Unirme a la sala con ese codigo", 0xFF4CAF50, function()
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

local function tiempoLargo(seg)
    local d = math.floor(seg / 86400)
    local h = math.floor((seg % 86400) / 3600)
    local m = math.floor((seg % 3600) / 60)
    return d .. " dias, " .. h .. " horas y " .. m .. " minutos"
end

mostrarTop = function()
    limpiar()
    texto("Top 5 de la semana", 22, true, 0xFF2196F3)
    texto("Toca un luchador, o manten presionado, para enviarle una solicitud de amistad o retarlo.", 14)
    local resumen = texto("Cargando...", 16)
    local cont = LinearLayout(service)
    cont.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(cont)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
    pedir("topsemana", "", function(obj)
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        local top = obj.getJSONArray("top")
        local pr = obj.getJSONArray("premios")
        local info = "Premios: primer lugar " .. pr.getInt(0) .. " monedas, segundo " .. pr.getInt(1) .. ", tercero " .. pr.getInt(2) .. ". La semana termina en " .. tiempoLargo(obj.optInt("faltan")) .. "."
        if top.length() == 0 then
            resumen.setText("Todavia nadie ha ganado esta semana. " .. info)
            return
        end
        resumen.setText(info)
        for i = 0, top.length() - 1 do
            local f = top.getJSONObject(i)
            local n = cad(f, "nombre")
            local etiqueta = "Puesto " .. f.optInt("pos") .. ": " .. n .. ", " .. f.optInt("victorias") .. " victorias."
            botonJugador(cont, etiqueta, 0xFFEF6C00, n, {amistad = true, reto = true})
        end
    end)
end

local function mostrarMisiones()
    limpiar()
    texto("Misiones diarias", 22, true, 0xFF2196F3)
    texto("Se renuevan cada dia a las 12 de la noche, hora de Venezuela. Al completar una, las monedas llegan solas.", 14)
    local cont = LinearLayout(service)
    cont.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(cont)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
    pedir("misiones", "", function(obj)
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        local avisos = obj.getJSONArray("avisos")
        local fuera = {}
        for i = 0, avisos.length() - 1 do
            table.insert(fuera, tostring(avisos.getString(i)))
        end
        local lista = obj.getJSONArray("misiones")
        for i = 0, lista.length() - 1 do
            local m = lista.getJSONObject(i)
            local estado = m.optBoolean("cobrada") and "Completada" or (m.optInt("hecho") .. " de " .. m.optInt("meta"))
            local b = Button(service)
            local t = cad(m, "texto") .. ". " .. estado .. ". Premio: " .. m.optInt("premio") .. " monedas."
            b.setText(t)
            b.setContentDescription(t)
            b.setTextSize(16)
            b.setBackgroundColor(m.optBoolean("cobrada") and 0xFF2E7D32 or 0xFF455A64)
            b.setTextColor(0xFFFFFFFF)
            margen(b, 15)
            cont.addView(b)
        end
        if #fuera > 0 then
            hablar(table.concat(fuera, " "))
        end
    end)
end

mostrarMenu = function()
    limpiar()
    cerrarGestos()
    iniciarMusicaMenu()
    codigoSala = nil
    vMundo.activo = false
    vSoporte.activo = false
    texto("Boxeo. Hola, " .. nombre, 22, true, 0xFF2196F3)
    local monedas = texto("Monedas del luchador: ...", 16)
    local avisoClave = LinearLayout(service)
    avisoClave.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(avisoClave)
    pedir("perfil", "", function(obj)
        if obj.optBoolean("ok") then
            leerPerfil(obj)
            monedas.setText("Monedas del luchador: " .. perfil.monedas)
            if not perfil.tieneClave then
                local t = "Aviso: todavia no tienes contrasena. Ponla para poder entrar desde otro telefono. Toca aqui."
                local b = Button(service)
                b.setText(t)
                b.setContentDescription(t)
                b.setTextSize(16)
                b.setBackgroundColor(0xFFC62828)
                b.setTextColor(0xFFFFFFFF)
                margen(b, 15)
                b.onClick = function()
                    mostrarPonerClave()
                end
                avisoClave.addView(b)
                hablar("Aviso: todavia no tienes contrasena. Ponla para poder entrar desde otro telefono.")
            end
        end
    end)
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
    boton("Salas publicas", "Ver las salas publicas, unirte u observar peleas", 0xFF1565C0, function()
        mostrarPublicas()
    end)
    boton("Pelear contra un bot", "Pelear contra un bot. Cinco partidas al dia", 0xFF8E24AA, function()
        mostrarBots()
    end)
    boton("Amigos", "Ver mis amigos y retarlos", 0xFF00ACC1, function()
        mostrarAmigos()
    end)
    boton("Chat mundial", "Abrir el chat mundial", 0xFF00ACC1, function()
        mostrarChatMundo()
    end)
    boton("Tienda", "Abrir la tienda de guantes y trajes", 0xFFFF9800, function()
        mostrarTienda()
    end)
    boton("Equipamiento", "Ver mi equipamiento", 0xFF00897B, function()
        mostrarEquipo()
    end)
    boton("Top 5 de la semana", "Ver los 5 mejores luchadores de la semana", 0xFFFF9800, function()
        mostrarTop()
    end)
    boton("Misiones diarias", "Ver las misiones del dia", 0xFF7B1FA2, function()
        mostrarMisiones()
    end)
    local bGestos
    local function textoGestos()
        return gestosActivos and "Jugar con dos dedos: activado. Toca para desactivar" or "Jugar con dos dedos: desactivado. Toca para activar"
    end
    bGestos = boton(textoGestos(), textoGestos(), 0xFF5E35B1, function()
        gestosActivos = not gestosActivos
        local ed = prefs.edit()
        ed.putBoolean("gestos", gestosActivos)
        ed.commit()
        bGestos.setText(textoGestos())
        bGestos.setContentDescription(textoGestos())
        hablar(gestosActivos and "Jugar con dos dedos activado. En la pelea, desliza con dos dedos hacia arriba, abajo, izquierda o derecha, y toca con dos dedos para el centro." or "Jugar con dos dedos desactivado. Usaras los botones.")
    end)
    local bMenuMus
    local function textoMenuMus()
        return musicaMenuActiva and "Musica del menu: activada. Toca para desactivar" or "Musica del menu: desactivada. Toca para activar"
    end
    bMenuMus = boton(textoMenuMus(), textoMenuMus(), 0xFF5E35B1, function()
        musicaMenuActiva = not musicaMenuActiva
        local ed = prefs.edit()
        ed.putBoolean("musicaMenu", musicaMenuActiva)
        ed.commit()
        if musicaMenuActiva then
            iniciarMusicaMenu()
        else
            detenerMusicaMenu()
        end
        bMenuMus.setText(textoMenuMus())
        bMenuMus.setContentDescription(textoMenuMus())
        hablar(musicaMenuActiva and "Musica del menu activada." or "Musica del menu desactivada.")
    end)
    local bMusica
    local function textoMusica()
        return musicaActiva and "Ambiente de la pelea: activado. Toca para desactivar" or "Ambiente de la pelea: desactivado. Toca para activar"
    end
    bMusica = boton(textoMusica(), textoMusica(), 0xFF5E35B1, function()
        musicaActiva = not musicaActiva
        local ed = prefs.edit()
        ed.putBoolean("musica", musicaActiva)
        ed.commit()
        if not musicaActiva then
            detenerMusica()
        end
        bMusica.setText(textoMusica())
        bMusica.setContentDescription(textoMusica())
        hablar(musicaActiva and "Ambiente de la pelea activado." or "Ambiente de la pelea desactivado.")
    end)
    boton("Hablar con el administrador", "Escribirle un mensaje al administrador", 0xFF00796B, function()
        mostrarSoporte()
    end)
    boton("Ver reglas", "Ver las reglas del juego", 0xFF757575, function()
        mostrarReglas(false)
    end)
    boton("Cerrar sesion", "Cerrar sesion de esta cuenta", 0xFF455A64, function()
        mostrarCerrarSesion()
    end)
    boton("Salir del juego", "Cerrar el juego", 0xFFD32F2F, function()
        hablar("Saliendo del juego")
        dlg.dismiss()
    end)
    consultarNotis()
end

mostrarReglas = function(primeraVez)
    limpiar()
    texto("Reglas del juego de boxeo", 22, true, 0xFF2196F3)
    texto(REGLAS, 15)
    if primeraVez then
        boton("Iniciar", "Continuar para crear cuenta o iniciar sesion", 0xFF4CAF50, function()
            mostrarBienvenida()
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
    pcall(function()
        local w = dlg.getWindow()
        w.clearFlags(WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE)
        w.clearFlags(WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM)
        w.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE)
    end)
    dlg.setOnDismissListener(function()
        activo = false
        cerrarGestos()
        liberarSonidos()
    end)
    dlg.show()
    hablar("Bienvenido al juego de boxeo")
    programarReloj()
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
