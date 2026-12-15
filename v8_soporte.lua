-- ===== Hablar con el administrador y cambio de nombre =====
local function pintarSoporte(arr)
    if not vSoporte.activo or not vSoporte.cont then
        return
    end
    local n = arr.length()
    if vSoporte.cant >= 0 and n > vSoporte.cant then
        local ult = arr.getJSONObject(n - 1)
        if cad(ult, "de") == "a" then
            hablar("Respuesta del administrador: " .. cad(ult, "t"))
        end
    end
    if n == vSoporte.cant then
        return
    end
    vSoporte.cant = n
    vSoporte.cont.removeAllViews()
    if n == 0 then
        local t = TextView(service)
        t.setText("Todavia no hay mensajes.")
        t.setTextSize(16)
        t.setTextColor(0xFF000000)
        vSoporte.cont.addView(t)
    end
    for i = n - 1, 0, -1 do
        local m = arr.getJSONObject(i)
        local quien = (cad(m, "de") == "a") and "Administrador" or "Tu"
        local t = TextView(service)
        t.setText(quien .. ": " .. cad(m, "t"))
        t.setTextSize(16)
        t.setTextColor(quien == "Tu" and 0xFF000000 or 0xFF00796B)
        margen(t, 15)
        vSoporte.cont.addView(t)
    end
end

refrescarSoporte = function()
    if not vSoporte.activo or not vSoporte.cont then
        return
    end
    pedir("soporte_leer", "", function(obj)
        if vSoporte.activo and vSoporte.cont and obj.optBoolean("ok") then
            pintarSoporte(obj.getJSONArray("mensajes"))
        end
    end)
end

mostrarSoporte = function()
    limpiar()
    vSoporte.activo = true
    vSoporte.cant = -1
    texto("Hablar con el administrador", 22, true, 0xFF00796B)
    texto("Escribele al administrador si tienes una duda, un problema o quieres responder a un aviso. Te contestara cuando pueda. Los mensajes mas nuevos salen arriba.", 14)
    boton("Escribir un mensaje", "Escribir un mensaje para el administrador", 0xFF4CAF50, function()
        ventanaTexto("Mensaje para el administrador", "Escribe tu mensaje", false, function(v)
            pedir("soporte_enviar", "&texto=" .. enc(v), function(obj)
                if obj.optBoolean("ok") then
                    hablar("Mensaje enviado.")
                    vSoporte.cant = -1
                    pintarSoporte(obj.getJSONArray("mensajes"))
                else
                    hablar(cad(obj, "mensaje"))
                end
            end)
        end)
    end)
    boton("Actualizar", "Actualizar los mensajes", 0xFF2196F3, function()
        refrescarSoporte()
    end)
    local cont = LinearLayout(service)
    cont.setOrientation(LinearLayout.VERTICAL)
    raiz.addView(cont)
    vSoporte.cont = cont
    boton("Atras", "Volver al menu", 0xFF757575, function()
        vSoporte.activo = false
        mostrarMenu()
    end)
    refrescarSoporte()
end

mostrarRenombrar = function()
    ventanaTexto("Escribe tu nombre nuevo, de 3 a 20 letras", "Nombre nuevo", false, function(v)
        pedir("cambiarnombre", "&nuevo=" .. enc(v), function(obj)
            if obj.optBoolean("ok") then
                nombre = cad(obj, "nombre")
                guardarUsuario()
                hablar("Listo. Tu nombre ahora es " .. nombre .. ".")
                if not codigoSala then
                    mostrarMenu()
                end
            else
                hablar(cad(obj, "mensaje") .. " Vuelve a intentarlo desde el aviso.")
            end
        end)
    end)
end
