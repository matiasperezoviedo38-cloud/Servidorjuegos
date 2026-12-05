-- ===== Chats y bots =====
local vMundo = {activo = false, firma = "", est = {}}
local refrescarMundo

local function firmaChat(arr)
    local n = arr.length()
    if n == 0 then
        return "0"
    end
    return n .. ":" .. tostring(arr.getJSONObject(n - 1).optDouble("ts"))
end

-- Dice en voz alta los mensajes nuevos de otros. La primera carga queda en silencio.
local function nuevosMensajes(arr, est)
    local primera = (est.ultimo == nil)
    local ultimo = est.ultimo or 0
    local maximo = ultimo
    local lista = {}
    for i = 0, arr.length() - 1 do
        local m = arr.getJSONObject(i)
        local ts = m.optDouble("ts")
        if ts > maximo then
            maximo = ts
        end
        if (not primera) and ts > ultimo and cad(m, "n") ~= nombre then
            table.insert(lista, cad(m, "n") .. " dice: " .. cad(m, "t"))
        end
    end
    est.ultimo = maximo
    if #lista > 0 then
        hablar(table.concat(lista, ". "))
    end
end

-- Cada mensaje son dos botones: primero el nombre y luego lo que escribio. Lo mas nuevo va arriba.
local function pintarChat(cont, arr, maximo, opts)
    cont.removeAllViews()
    local total = arr.length()
    for i = total - 1, math.max(0, total - maximo), -1 do
        local m = arr.getJSONObject(i)
        local n = cad(m, "n")
        local t = cad(m, "t")
        botonJugador(cont, n, 0xFF37474F, n, opts)
        local b = Button(service)
        b.setText(t)
        b.setContentDescription(t)
        b.setTextSize(16)
        b.setBackgroundColor(0xFFECEFF1)
        b.setTextColor(0xFF000000)
        margen(b, 15)
        b.onClick = function()
            hablar(n .. " dice: " .. t)
        end
        cont.addView(b)
    end
end

local function pintarMundo(arr)
    local f = firmaChat(arr)
    if f == vMundo.firma then
        return
    end
    vMundo.firma = f
    nuevosMensajes(arr, vMundo.est)
    pintarChat(vMundo.cont, arr, 15, {amistad = true, reto = true})
end

refrescarMundo = function()
    if not vMundo.activo or not vMundo.cont then
        return
    end
    pedir("chatmundo", "", function(obj)
        if vMundo.activo and vMundo.cont and obj.optBoolean("ok") then
            pintarMundo(obj.getJSONArray("mensajes"))
        end
    end)
end

local function mostrarChatMundo()
    limpiar()
    vMundo.activo = true
    vMundo.firma = ""
    vMundo.est = {}
    texto("Chat mundial", 22, true, 0xFF2196F3)
    texto("Aqui hablan todos los luchadores. Los mensajes mas nuevos salen arriba: primero el nombre y luego lo que escribio. Toca un nombre para enviarle una solicitud de amistad o retarlo.", 14)
    boton("Escribir un mensaje", "Escribir un mensaje para el chat mundial", 0xFF4CAF50, function()
        ventanaTexto("Mensaje para el chat mundial", "Escribe tu mensaje", false, function(v)
            pedir("enviarmundo", "&texto=" .. enc(v), function(obj)
                if obj.optBoolean("ok") then
                    hablar("Mensaje enviado.")
                    if vMundo.activo and vMundo.cont then
                        pintarMundo(obj.getJSONArray("mensajes"))
                    end
                else
                    hablar(cad(obj, "mensaje"))
                end
            end)
        end)
    end)
    boton("Actualizar el chat", "Actualizar el chat mundial", 0xFF2196F3, function()
        refrescarMundo()
    end)
    local cont = LinearLayout(service)
    cont.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(cont)
    vMundo.cont = cont
    boton("Vaciar el chat (administrador)", "Vaciar todo el chat. Solo el administrador", 0xFFD32F2F, function()
        ventanaTexto("Clave de administrador", "Escribe la clave", false, function(v)
            pedir("vaciarmundo", "&clave=" .. enc(v), function(obj)
                hablar(cad(obj, "mensaje"))
                if obj.optBoolean("ok") then
                    vMundo.firma = ""
                    refrescarMundo()
                end
            end)
        end)
    end)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        vMundo.activo = false
        mostrarMenu()
    end)
    refrescarMundo()
end

local function mostrarBots()
    limpiar()
    texto("Pelear contra un bot", 22, true, 0xFF2196F3)
    local info = texto("Cargando tus partidas de hoy...", 16)
    texto("Los bots pelean solos, sin conexion de otra persona. Puedes jugar 5 partidas al dia contra ellos. Si ganas, recibes monedas del luchador segun la dificultad. Los bots no suman al ranking.", 14)
    pedir("botinfo", "", function(obj)
        if obj.optBoolean("ok") then
            info.setText("Te quedan " .. obj.optInt("restantes") .. " de " .. obj.optInt("max") .. " partidas contra bots hoy.")
        end
    end)
    local niveles = {
        {"facil", "Facil. Si ganas, 3 monedas.", 0xFF4CAF50},
        {"normal", "Normal. Si ganas, 5 monedas.", 0xFFFF9800},
        {"dificil", "Dificil. Si ganas, 8 monedas.", 0xFFD32F2F},
    }
    for _, n in ipairs(niveles) do
        boton(n[2], "Pelear contra el bot " .. n[2], n[3], function()
            pedir("bot", "&nivel=" .. n[1], function(obj)
                if obj.optBoolean("ok") then
                    hablar("Empieza la pelea contra el bot.")
                    entrarSala(cad(obj, "codigo"))
                else
                    hablar(cad(obj, "mensaje"))
                end
            end)
        end)
    end
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
end
