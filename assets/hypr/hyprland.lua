-- msbos — Hyprland (config em Lua)
--
-- O Hyprland 0.57+ deste Fedora lê ~/.config/hypr/hyprland.lua; o antigo
-- hyprland.conf (hyprlang) não é mais lido pelo compositor. Arquivo instalado
-- uma única vez: os atalhos e os tempos são do usuário.
--
-- Super faz o papel do Command do macOS. O shell (barra, launcher e dock) é o
-- quickshell do próprio repo (assets/quickshell); o atalho do launcher fala
-- com ele por `quickshell ipc call launcher toggle`.
--
-- Validar sem abrir sessão:  Hyprland --verify-config
-- Recarregar na sessão:      hyprctl reload   (e conferir: hyprctl configerrors)

------------------
---- MONITORES ----
------------------

-- Resolução preferida do EDID, escala automática. Quem tem mais de um monitor
-- acrescenta uma chamada por saída (confira o nome com `hyprctl monitors all`).
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

-------------------------------
---- AMBIENTE DA SESSÃO  ------
-------------------------------

-- O Qt do Fedora já traz o platform theme do KDE (plasma-integration): os apps
-- KDE/Qt mantêm o Breeze Dark de sempre.
hl.env("XCURSOR_THEME", "breeze_cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORMTHEME", "kde")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")

-----------------------
---- APARÊNCIA  ------
-----------------------

