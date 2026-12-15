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
