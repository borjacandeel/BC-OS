-- BC OS — Hyprland (con GPU): escritorio Golden Gate con animaciones fluidas tipo macOS.
-- Sistema; personaliza en ~/.config/bc/hypr-user.lua (se carga al final si existe).
-- Atajos iguales que en la sesión sway: lista completa en /etc/bc/atajos.txt

---------------- Pantalla y entrada ----------------
-- Resolución NATIVA del monitor («preferred») y escala 1: «highrr» podía elegir otra resolución (la de más Hz) y
-- «auto» agrandaba todo en algunos monitores. La frecuencia más alta y la escala por ppp las aplica bc-display.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

local function leer(ruta) local f = io.open(ruta, "r"); if not f then return nil end; local s = f:read("*l"); f:close(); return s end
local home = os.getenv("HOME") or "/root"
local function instalado() local f = io.open("/etc/bc/sway/keyboard.conf", "r"); if not f then return nil end; local s = f:read("*a"); f:close(); return s:match("xkb_layout%s+(%a+)") end
local teclado = leer(home .. "/.config/bc/keyboard-layout") or instalado() or "es"      -- el elegido en Ajustes; si no, el de la instalación

-- Puntero: el de BC OS o el elegido en Ajustes ▸ Accesibilidad ▸ Puntero («tema tamaño»)
local pTema, pTam = (leer(home .. "/.config/bc/puntero") or ""):match("^([%w%-]+) (%d+)$")
hl.env("XCURSOR_THEME", pTema or "BC-cursors")
hl.env("XCURSOR_SIZE", pTam or "24")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("XDG_CURRENT_DESKTOP", "BC")

hl.config({
    input = {
        kb_layout = teclado,
        follow_mouse = 2,             -- como macOS: foco al hacer clic; la rueda va a la ventana bajo el puntero
        touchpad = { natural_scroll = true, tap_to_click = true, disable_while_typing = true },
    },
})

---------------- Aspecto: ventanas como en macOS ----------------
hl.config({
    general = {
        gaps_in = 6,
        gaps_out = 12,
        border_size = 0,              -- macOS no tiene borde de color: sombra y esquinas
        resize_on_border = true,
        extend_border_grab_area = 12,
        layout = "dwindle",
        allow_tearing = false,
    },
    decoration = {
        rounding = 16,               -- radio de ventana Golden Gate
        rounding_power = 2,          -- arco circular: el MISMO que dibujan las apps BC y la Terminal (con 4, squircle,
                                     -- el recorte no coincidía con su filo y las esquinas se veían cortadas y con halo)
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        dim_inactive = false,
        shadow = {
            enabled = true,
            range = 14,              -- integradas (Intel HD 620): con 26 había tirones; bc-render-apply lo sube con GPU dedicada
            render_power = 3,
            offset = "0 12",
            color = 0x55000000,
            color_inactive = 0x33000000,
        },
        blur = {
            enabled = true,          -- Liquid Glass real: desenfoque de lo que hay detrás
            size = 6,                -- fondo muy difuminado (solo luz y color); bc-render-apply lo sube con GPU dedicada
            passes = 2,
            noise = 0.01,
            contrast = 1.08,
            brightness = 1.05,
            vibrancy = 0.35,
            vibrancy_darkness = 0.0,
            popups = true,
            new_optimizations = true,
            -- xray: el cristal desenfoca el FONDO DE PANTALLA (que Hyprland desenfoca una vez y guarda), no lo que hay
            -- detrás en cada fotograma. Con «false» la capa de menús/paneles y la de widgets (pantalla completa)
            -- recalculaban un desenfoque de pantalla entera por fotograma: una Intel HD 620 no pasaba de 30 fps.
            xray = true,
        },
    },
    animations = { enabled = true },
    -- Sin gestión de color (solo sirve para HDR y cuesta en cada fotograma). El triple búfer automático
    -- (new_render_scheduling) daba más tirones en la Intel HD 620 del creador que el doble búfer: desactivado.
    -- direct_scanout: un juego o un vídeo a pantalla completa va directo a la pantalla, sin pasar por el compositor
    render = { new_render_scheduling = false, cm_enabled = false, direct_scanout = 1 },
    misc = {
        vrr = 2,                      -- frecuencia variable (FreeSync / G-Sync) solo a pantalla completa
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = 0x04111F,      -- lo que se ve un instante hasta que está el fondo: azul noche, no negro
        -- Arrastrar y redimensionar con el ratón: la ventana va pegada al puntero 1:1, como macOS (con animación iba por
        -- detrás del cursor con un muelle y se notaba lento)
        animate_manual_resizes = false,
        animate_mouse_windowdragging = false,
        focus_on_activate = true,
        -- Sin avisos fijos arriba a la derecha: BC OS arranca Hyprland con start-hyprland y pone XDG_CURRENT_DESKTOP=BC
        -- a propósito (bc-session); Hyprland lo señalaba como problema en cada inicio
        disable_watchdog_warning = true,
        -- Sin recarga automática: al actualizar, pacman sustituye este archivo y durante un instante no existe; Hyprland
        -- lo recargaba justo entonces y mostraba «cannot open hyprland.lua: no such file». Los cambios se aplican al
        -- reiniciar (bc-actualizar lo pide) o al momento con bc-render-apply.
        disable_autoreload = true,
        disable_xdg_env_checks = true,
        disable_hyprland_guiutils_check = true,
        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
    },
    dwindle = { preserve_split = true },
    cursor = { inactive_timeout = 0 },
})

