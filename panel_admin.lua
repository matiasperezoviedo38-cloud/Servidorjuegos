-- Panel de administracion del juego de boxeo.
-- Este archivo es el lanzador. Descarga las dos partes del panel
-- (panel_a.lua y panel_b.lua), las une en un solo programa y lo ejecuta.
-- Se hace asi porque GitHub corta los archivos muy largos al pegarlos
-- desde el telefono, y de esta forma cada parte es corta y no se corta.
-- El cargador del panel solo acepta archivos de mas de mil letras,
-- por eso este lanzador lleva estos comentarios de relleno. No los borres.
-- Si el panel dice que no pudo descargar una parte, revisa internet
-- y que existan los archivos panel_a.lua y panel_b.lua en el repositorio.
-- Si dice Error en el panel con un numero de linea, la parte esta cortada.
-- La segunda parte tambien descarga panel_soporte.lua, que trae los
-- mensajes de los jugadores. Todo se actualiza solo cada vez que abres.
local base = "https://raw.githubusercontent.com/matiasperezoviedo38-cloud/Servidorjuegos/main/"
local function bajar(nombre, alTerminar)
  Http.get(base .. nombre .. "?t=" .. os.time(), function(codigo, contenido)
    local c = contenido and tostring(contenido) or ""
    if codigo == 200 and #c > 100 then
      alTerminar(c)
    else
      service.asyncSpeak("No pude descargar " .. nombre .. ". Revisa tu internet.")
    end
  end)
end
bajar("panel_a.lua", function(a)
  bajar("panel_b.lua", function(b)
    local f, err = (loadstring or load)(a .. "\n" .. b)
    if not f then
      service.asyncSpeak("Error en el panel. " .. tostring(err))
      return
    end
    local ok, e = pcall(f)
    if not ok then
      service.asyncSpeak("Error en el panel. " .. tostring(e))
    end
  end)
end)
