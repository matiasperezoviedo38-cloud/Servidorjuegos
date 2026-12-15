return function(EXT, A)
  local conversacion
  conversacion = function(nom)
    A.pedir("adm_soporte_ver", "&nombre=" .. A.enc(nom), function(o)
      A.limpiar()
      A.texto("Conversacion con " .. nom, 20, true)
      local otra = function()
        conversacion(nom)
      end
      A.boton("Responder con un mensaje", nil, A.VE, function()
        A.ventanaTexto("Respuesta para " .. nom, "Respuesta", false, function(v)
          A.hacer("adm_soporte_resp", "&nombre=" .. A.enc(nom) .. "&texto=" .. A.enc(v), otra)
        end)
      end)
      A.boton("Responder con pulgar hacia arriba", nil, A.AZ, function()
        A.hacer("adm_soporte_resp", "&nombre=" .. A.enc(nom) .. "&rapida=1", otra)
      end)
      A.boton("Responder con pulgar hacia abajo", nil, A.NA, function()
        A.hacer("adm_soporte_resp", "&nombre=" .. A.enc(nom) .. "&rapida=2", otra)
      end)
      A.boton("Ver el usuario", nil, A.AZ, function()
        A.usuario(nom)
      end)
      local l = o.getJSONArray("mensajes")
      if l.length() == 0 then
        A.texto("No hay mensajes.", 16)
      end
      for i = 0, l.length() - 1 do
        local m = l.getJSONObject(i)
        local quien = (A.cad(m, "de") == "a") and "Tu (administrador)" or nom
        A.texto(quien .. ": " .. A.cad(m, "t"), 16, false, A.cad(m, "de") == "a" and A.VE or 0xFF000000)
      end
      A.boton("Atras", nil, A.GR, function()
        EXT.soporte()
      end)
      A.hablar("Conversacion con " .. nom)
    end)
  end
  EXT.conversacion = conversacion
  EXT.soporte = function()
    A.pedir("adm_soporte", "", function(o)
      A.limpiar()
      A.texto("Mensajes de jugadores", 20, true)
      local l = o.getJSONArray("lista")
      if l.length() == 0 then
        A.texto("Nadie te ha escrito todavia.", 16)
      end
      for i = 0, l.length() - 1 do
        local x = l.getJSONObject(i)
        local n = A.cad(x, "n")
        local nuevo = x.optBoolean("nuevo")
        A.boton(nuevo and (n .. ". Mensaje nuevo") or n, nil, nuevo and A.VE or A.AZ, function()
          conversacion(n)
        end)
      end
      A.boton("Atras", nil, A.GR, function()
        A.menu()
      end)
      A.hablar("Mensajes de jugadores")
    end)
  end
end