---------------- Animaciones (curvas tipo macOS: rápidas al empezar, suaves al terminar) ----------------
-- «speed» va en décimas de segundo: 2,2 = 220 ms. macOS es casi instantáneo pero animado (150–300 ms); antes había 600 ms.
hl.curve("mac",       { type = "bezier", points = { {0.25, 1.0}, {0.5, 1.0} } })      -- ease-out
hl.curve("macIn",     { type = "bezier", points = { {0.42, 0.0}, {1.0, 1.0} } })      -- ease-in (salidas)
hl.curve("macInOut",  { type = "bezier", points = { {0.42, 0.0}, {0.58, 1.0} } })
hl.curve("muelle",    { type = "spring", mass = 1, stiffness = 420, damping = 35 })    -- rebote leve y rápido (abrir, ~0,2 s)
-- Muelles de Apple (SwiftUI): rigidez k = (2π/duración)², amortiguamiento c = 2·ζ·√k, ζ = 1 − rebote.
-- Arrancan con velocidad 0 (sin el «golpe» de una ease-out) y frenan como en macOS.
hl.curve("suave",     { type = "spring", mass = 1, stiffness = 247, damping = 31.4 })  -- .smooth 0,4 s
hl.curve("salida",    { type = "spring", mass = 1, stiffness = 632, damping = 50.3 })  -- .smooth 0,25 s (cerrar)
hl.curve("espacio",   { type = "spring", mass = 1, stiffness = 171, damping = 26.2 })  -- .smooth 0,48 s (escritorios)
hl.curve("lineal",    { type = "bezier", points = { {0, 0}, {1, 1} } })

hl.animation({ leaf = "global",        enabled = true, speed = 2.5, bezier = "mac" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 2.2, spring = "muelle",  style = "popin 88%" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 1.5, spring = "salida",   style = "popin 90%" })
hl.animation({ leaf = "windowsMove",   enabled = true, speed = 2.0, spring = "muelle" })
hl.animation({ leaf = "fadeIn",        enabled = true, speed = 1.6, spring = "suave" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = 1.3, spring = "salida" })
hl.animation({ leaf = "fadeSwitch",    enabled = true, speed = 1.8, spring = "suave" })
hl.animation({ leaf = "fadeShadow",    enabled = true, speed = 1.8, spring = "suave" })
hl.animation({ leaf = "fadeDim",       enabled = true, speed = 1.8, spring = "suave" })
-- Capas (barra, Dock, menús, paneles): solo fundido; escalar capas de pantalla completa costaba mucho a la GPU
-- (los paneles BC ya hacen su propia entrada con escala dentro de la capa)
hl.animation({ leaf = "layersIn",      enabled = true, speed = 1.7, spring = "suave",     style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 1.2, spring = "salida",   style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.5, spring = "suave" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.2, spring = "salida" })
-- Cambio de escritorio: deslizamiento lateral como los Spaces de macOS
hl.animation({ leaf = "workspaces",    enabled = true, speed = 2.8, spring = "espacio", style = "slide" })
-- Minimizar (escritorio especial): baja hacia el Dock
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.6, spring = "suave", style = "slidevert" })
hl.animation({ leaf = "border",        enabled = false, speed = 1, bezier = "lineal" })
hl.animation({ leaf = "zoomFactor",    enabled = true, speed = 5,   bezier = "mac" })