hl.config({
    general = {
        gaps_in     = 2,
        gaps_out    = 4,
        border_size = 2,
        col = {
            active_border   = "rgba(8ec7ffff)",
            inactive_border = "rgba(3a3a40ff)",
        },
        resize_on_border = true,
        allow_tearing    = false,
        layout           = "dwindle",
    },

    decoration = {
        rounding         = 6,
        active_opacity   = 1.0,
        inactive_opacity = 0.97,

        shadow = {
            enabled      = true,
            range        = 12,
            render_power = 3,
            color        = 0x55000000,
        },

        blur = {
            enabled   = true,
            size      = 6,
            passes    = 3,
            noise     = 0.05,
            contrast  = 1.0,
            brightness = 1.0,
            vibrancy  = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },

    input = {
        kb_layout   = "br",
        follow_mouse = 1,
        sensitivity  = 0,
        touchpad = {
            natural_scroll       = true,
            tap_to_click         = true,
            clickfinger_behavior = true,
        },
    },

    misc = {
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        force_default_wallpaper  = 0,
        focus_on_activate        = true,
    },

    dwindle = {
        preserve_split = true,
    },
})

-- Curvas "macOS": saída rápida, entrada amortecida.
hl.curve("msbos_smooth", { type = "bezier", points = { {0.25, 0.46}, {0.45, 0.94} } })
hl.curve("msbos_out",    { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })

-- speed é a DURAÇÃO em decissegundos (1 = 100 ms): número menor, animação
-- mais curta. O msbos usa 2–3 (200–300 ms) para o desktop parecer imediato.
hl.animation({ leaf = "global",    enabled = true, speed = 3,    bezier = "msbos_smooth" })
hl.animation({ leaf = "windows",   enabled = true, speed = 3,    bezier = "msbos_out", style = "popin 90%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2,   bezier = "msbos_smooth", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2,  bezier = "msbos_smooth" })
hl.animation({ leaf = "border",    enabled = true, speed = 3,    bezier = "default" })
hl.animation({ leaf = "fade",      enabled = true, speed = 3,    bezier = "msbos_smooth" })
hl.animation({ leaf = "layers",    enabled = true, speed = 2,    bezier = "msbos_smooth" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3,   bezier = "msbos_smooth", style = "slide" })

-- Três dedos no touchpad trocam de workspace (como no macOS).
hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

---------------------
---- AUTOSTART  -----
---------------------

hl.on("hyprland.start", function()
    -- shell do msbos (menu bar + Dock do macOS): macshell-start espera o
    -- compositor, não sobe uma segunda cópia e reinicia o shell se ele cair
    hl.exec_cmd("sh $HOME/.local/bin/macshell-start")
    -- papel de parede do msbos (swaybg lendo /usr/share/msbos-walls)
    hl.exec_cmd("msbos-wallpaper")
    -- bloqueio por inatividade
    hl.exec_cmd("hypridle")
    -- agente polkit do Hyprland (o pkexec depende dele para abrir a janela).
    -- O pacote traz a unit de usuário hyprpolkitagent.service + ativação por
    -- D-Bus; subir pela unit evita um segundo processo quando o D-Bus ativar.
    hl.exec_cmd("systemctl --user start hyprpolkitagent.service")
    -- portais e apps D-Bus herdam o ambiente da sessão
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
end)

---------------------
---- ATALHOS  ------
---------------------

local mod      = "SUPER"
local terminal = "alacritty"

-- apps
local qs = "qs -c MacShell ipc call "

hl.bind(mod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + Space",  hl.dsp.exec_cmd(qs .. "spotlight toggle"))
hl.bind(mod .. " + V",      hl.dsp.exec_cmd(qs .. "spotlight clipboard"))
hl.bind(mod .. " + period", hl.dsp.exec_cmd(qs .. "spotlight emoji"))
hl.bind(mod .. " + B",      hl.dsp.exec_cmd("brave-browser"))
hl.bind(mod .. " + E",      hl.dsp.exec_cmd("zed"))
hl.bind(mod .. " + F",      hl.dsp.exec_cmd("dolphin"))

-- janelas
hl.bind(mod .. " + Q", hl.dsp.window.close())
hl.bind(mod .. " + W", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + J", hl.dsp.layout("togglesplit"))
hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))
hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))

-- workspaces 1..5 (os "espaços" do macOS)
for i = 1, 5 do
    hl.bind(mod .. " + " .. i,         hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end

-- captura de tela: o MacShell desenha o seletor de região (usa grim/slurp)
hl.bind("Print",             hl.dsp.exec_cmd(qs .. "screenshot region"))
hl.bind(mod .. " + SHIFT + Print", hl.dsp.exec_cmd(qs .. "screenshot screen"))
-- troca de wallpaper do shell (grava e aplica; usa o swaybg do msbos se faltar awww)
hl.bind(mod .. " + CTRL + W", hl.dsp.exec_cmd(qs .. "wallpapers toggle"))
-- Alt+Tab do shell (previews de janela)
hl.bind("ALT + TAB", hl.dsp.exec_cmd(qs .. "switcher next"))

-- sessão
-- MacLock (tela de bloqueio no mesmo estilo) com fallback para o hyprlock
hl.bind(mod .. " + L", hl.dsp.exec_cmd(
    "sh -c 'test -f $HOME/.config/quickshell/MacLock/lock-via-ipc.sh && " ..
    "sh $HOME/.config/quickshell/MacLock/lock-via-ipc.sh || hyprlock'"))
hl.bind(mod .. " + SHIFT + M", hl.dsp.exit())
hl.bind(mod .. " + SHIFT + R", hl.dsp.reload_config())

-- hardware
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioPlay",         hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext",         hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev",         hl.dsp.exec_cmd("playerctl previous"),   { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { locked = true, repeating = true })

-- mouse: arrastar e redimensionar com Super
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-------------------------------
---- VIDRO DO SHELL  ---------
-------------------------------

-- O MacShell desenha as superfícies em vidro e conta com o blur do compositor
-- atrás delas. Os namespaces são os que ele registra em cada camada: barra
-- (macbarbg), Dock (macdock) e Spotlight (macspot).
hl.layer_rule({ name = "macbarbg", match = { namespace = "macbarbg" }, blur = true, ignore_alpha = 0.05, no_anim = true })
hl.layer_rule({ name = "macdock",  match = { namespace = "macdock" },  blur = true, ignore_alpha = 0.2,  no_anim = true })
hl.layer_rule({ name = "macspot",  match = { namespace = "macspot" },  blur = true, ignore_alpha = 0.05, no_anim = true })
-- o seletor de recorte do screenshot não deve aparecer com fade
hl.layer_rule({ name = "macshot",  match = { namespace = "macshot" },  no_anim = true })

-----------------------
---- REGRAS  ----------
-----------------------

-- diálogos flutuam (o dwindle empilharia tudo em tiling)
hl.window_rule({ name = "msbos-float-pavucontrol", match = { class = "^(pavucontrol)$" },  float = true })
hl.window_rule({ name = "msbos-float-nm-editor",   match = { class = "^(nm-connection-editor)$" }, float = true })
hl.window_rule({ name = "msbos-float-open-file",   match = { title = "^(Open File)(.*)$" }, float = true })
hl.window_rule({ name = "msbos-float-save-file",   match = { title = "^(Save File)(.*)$" }, float = true })

-- o XwaylandVideoBridge vira janela fantasma em sessão sem tray do Plasma; o
-- msbos já o desliga no autostart, e aqui ele nunca aparece.
hl.window_rule({
    name  = "msbos-xwayland-videobridge",
    match = { class = "^(org.kde.xwaylandvideobridge)$" },
    float = true,
    no_focus = true,
})
