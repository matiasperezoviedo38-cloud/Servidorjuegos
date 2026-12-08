-- ===== Cuentas: crear, iniciar sesion, contrasena, cerrar sesion, servidor lleno =====
local function lineaClave(etiqueta, valor)
    if valor == "" then
        return etiqueta .. ": todavia no escrita"
    end
    return etiqueta .. ": escrita, " .. #valor .. " caracteres"
end

local function recortar(v)
    return (tostring(v):gsub("^%s*(.-)%s*$", "%1"))
end

mostrarBienvenida = function()
    limpiar()
    texto("Bienvenido", 22, true, 0xFF2196F3)
    texto("Crea una cuenta nueva, o inicia sesion si ya tienes una.", 16)
    boton("Crear cuenta", "Crear una cuenta nueva con nombre y contrasena", 0xFF4CAF50, function()
        mostrarCrearCuenta()
    end)
    boton("Iniciar sesion", "Entrar a una cuenta que ya tengo, con mi nombre y contrasena", 0xFF2196F3, function()
        mostrarIniciarSesion()
    end)
    boton("Ver reglas otra vez", "Volver a leer las reglas", 0xFF757575, function()
        mostrarReglas(true)
    end)
end

mostrarCrearCuenta = function()
    limpiar()
    texto("Crear cuenta", 22, true, 0xFF2196F3)
    texto("El nombre debe tener entre 3 y 20 caracteres, sin groserias. La contrasena, de 6 a 40. Anotalas bien: con ellas podras recuperar tu cuenta si cambias de telefono.", 14)
    local n, c1, c2 = "", "", ""
    local eN = texto("Nombre: todavia no escrito", 16)
    local eC = texto(lineaClave("Contrasena", ""), 16)
    local eR = texto(lineaClave("Repetir contrasena", ""), 16)
    boton("Escribir mi nombre", "Escribir mi nombre de usuario", 0xFF2196F3, function()
        ventanaTexto("Tu nombre de usuario", "Escribe tu nombre de usuario", false, function(v)
            n = recortar(v)
            eN.setText("Nombre: " .. n)
            hablar("Tu nombre es " .. n)
        end)
    end)
    boton("Escribir mi contrasena", "Escribir mi contrasena", 0xFF2196F3, function()
        ventanaTexto("Tu contrasena", "Escribe tu contrasena", false, function(v)
            c1 = recortar(v)
            eC.setText(lineaClave("Contrasena", c1))
            hablar(lineaClave("Contrasena", c1))
        end)
    end)
    boton("Repetir la contrasena", "Escribir otra vez la misma contrasena", 0xFF2196F3, function()
        ventanaTexto("Repite tu contrasena", "Repite tu contrasena", false, function(v)
            c2 = recortar(v)
            eR.setText(lineaClave("Repetir contrasena", c2))
            hablar(lineaClave("Repetir contrasena", c2))
        end)
    end)
    boton("Crear mi cuenta", "Crear mi cuenta", 0xFF4CAF50, function()
        if #n < 3 then
            hablar("Escribe un nombre de al menos 3 letras.")
        elseif #c1 < 6 or #c1 > 40 then
            hablar("La contrasena debe tener entre 6 y 40 caracteres.")
        elseif c1 ~= c2 then
            hablar("Las dos contrasenas no son iguales.")
        else
            pedir("registrar", "&nombre=" .. enc(n) .. "&clave=" .. enc(c1), function(obj)
                if obj.optBoolean("ok") then
                    nombre = cad(obj, "nombre")
                    token = cad(obj, "token")
                    guardarUsuario()
                    hablar("Cuenta creada. Bienvenido, " .. nombre .. ". Anota tu nombre y tu contrasena.")
                    mostrarMenu()
                else
                    hablar(cad(obj, "mensaje"))
                end
            end)
        end
    end)
    boton("Atras", "Volver", 0xFF757575, function()
        mostrarBienvenida()
    end)
end