---------------- Reglas ----------------
-- Como macOS: todas las ventanas flotan, centradas (el modo mosaico se activa con Súper+Mayús+Espacio)
-- Modo de ventanas (bc-wm-mode): «floating» (por defecto, como macOS) o «tiling» (mosaico)
local modo = leer(home .. "/.config/bc/layout-mode") or "floating"
if modo ~= "tiling" then hl.window_rule({ name = "flotar", match = { class = ".*" }, float = true }) end
hl.window_rule({ name = "centrar",      match = { class = ".*", float = true }, center = true })
-- Las apps de BC dibujan su marco con el mismo radio (16): Hyprland las recorta igual y les da la sombra de macOS
hl.window_rule({ name = "panel-archivos", match = { class = "^bc-chooser$" }, float = true })   -- Abrir/Guardar, también en mosaico
hl.window_rule({ name = "no-maximizar", match = { class = ".*" }, suppress_event = "maximize" })
-- Superficies del panel (barra, Dock, menús, avisos): vidrio con el desenfoque del compositor
hl.layer_rule({ name = "bc-vidrio", match = { namespace = "^bc-(popups|dock|notify|topbar|center|desktop|envio-aviso)$" }, blur = true, ignore_alpha = 0.02 })
-- Sin animación de Hyprland en las capas que BC Shell ya anima por su cuenta (menús, Spotlight, Mission Control,
-- selector de apps, genio, avisos, volumen…): antes se veían DOS fundidos a la vez (más lentos que macOS) y Hyprland
-- mezclaba una capa de pantalla completa en cada fotograma de la apertura.
hl.layer_rule({ name = "bc-capa-sin-anim", match = { namespace = "^bc-(wallpaper|desktop|chrome|full|hot|hotcorner|popups|mission|switcher|genie|osd|notify|captura|tint|center|stage|autorizar|envio|envio-aviso|halo|novedades)$" }, no_anim = true })

---------------- Gestos (siguen al dedo) ----------------
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

---------------- Atajos ----------------
local mod = "SUPER"
local function b(k, d, o) hl.bind(k, d, o) end
local sh = hl.dsp.exec_cmd
b("CTRL + Return", sh("bc-terminal"))
b(mod .. " + Return", sh("bc-terminal"))
b(mod .. " + E", sh("bc-shell --app files"))
b("CTRL + space", sh("bc-ctl spotlight"))
b(mod .. " + space", sh("bc-ctl spotlight"))
b(mod .. " + ALT + space", sh("bc-ctl assistant"))
b("F4", sh("bc-ctl launchpad"))
b("F3", sh("bc-ctl mission"))
b("CTRL + up", sh("bc-ctl mission"))
b("CTRL + down", sh("bc-ctl mission"))
b(mod .. " + SHIFT + N", sh("bc-ctl notifications"))
b("F11", sh("bc-ctl desktop"))
b(mod .. " + SHIFT + C", sh("bc-ctl center"))
b(mod .. " + SHIFT + V", sh("bc-ctl clipboard"))
b("CTRL + " .. mod .. " + Q", sh("bc-ctl lock"))
b(mod .. " + SHIFT + E", sh("bc-ctl power logout"))
b(mod .. " + F1", sh("mousepad /etc/bc/atajos.txt"))
-- ⌘ como en macOS: Súper+letra llega a la app enfocada como Ctrl+letra (copiar, pegar, cortar, deshacer, todo,
-- guardar, buscar, pestañas, ventana nueva, abrir, imprimir, recargar, barra de direcciones, negrita, cursiva…).
-- Así ⌘C/⌘V valen en Firefox, apps GTK/Qt y las apps de BC OS. ⌘Q y ⌘W cierran la ventana, ⌘M la minimiza.
-- En las terminales Ctrl+C interrumpe: allí ⌘C/⌘V/⌘T/⌘N/⌘F/⌘K/⌘A van como Ctrl+Mayús (lo que usan para copiar,
-- pegar, pestaña…) y el resto no se envía (⌘Z no suspende el programa).
local terminales = { ["bc-terminal"] = true, ["com.mitchellh.ghostty"] = true, ["Alacritty"] = true, ["foot"] = true,
                     ["kitty"] = true, ["org.wezfurlong.wezterm"] = true, ["org.gnome.Console"] = true, ["xterm"] = true }
