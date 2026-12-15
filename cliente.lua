-- VERSION: 13
-- NOTAS: Nuevo boton en el menu: Hablar con el administrador. Puedes escribirle y el te responde dentro del juego. Si el administrador te pide cambiar tu nombre, podras elegir uno nuevo.
local BASE = "https://raw.githubusercontent.com/matiasperezoviedo38-cloud/Servidorjuegos/main/"
local prefs = service.getSharedPreferences("BoxeoPartes", 0)
local cargar = loadstring or load
local NOMBRES = {"parte1.lua", "v4_social.lua", "v5_chat.lua", "v6_publicas.lua", "v5_gestos.lua", "v4_sala.lua", "v7_cuentas.lua", "v8_soporte.lua", "v4_menu.lua"}
local marca = "?t=" .. os.time()

local function correr(partes)
    local fn, err = cargar(table.concat(partes, "\n"))
    if not fn then
        return false, tostring(err)
    end
    local ok, e = pcall(fn)
    if not ok then
        service.asyncSpeak("Error al abrir el juego. " .. tostring(e))
    end
    return true
end

local function usarGuardado(motivo)
    local g = {}
    for i = 1, #NOMBRES do
        g[i] = tostring(prefs.getString("q" .. i, ""))
        if g[i] == "" then
            service.asyncSpeak("No se pudo cargar el juego. " .. motivo)
            return
        end
    end
    service.asyncSpeak("Hubo un problema al descargar. Abriendo la version guardada.")
    correr(g)
end

local bajadas = {}
local function bajar(i)
    if i > #NOMBRES then
        local ok, err = correr(bajadas)
        if ok then
            local ed = prefs.edit()
            for k = 1, #NOMBRES do
                ed.putString("q" .. k, bajadas[k])
            end
            ed.commit()
        else
            usarGuardado(err)
        end
        return
    end
    Http.get(BASE .. NOMBRES[i] .. marca, function(codigo, contenido)
        local c = contenido and tostring(contenido) or ""
        if codigo == 200 and #c > 1000 then
            bajadas[i] = c
            bajar(i + 1)
        else
            usarGuardado("descarga incompleta de " .. NOMBRES[i])
        end
    end)
end
bajar(1)
