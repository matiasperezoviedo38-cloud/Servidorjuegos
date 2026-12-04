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

-- ===== Ventana para escribir =====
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
    bOk.setContentDescription("Aceptar lo que escribiste")
    layout.addView(bOk)

    local bNo = Button(service)
    bNo.setText("Cancelar")
    bNo.setContentDescription("Cancelar y volver")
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
    local monedas = texto("Monedas del luchador: ...", 16)
    pedir("perfil", "", function(obj)
        if obj.optBoolean("ok") then
            leerPerfil(obj)
            monedas.setText("Monedas del luchador: " .. perfil.monedas)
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
    boton("Tienda", "Abrir la tienda de guantes y trajes", 0xFFFF9800, function()
        mostrarTienda()
    end)
    boton("Equipamiento", "Ver mi equipamiento", 0xFF00897B, function()
        mostrarEquipo()
    end)
    boton("Top 5 mejores luchadores", "Ver los 5 mejores luchadores", 0xFFFF9800, function()
        mostrarTop()
    end)
    local bMusica
    local function textoMusica()
        return musicaActiva and "Musica de ambiente: activada. Toca para desactivar" or "Musica de ambiente: desactivada. Toca para activar"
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
        hablar(musicaActiva and "Musica activada." or "Musica desactivada.")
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
    local escrito = ""
    local etiqueta = texto("Nombre: todavia no escrito", 16)
    boton("Escribir mi nombre", "Escribir mi nombre de usuario", 0xFF2196F3, function()
        ventanaTexto("Tu nombre de usuario", "Escribe tu nombre de usuario", false, function(v)
            escrito = v
            etiqueta.setText("Nombre: " .. v)
            hablar("Tu nombre es " .. v)
        end)
    end)
    boton("Confirmar nombre", "Confirmar mi nombre de usuario", 0xFF4CAF50, function()
        if #escrito < 3 then
            hablar("Escribe un nombre de al menos 3 letras.")
            return
        end
        pedir("registrar", "&nombre=" .. enc(escrito), function(obj)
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
    pcall(function()
        local w = dlg.getWindow()
        w.clearFlags(WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE)
        w.clearFlags(WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM)
        w.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE)
    end)
    dlg.setOnDismissListener(function()
        activo = false
        liberarSonidos()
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