local enTerminal = { C = true, V = true, T = true, N = true, F = true, K = true, A = true, plus = true, minus = true }
local function cmd(k, extra)
    return function()
        local w = hl.get_active_window()
        if w and terminales[w.class] then
            if extra ~= "" or not enTerminal[k] then return end
            local m = (k == "plus" or k == "minus") and "CTRL" or "CTRL SHIFT"
            hl.dispatch(hl.dsp.send_shortcut({ mods = m, key = k }))
        else
            hl.dispatch(hl.dsp.send_shortcut({ mods = "CTRL" .. extra, key = k }))
        end
    end
end
for _, k in ipairs({ "C", "V", "X", "Z", "A", "S", "F", "G", "T", "N", "O", "P", "R", "L", "K", "D", "B", "I", "U", "Y", "J", "comma", "period", "plus", "minus" }) do
    b(mod .. " + " .. k, cmd(k, ""))
end
for _, k in ipairs({ "Z", "T", "G", "P" }) do
    b(mod .. " + SHIFT + " .. k, cmd(k, " SHIFT"))
end
-- Ventanas (Hyprland anima el cierre por sí mismo)
b(mod .. " + Q", hl.dsp.window.close())
b(mod .. " + W", hl.dsp.window.close())   -- mismos atajos en todos los entornos (también bspwm): Súper+W cierra
b("CTRL + Q", hl.dsp.window.close())
b("CTRL + " .. mod .. " + F", hl.dsp.window.fullscreen({ action = "toggle" }))   -- ⌃⌘F, como macOS
b(mod .. " + M", sh("bc-ctl minimize"))
b(mod .. " + H", sh("bc-ctl hide"))
b(mod .. " + ALT + H", sh("bc-ctl hide-others"))
b("CTRL + ALT + Escape", sh("bc-ctl forcequit"))
b("CTRL + " .. mod .. " + space", sh("bc-ctl emoji"))
-- Dictado: Control dos veces seguidas (como macOS; el panel oye este aviso) o Súper+F5
b("CTRL + Control_L", hl.dsp.event("bc-control"), { release = true, non_consuming = true })
b("CTRL + Control_R", hl.dsp.event("bc-control"), { release = true, non_consuming = true })
b(mod .. " + F5", sh("bc-ctl dictation"))
b(mod .. " + SHIFT + F", hl.dsp.window.float({ action = "toggle" }))
b(mod .. " + SHIFT + space", sh("bc-wm-mode toggle"))
b(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
b(mod .. " + right", hl.dsp.focus({ direction = "right" }))
b(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
b(mod .. " + down",  hl.dsp.focus({ direction = "down" }))
b(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
b(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
b(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
b(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))
-- Como macOS: Ctrl+←/→ cambia de escritorio
b("CTRL + left",  hl.dsp.focus({ workspace = "m-1" }))
b("CTRL + right", hl.dsp.focus({ workspace = "m+1" }))
for i = 1, 9 do
    b(mod .. " + " .. i,          hl.dsp.focus({ workspace = i }))
    b("CTRL + " .. i,             hl.dsp.focus({ workspace = i }))
    b(mod .. " + ALT + " .. i,    hl.dsp.window.move({ workspace = i }))   -- (⌘⇧3/4/5 son las capturas, como macOS)
    b("CTRL + SHIFT + " .. i,     hl.dsp.window.move({ workspace = i }))
end
-- Selector de apps (⌘Tab)
b("ALT + Tab", sh("bc-ctl switcher"))
b("ALT + SHIFT + Tab", sh("bc-ctl switcher-back"))
b(mod .. " + Tab", sh("bc-ctl switcher"))
-- Arrastrar con Ctrl/Súper: mover (izquierdo) y redimensionar (derecho)
b(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
b(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
b("CTRL + mouse:272", hl.dsp.window.drag(), { mouse = true })
b("CTRL + mouse:273", hl.dsp.window.resize(), { mouse = true })
-- Mosaico al arrastrar a los bordes (como macOS): BC Shell necesita saber cuándo se pulsa y se suelta el botón
-- izquierdo; estos atajos no se quedan el clic (non_consuming) y valen con cualquier modificador
b("mouse:272", hl.dsp.event("bc-boton-1"), { non_consuming = true, ignore_mods = true })
b("mouse:272", hl.dsp.event("bc-boton-0"), { non_consuming = true, ignore_mods = true, release = true })
-- Agitar el ratón para encontrar el puntero (como macOS): varios vaivenes rápidos en horizontal avisan a BC Shell,
-- que agranda el puntero un momento. Se comprueba aquí dentro (sin procesos ni consultas por el socket).
do
    local lx, dir, flips, dist, t0, now = nil, 0, 0, 0, 0, 0
    hl.timer(function()
        now = now + 50
        local p = hl.get_cursor_pos()
        if not p then return end
        if lx then
            local dx = p.x - lx
            if math.abs(dx) > 28 then
                local d = dx > 0 and 1 or -1
                if d ~= dir then
                    if now - t0 > 800 then flips, dist, t0 = 0, 0, now end
                    flips, dir = flips + 1, d
                end
                dist = dist + math.abs(dx)
                if flips >= 4 and dist > 900 then
                    hl.dispatch(hl.dsp.event("bc-agitar"))
                    flips, dist, t0 = 0, 0, now
                end
            end
        end
        lx = p.x
    end, { timeout = 50, type = "repeat" })
end
-- Multimedia y capturas
b("XF86AudioRaiseVolume", sh("sh -c 'wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+; bc-ctl osd volume'"), { locked = true, repeating = true })
b("XF86AudioLowerVolume", sh("sh -c 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-; bc-ctl osd volume'"), { locked = true, repeating = true })
b("XF86PowerOff", sh("bc-ctl power poweroff"))      -- botón de encendido: pregunta antes de apagar
b("XF86AudioMute", sh("sh -c 'wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle; bc-ctl osd volume'"), { locked = true })
b("XF86MonBrightnessUp", sh("sh -c 'brightnessctl -c backlight set 5%+; bc-ctl osd brightness'"), { locked = true, repeating = true })
b("XF86MonBrightnessDown", sh("sh -c 'brightnessctl -c backlight set 5%-; bc-ctl osd brightness'"), { locked = true, repeating = true })
b("XF86AudioPlay", sh("playerctl play-pause"), { locked = true })
b("XF86AudioNext", sh("playerctl next"), { locked = true })
b("XF86AudioPrev", sh("playerctl previous"), { locked = true })
-- Capturas como macOS: ⌘⇧3 pantalla · ⌘⇧4 zona o ventana (clic) · ⌘⇧5 panel · con ⌃, solo al portapapeles
b(mod .. " + SHIFT + 3", sh("bc-screenshot pantalla"))
b(mod .. " + SHIFT + 4", sh("bc-screenshot area"))
b(mod .. " + SHIFT + 5", sh("bc-ctl screenshot"))
b(mod .. " + CTRL + SHIFT + 3", sh("bc-screenshot -c pantalla"))
b(mod .. " + CTRL + SHIFT + 4", sh("bc-screenshot -c area"))
b("Print", sh("bc-screenshot pantalla"))
b(mod .. " + SHIFT + S", sh("bc-screenshot area"))
b("ALT + Print", sh("bc-screenshot ventana"))

---------------- Arranque de la sesión ----------------
hl.on("hyprland.start", function()
    hl.exec_cmd("sh -c 'sleep 5; : > \"$XDG_RUNTIME_DIR/bc-escritorio-listo\"'")   -- bc-session: Hyprland ha arrancado bien
    local fondo = leer(home .. "/.config/bc/wallpaper") or "/usr/share/bc/wallpapers/liquid-abismo.jpg"
    hl.exec_cmd("swaybg -m fill -i '" .. fondo:gsub("'", "") .. "'")
    hl.exec_cmd("bc-display watch")
    -- Portales (diálogos Abrir/Guardar de BC): el servicio de usuario necesita la pantalla Wayland y el escritorio
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XCURSOR_THEME XCURSOR_SIZE QT_QPA_PLATFORM")
    hl.exec_cmd("sh -c 'sleep 2; bc-render-apply'")   -- BC Adaptive Renderer: efectos del compositor según el nivel
    hl.exec_cmd("bc-vbox-sesion")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("bc-idle")   -- inactividad: apagar pantalla, bloquear y reposo (Ajustes ▸ Batería y energía)
    -- Panel de BC Shell: se relanza si termina; si cae con la pantalla bloqueada, swaylock la protege
    hl.exec_cmd("bc-session --panel")
end)

-- Personalización del usuario
local usuario = home .. "/.config/bc/hypr-user.lua"
if io.open(usuario, "r") then dofile(usuario) end
