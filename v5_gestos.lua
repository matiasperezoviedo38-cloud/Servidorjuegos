-- ===== Gestos con dos dedos: una ventana especial que si recibe los dedos =====
import "android.app.Dialog"
import "java.lang.System"

local gestosActivos = prefs.getBoolean("gestos", false)
local ventanaGestos = nil
local dedosUltimo = 0

local function cerrarGestos()
    local d = ventanaGestos
    ventanaGestos = nil
    if d then
        pcall(function() d.dismiss() end)
    end
end

local function ahoraMs()
    local o, t = pcall(function() return System.currentTimeMillis() end)
    if o and type(t) == "number" then
        return t
    end
    return os.clock() * 1000
end

-- alGesto recibe: "arriba", "abajo", "izquierda", "derecha" (con uno o dos dedos, como en el
-- plugin de futbol; dedosUltimo dice cuantos dedos se vieron), "centro" (toque con dos dedos),
-- "estado" (toque con tres dedos) o "uno" (toque con un solo dedo, se ignora).
local function detectorGestos(devolver, alGesto)
    local densidad = 2
    pcall(function() densidad = service.getResources().getDisplayMetrics().density end)
    local umbral = 40 * densidad
    local est = {activo = false}
    local function crudo(ev, sin)
        local n = ev.getPointerCount()
        local sx, sy, c = 0, 0, 0
        for i = 0, n - 1 do
            if i ~= sin then
                sx = sx + ev.getX(i)
                sy = sy + ev.getY(i)
                c = c + 1
            end
        end
        if c == 0 then
            return ev.getX(0), ev.getY(0), 1
        end
        return sx / c, sy / c, c
    end
    local function direccion(dx, dy)
        if math.abs(dx) > math.abs(dy) then
            return dx > 0 and "derecha" or "izquierda"
        end
        return dy > 0 and "abajo" or "arriba"
    end
    local function iniciar(ev)
        local x, y, n = crudo(ev)
        est = {activo = true, n = n, maxN = n, ox = 0, oy = 0, lx = x, ly = y,
            sx = x, sy = y, x = x, y = y, px = x, py = y, pd = 0}
    end
    local function dar(dx, dy)
        dedosUltimo = est.maxN
        alGesto(direccion(dx, dy))
    end
    return luajava.createProxy("android.view.View$OnTouchListener", {
        onTouch = function(vista, ev)
            pcall(function()
                local a = ev.getActionMasked()
                if a == 0 then
                    iniciar(ev)
                    return
                end
                if not est.activo then
                    if a == 1 or a == 3 then
                        return
                    end
                    iniciar(ev)
                end
                if a == 5 or a == 6 then
                    local sin = nil
                    if a == 6 then
                        sin = ev.getActionIndex()
                    end
                    local x, y, n = crudo(ev, sin)
                    est.ox = est.ox + (est.lx - x)
                    est.oy = est.oy + (est.ly - y)
                    est.lx, est.ly = x, y
                    est.n = n
                    if n > est.maxN then
                        est.maxN = n
                    end
                elseif a == 2 then
                    local x, y = crudo(ev)
                    est.lx, est.ly = x, y
                    est.x, est.y = x + est.ox, y + est.oy
                    local dx, dy = est.x - est.sx, est.y - est.sy
                    local d = math.sqrt(dx * dx + dy * dy)
                    if d > est.pd then
                        est.pd = d
                        est.px, est.py = est.x, est.y
                    end
                elseif a == 1 or a == 3 then
                    local dx, dy = est.x - est.sx, est.y - est.sy
                    local neto = math.sqrt(dx * dx + dy * dy)
                    if neto >= umbral then
                        dar(dx, dy)
                    elseif a == 1 and est.pd >= umbral * 1.2 then
                        local rx, ry = est.x - est.px, est.y - est.py
                        if math.sqrt(rx * rx + ry * ry) >= umbral * 0.8 then
                            dar(rx, ry)
                        end
                    elseif a == 1 and est.pd < umbral / 2 then
                        if est.maxN >= 3 then
                            alGesto("estado")
                        elseif est.maxN == 2 then
                            alGesto("centro")
                        else
                            alGesto("uno")
                        end
                    end
                    est.activo = false
                end
            end)
            return devolver
        end
    })
end

-- botones: lista de {etiqueta, funcion}. Devuelve true si la ventana se pudo abrir.
local function abrirGestos(ayuda, alGesto, botones, decir)
    cerrarGestos()
    local ok = pcall(function()
        local capa = LinearLayout(service)
        capa.setOrientation(1)
        capa.setBackgroundColor(0xFFFFFFFF)
        capa.setPadding(30, 30, 30, 30)
        local tv = TextView(service)
        tv.setText(ayuda)
        tv.setTextSize(18)
        tv.setTextColor(0xFF000000)
        capa.addView(tv)
        capa.setOnTouchListener(detectorGestos(true, alGesto))
        for _, b in ipairs(botones or {}) do
            local bt = Button(service)
            bt.setText(b[1])
            bt.setContentDescription(b[1])
            bt.onClick = function()
                b[2]()
            end
            pcall(function() bt.setOnTouchListener(detectorGestos(false, alGesto)) end)
            capa.addView(bt)
        end
        local d = Dialog(service)
        pcall(function() d.requestWindowFeature(1) end)
        d.setContentView(capa)
        d.setCancelable(false)
        local w = d.getWindow()
        w.setType(2032)
        pcall(function() w.clearFlags(2) end)
        pcall(function() w.addFlags(512) end)
        d.show()
        pcall(function() w.setLayout(-1, -1) end)
        ventanaGestos = d
    end)
    if not ok then
        ventanaGestos = nil
        return false
    end
    if decir then
        hablar(ayuda)
    end
    return true
end

local function probarGestos()
    local abierto = abrirGestos("Prueba de gestos. Desliza con dos dedos hacia cualquier lado, toca con dos dedos, o toca con tres dedos. Te dire lo que detecto y cuantos dedos vi.", function(g)
        if g == "centro" then
            hablar("Toque con dos dedos. Esto sirve para el centro.")
        elseif g == "estado" then
            hablar("Toque con tres dedos.")
        elseif g == "uno" then
            hablar("Toque con un dedo.")
        elseif dedosUltimo >= 2 then
            hablar("Dos dedos hacia " .. g)
        else
            hablar("Un dedo hacia " .. g .. ". Tambien cuenta.")
        end
    end, {
        {"Cerrar la prueba", function()
            cerrarGestos()
            hablar("Prueba cerrada.")
        end}
    }, true)
    if not abierto then
        hablar("No pude abrir la ventana de gestos en este telefono.")
    end
end
