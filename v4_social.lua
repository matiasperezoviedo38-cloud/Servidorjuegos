-- ===== Social: ventanas, avisos y amigos =====
local notiMostrada = nil
local consultarNotis
local vSoporte = {activo = false, cant = -1}
local mostrarSoporte, mostrarRenombrar, refrescarSoporte

local function menuOpciones(titulo, opciones, textoCancelar, alCerrar)
    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setPadding(30, 30, 30, 30)
    layout.setBackgroundColor(0xFFFFFFFF)

    local t = TextView(service)
    t.setText(titulo)
    t.setTextSize(18)
    t.setTextColor(0xFF000000)
    layout.addView(t)

    local d = LuaDialog(service)
    for _, op in ipairs(opciones) do
        local b = Button(service)
        b.setText(op[1])
        b.setContentDescription(op[1])
        b.onClick = function()
            d.dismiss()
            op[2]()
        end
        layout.addView(b)
    end
    local c = Button(service)
    c.setText(textoCancelar or "Cancelar")
    c.setContentDescription(textoCancelar or "Cancelar")
    c.onClick = function()
        d.dismiss()
    end
    layout.addView(c)
    d.setView(layout)
    if alCerrar then
        d.setOnDismissListener(function()
            alCerrar()
        end)
    end
    d.show()
    hablar(titulo)
    return d
end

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

local function enviarSolicitud(objetivo)
    pedir("solicitar", "&a=" .. enc(objetivo), function(obj)
        hablar(cad(obj, "mensaje"))
    end)
end

local function enviarReto(objetivo)
    pedir("reto", "&a=" .. enc(objetivo), function(obj)
        hablar(cad(obj, "mensaje"))
    end)
end

-- opts: amistad (true/false), reto (true/false), expulsar (funcion o nil)
local function abrirOpciones(objetivo, opts)
    local ops = {}
    if opts.amistad then
        table.insert(ops, {"Enviar solicitud de amistad", function()
            enviarSolicitud(objetivo)
        end})
    end
    if opts.reto then
        table.insert(ops, {"Retar a una pelea", function()
            enviarReto(objetivo)
        end})
    end
    if opts.expulsar then
        table.insert(ops, {"Expulsar de la sala", function()
            menuOpciones("Seguro que quieres expulsar a " .. objetivo .. "?", {
                {"Si, expulsar", opts.expulsar}
            }, "No, cancelar")
        end})
    end
    menuOpciones("Opciones para " .. objetivo, ops)
end

local function botonJugador(padre, etiqueta, color, objetivo, opts)
    local b = Button(service)
    b.setText(etiqueta)
    b.setContentDescription(etiqueta)
    b.setTextSize(16)
    b.setBackgroundColor(color)
    b.setTextColor(0xFFFFFFFF)
    margen(b, 15)
    local function alTocar()
        if objetivo == nombre then
            hablar("Ese eres tu.")
            return
        end
        abrirOpciones(objetivo, opts)
    end
    b.onClick = function()
        alTocar()
    end
    pcall(function()
        b.onLongClick = function()
            alTocar()
            return true
        end
    end)
    padre.addView(b)
    return b
end

local function responderNoti(id, acepta)
    pedir("responder", "&id=" .. enc(id) .. "&acepta=" .. (acepta and "1" or "0"), function(obj)
        local m = cad(obj, "mensaje")
        if m ~= "" then
            hablar(m)
        end
        local cod = cad(obj, "codigo")
        if obj.optBoolean("ok") and cod ~= "" then
            entrarSala(cod)
        end
    end)
end

local function mostrarNotificacion(n)
    local id = cad(n, "id")
    local tipo = cad(n, "tipo")
    local de = cad(n, "de")
    if tipo == "retoaceptado" then
        notiMostrada = nil
        responderNoti(id, false)
        hablar(de .. " acepto tu reto. Entrando a la sala.")
        entrarSala(cad(n, "codigo"))
        return
    end
    notiMostrada = id
    local alCerrar = function()
        notiMostrada = nil
    end
    if tipo == "amistad" then
        menuOpciones(de .. " te envio una solicitud de amistad.", {
            {"Aceptar", function() responderNoti(id, true) end},
            {"Rechazar", function() responderNoti(id, false) end},
        }, "Mas tarde", alCerrar)
    elseif tipo == "reto" then
        menuOpciones(de .. " te reta a una pelea.", {
            {"Aceptar el reto", function() responderNoti(id, true) end},
            {"Rechazar el reto", function() responderNoti(id, false) end},
        }, "Mas tarde", alCerrar)
    elseif tipo == "advertencia" then
        menuOpciones(cad(n, "texto"), {
            {"Entendido", function() responderNoti(id, false) end},
            {"Hablar con el administrador", function()
                responderNoti(id, false)
                mostrarSoporte()
            end},
        }, "Mas tarde", alCerrar)
    elseif tipo == "renombrar" then
        menuOpciones(cad(n, "texto"), {
            {"Elegir mi nombre nuevo", function() mostrarRenombrar() end},
            {"Hablar con el administrador", function() mostrarSoporte() end},
        }, "Mas tarde", alCerrar)
    elseif tipo == "soporte" then
        menuOpciones(cad(n, "texto"), {
            {"Abrir el chat con el administrador", function()
                responderNoti(id, false)
                mostrarSoporte()
            end},
            {"Entendido", function() responderNoti(id, false) end},
        }, "Mas tarde", alCerrar)
    else
        menuOpciones(cad(n, "texto"), {
            {"Entendido", function() responderNoti(id, false) end},
        }, "Mas tarde", alCerrar)
    end
end

consultarNotis = function()
    if notiMostrada or codigoSala or nombre == "" then
        return
    end
    pedir("notis", "", function(obj)
        if notiMostrada or codigoSala then
            return
        end
        if not obj.optBoolean("ok") then
            return
        end
        local lista = obj.getJSONArray("notis")
        if lista.length() > 0 then
            mostrarNotificacion(lista.getJSONObject(0))
        end
    end)
end

local function mostrarAmigos()
    limpiar()
    texto("Amigos", 22, true, 0xFF2196F3)
    texto("Toca un amigo, o manten presionado, para retarlo a una pelea.", 14)
    local resumen = texto("Cargando...", 16)
    local cont = LinearLayout(service)
    cont.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(cont)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
    pedir("amigos", "", function(obj)
        if not obj.optBoolean("ok") then
            hablar(cad(obj, "mensaje"))
            return
        end
        local a = obj.getJSONArray("amigos")
        if a.length() == 0 then
            resumen.setText("Todavia no tienes amigos. Envia solicitudes desde el top 5 o desde una sala.")
            return
        end
        resumen.setText("Tus amigos: " .. a.length() .. ".")
        for i = 0, a.length() - 1 do
            local n = tostring(a.getString(i))
            botonJugador(cont, n, 0xFF00897B, n, {reto = true})
        end
    end)
end