mostrarIniciarSesion = function()
    limpiar()
    texto("Iniciar sesion", 22, true, 0xFF2196F3)
    texto("Escribe el nombre y la contrasena de tu cuenta. Si entras desde otro telefono, la sesion del anterior se cierra.", 14)
    local n, c = "", ""
    local eN = texto("Nombre: todavia no escrito", 16)
    local eC = texto(lineaClave("Contrasena", ""), 16)
    boton("Escribir mi nombre", "Escribir mi nombre de usuario", 0xFF2196F3, function()
        ventanaTexto("Tu nombre de usuario", "Escribe tu nombre de usuario", false, function(v)
            n = recortar(v)
            eN.setText("Nombre: " .. n)
            hablar("Tu nombre es " .. n)
        end)
    end)
    boton("Escribir mi contrasena", "Escribir mi contrasena", 0xFF2196F3, function()
        ventanaTexto("Tu contrasena", "Escribe tu contrasena", false, function(v)
            c = recortar(v)
            eC.setText(lineaClave("Contrasena", c))
            hablar(lineaClave("Contrasena", c))
        end)
    end)
    boton("Entrar", "Iniciar sesion", 0xFF4CAF50, function()
        if #n < 3 or #c < 6 then
            hablar("Escribe tu nombre y tu contrasena primero.")
            return
        end
        pedir("login", "&nombre=" .. enc(n) .. "&clave=" .. enc(c), function(obj)
            if obj.optBoolean("ok") then
                nombre = cad(obj, "nombre")
                token = cad(obj, "token")
                guardarUsuario()
                hablar("Sesion iniciada. Bienvenido de nuevo, " .. nombre .. ".")
                mostrarMenu()
            else
                hablar(cad(obj, "mensaje"))
            end
        end)
    end)
    boton("Atras", "Volver", 0xFF757575, function()
        mostrarBienvenida()
    end)
end

mostrarPonerClave = function()
    limpiar()
    texto("Pon tu contrasena", 22, true, 0xFF2196F3)
    texto("Con ella podras entrar a tu cuenta desde otro telefono, o si borras el complemento. De 6 a 40 caracteres. No uses una contrasena que uses en otros sitios.", 14)
    local c1, c2 = "", ""
    local eC = texto(lineaClave("Contrasena", ""), 16)
    local eR = texto(lineaClave("Repetir contrasena", ""), 16)
    boton("Escribir mi contrasena", "Escribir mi contrasena", 0xFF2196F3, function()
        ventanaTexto("Tu contrasena", "Escribe tu contrasena", false, function(v)
            c1 = recortar(v)
            eC.setText(lineaClave("Contrasena", c1))
            hablar(lineaClave("Contrasena", c1))
        end)
    end)
    boton("Repetir la contrasena", "Escribir otra vez la misma contrasena", 0xFF2196F3, function()
        ventanaTexto("Repite tu contrasena", "Repite tu contrasena", false, function(v)
            c2 = recortar(v)
            eR.setText(lineaClave("Repetir contrasena", c2))
            hablar(lineaClave("Repetir contrasena", c2))
        end)
    end)
    boton("Guardar contrasena", "Guardar mi contrasena", 0xFF4CAF50, function()
        if #c1 < 6 or #c1 > 40 then
            hablar("La contrasena debe tener entre 6 y 40 caracteres.")
        elseif c1 ~= c2 then
            hablar("Las dos contrasenas no son iguales.")
        else
            pedir("ponerclave", "&clave=" .. enc(c1), function(obj)
                hablar(cad(obj, "mensaje"))
                if obj.optBoolean("ok") then
                    mostrarMenu()
                end
            end)
        end
    end)
    boton("Atras", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
end

mostrarCerrarSesion = function()
    limpiar()
    texto("Cerrar sesion", 22, true, 0xFF2196F3)
    local tiene = perfil and perfil.tieneClave
    if tiene then
        texto("Tu cuenta sigue guardada. Para volver, inicia sesion con tu nombre y tu contrasena.", 16)
    else
        texto("ATENCION: tu cuenta no tiene contrasena. Si cierras sesion, perderas el acceso a ella para siempre, con todas tus monedas. Primero pon una contrasena.", 16, true, 0xFFC62828)
        boton("Poner contrasena ahora", "Poner una contrasena a mi cuenta", 0xFF4CAF50, function()
            mostrarPonerClave()
        end)
    end
    boton(tiene and "Si, cerrar sesion" or "Cerrar sesion y perder esta cuenta", nil, 0xFFD32F2F, function()
        nombre = ""
        token = ""
        perfil = nil
        guardarUsuario()
        detenerMusicaMenu()
        hablar("Sesion cerrada.")
        mostrarBienvenida()
    end)
    boton("No, volver", "Volver al menu", 0xFF757575, function()
        mostrarMenu()
    end)
end

mostrarLleno = function(mensaje)
    limpiar()
    texto("Servidor lleno", 22, true, 0xFFC62828)
    texto(mensaje, 16)
    boton("Reintentar", "Intentar entrar otra vez", 0xFF4CAF50, function()
        llenoMostrado = false
        mostrarMenu()
    end)
    boton("Salir", "Cerrar el juego", 0xFFD32F2F, function()
        dlg.dismiss()
    end)
    hablar(mensaje)
end
