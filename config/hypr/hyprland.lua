-- Config Hyprland (format Lua natif, Hyprland ≥ 0.55).
-- Traduction de ~/.config/niri/config.kdl, sans les binds molette pour changer
-- de workspace. Recharger : hyprctl reload

local mod    = "SUPER"
local shift  = "SUPER + SHIFT"
local ctrl   = "SUPER + CTRL"
local mctrl  = "SUPER + SHIFT + CTRL"

local term   = "foot"
local menu   = "dotsh ipc call island launcher" -- launcher de l'îlot (shell Dot, ~/.local/src/dot-rs)
local helper = "~/.local/bin/hypr-helper"

local function key(mods, k) return mods .. " + " .. k end
local function run(cmd) return hl.dsp.exec_cmd(cmd) end

-- Flèches puis touches vim : les deux jeux reçoivent les mêmes binds.
local arrows = { { "Left", "l" }, { "Down", "d" }, { "Up", "u" }, { "Right", "r" } }
local vimish = { { "H", "l" }, { "J", "d" }, { "K", "u" }, { "L", "r" } }

local function directions(fn)
    for _, p in ipairs(arrows) do fn(p[1], p[2]) end
    for _, p in ipairs(vimish) do fn(p[1], p[2]) end
end

-- ── Moniteurs ────────────────────────────────────────────────────────────────
-- Chaque PC a sa copie de ce fichier (install.sh ne l'écrase pas) : y fixer ses écrans.
hl.monitor({ output = "eDP-1", mode = "highrr", position = "0x0", scale = 1.25 })
hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "auto-right", scale = 1.0 })
hl.monitor({ output = "DP-1", mode = "preferred", position = "auto-right", scale = 1.0 }) -- USB-C
hl.monitor({ output = "DP-2", mode = "preferred", position = "auto-right", scale = 1.0 }) -- USB-C
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.25 })

-- ── Environnement ────────────────────────────────────────────────────────────
-- Les raccourcis héritent du PATH de Hyprland, pas de celui du shell interactif.
do
    local bin = os.getenv("HOME") .. "/.local/bin"
    local path = os.getenv("PATH") or "/usr/local/bin:/usr/bin"
    if not (":" .. path .. ":"):find(":" .. bin .. ":", 1, true) then
        hl.env("PATH", bin .. ":" .. path)
    end
end

-- Bus D-Bus de session. Sur Artix rien n'en exporte l'adresse au login : les
-- applis GTK le retrouvent via Xwayland (autolaunch), mais Chromium et Electron
-- (Equibop, Brave, T3 Code…) remplacent une adresse absente par « disabled: »
-- et perdent notifications et portails. On exporte donc toujours une adresse :
-- le bus déjà en place s'il répond, sinon un bus démarré ici.
do
    -- Hyprland récupère lui-même ses enfants : os.execute ne voit jamais leur
    -- code de sortie, d'où la lecture de la sortie.
    local function alive(address)
        local p = io.popen(("dbus-send --bus='%s' --dest=org.freedesktop.DBus --print-reply "
            .. "/org/freedesktop/DBus org.freedesktop.DBus.GetId 2>/dev/null"):format(address))
        local reply = p:read("a")
        pcall(p.close, p)
        return reply:find("string") ~= nil
    end
    local current = os.getenv("DBUS_SESSION_BUS_ADDRESS") or ""
    if not current:find("^unix:") then
        local runtime = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
        local candidates = { "unix:path=" .. runtime .. "/bus" }
        -- Bus lancé par l'autolaunch X11 avant que cette config ne l'exporte.
        local id = io.open("/etc/machine-id")
        if id then
            local file = io.open(os.getenv("HOME") .. "/.dbus/session-bus/" .. id:read("l") .. "-0")
            id:close()
            if file then
                local address = file:read("a"):match("DBUS_SESSION_BUS_ADDRESS='([^']+)'")
                file:close()
                if address then table.insert(candidates, address) end
            end
        end
        local address
        for _, candidate in ipairs(candidates) do
            if alive(candidate) then
                address = candidate
                break
            end
        end
        if not address then
            address = candidates[1]
            -- --fork ne rend la main qu'une fois le bus prêt à accepter des clients.
            os.execute(("rm -f '%s/bus'; dbus-daemon --session --address='%s' --fork --nopidfile --syslog-only")
                :format(runtime, address))
        end
        hl.env("DBUS_SESSION_BUS_ADDRESS", address)
    end
end
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")

hl.config({
    xwayland = {
        enabled = true,
        -- Apps X11 rendues à l'échelle 1 puis agrandies par Hyprland : évite le flou et
        -- les fenêtres mal dimensionnées avec le scale 1 (AnyDesk, etc.).
        force_zero_scaling = true,
    },
})

-- ── Démarrage ────────────────────────────────────────────────────────────────
hl.on("hyprland.start", function()
    -- Afficher le shell immédiatement ; les services se chargent en arrière-plan.
    -- Shell Dot, relancé s'il s'arrête : îlot, fond, notifications, verrouillage, captures.
    hl.exec_cmd("~/.local/bin/dot-shell")
    -- La vue d'ensemble en plugin Hyprland, recompilée si Hyprland a changé de version.
    hl.exec_cmd("~/.local/src/dot-rs/hypr/load.sh")
    -- Reçoit les partages du téléphone, sur le PC où c'est installé.
    hl.exec_cmd("systemctl --user cat dot-drop >/dev/null 2>&1 && systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE && systemctl --user restart dot-drop")
    -- Historique du presse-papiers pour Super+Shift+V.
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    -- Avec systemd (Arch), pipewire est un service utilisateur : on ne le lance que sans systemd (Artix).
    hl.exec_cmd("[ -d /run/systemd/system ] || pipewire")
    -- Secret Service (libsecret) : sans lui, Electron (T3 Code…) n'a pas de stockage sécurisé.
    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
end)

-- ── Entrées ──────────────────────────────────────────────────────────────────
hl.config({
    input = {
        kb_layout          = "fr",
        numlock_by_default = true,
        follow_mouse       = 1,
        touchpad           = {
            tap_to_click   = true,
            natural_scroll = true,
        },
    },
})

-- La souris du téléphone (Télécommande) : il accélère déjà lui-même.
hl.device({ name = "dot-remote-1", accel_profile = "flat", sensitivity = 0 })

-- Gestes touchpad : balayage horizontal à 3 doigts = changer de workspace
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
-- Vue d'ensemble Dot : 3 doigts vers le haut l'ouvrent, vers le bas la ferment.
-- La vue d'ensemble : le plugin de Dot (vignettes vivantes de chaque bureau), sinon celle de dotsh.
local function overview(what)
    return function()
        if hl.plugin.dot then hl.plugin.dot.overview(what) else hl.exec_cmd("dotsh ipc call overview " .. what) end
    end
end
hl.gesture({ fingers = 3, direction = "up", action = overview("open") })
hl.gesture({ fingers = 3, direction = "down", action = overview("close") })

-- ── Apparence : espacements légers et coins arrondis ───────────────────────
hl.config({
    general    = {
        gaps_in     = 5,
        gaps_out    = 10,
        border_size = 0,
        layout      = "dwindle",
    },
    decoration = {
        -- Coins continus plutôt que des quarts de cercle.
        rounding       = 16,
        rounding_power = 2.6,
        dim_around     = 0.18,
        shadow         = {
            enabled        = true,
            range          = 34,
            render_power   = 3,
            color          = 0x66000000,
            color_inactive = 0x38000000,
            offset         = { 0, 10 },
        },
        -- Dot est opaque : pas de verre, donc pas de flou à payer.
        blur           = { enabled = false },
    },
    animations = { enabled = true },
    dwindle    = { preserve_split = true },
    misc       = {
        disable_hyprland_logo      = true,
        disable_splash_rendering   = true,
        force_default_wallpaper    = 0,
        -- Un locker planté peut être relancé (hyprlock depuis un TTY).
        allow_session_lock_restore = true,
    },
})

-- Rapide et sans rebond : on doit sentir la réponse, pas la regarder.
hl.curve("settle", { type = "spring", mass = 1, stiffness = 420, damping = 42 })
hl.curve("glide", { type = "bezier", points = { { 0.22, 1 }, { 0.36, 1 } } })
hl.curve("leave", { type = "bezier", points = { { 0.4, 0 }, { 1, 1 } } })
hl.animation({ leaf = "global", enabled = true, speed = 2, bezier = "glide" })
hl.animation({ leaf = "windows", enabled = true, speed = 1.6, spring = "settle" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 1.6, spring = "settle", style = "popin 96%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 0.8, bezier = "leave", style = "popin 97%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1, bezier = "glide" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 0.8, bezier = "glide" })
hl.animation({ leaf = "fade", enabled = true, speed = 1.2, bezier = "glide" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.8, spring = "settle", style = "slide" })
hl.animation({ leaf = "border", enabled = false })
hl.animation({ leaf = "layers", enabled = true, speed = 1, bezier = "glide", style = "fade" })

-- ── Règles de fenêtres ───────────────────────────────────────────────────────
-- Les fenêtres flottantes ont des coins légèrement plus arrondis.
hl.window_rule({
    name     = "floating-rounding",
    match    = { float = true },
    rounding = 18,
})
hl.window_rule({
    name  = "firefox-pip",
    match = { class = "^(firefox)$", title = "^(Picture-in-Picture)$" },
    float = true,
})
hl.window_rule({
    name    = "foot-opacity",
    match   = { class = "^(foot)$" },
    opacity = "0.9 0.9",
})
-- wifi-gui : petit rectangle flottant au centre de l'écran
hl.window_rule({
    name  = "wifi-gui-float",
    match = { class = "^(wifi-gui)$" },
    float = true,
    size  = "420 560",
    move  = "monitor_w/2-210 monitor_h/2-280",
})
-- Surfaces Dot : elles s'animent elles-mêmes ; un fondu d'Hyprland en plus
-- saccaderait, et se retrouverait dans les captures.
for _, namespace in ipairs({ "dot-island", "dot-wallpaper", "dot-overview", "dot-screenshot" }) do
    hl.layer_rule({ name = namespace .. "-no-anim", match = { namespace = "^" .. namespace .. "$" }, no_anim = true })
end
-- Spotify (web-app Brave) toujours sur le workspace S (11)
hl.window_rule({
    name      = "spotify-ws",
    match     = { class = "^(brave-pjibgclleladliembfgfagdaldikeohf-Default)$" },
    workspace = "11",
})

-- ── Binds ────────────────────────────────────────────────────────────────────
-- Apps
hl.bind(key(mod, "Return"), run(term))
hl.bind(key(mod, "D"), run(menu))
hl.bind(key(mod, "Space"), run(menu))
hl.bind(key(mod, "E"), run("dotsh ipc call island files")) -- fichiers (Thunar : thunar)
hl.bind(key(mod, "N"), run("dotsh ipc call island control")) -- centre de contrôle
hl.bind(key(mod, "W"), run("dotsh ipc call island wifi"))    -- directement la page Wi-Fi
hl.bind("SUPER + ALT + N", run("dotsh ipc call island control"))
hl.bind("SUPER + ALT + B", run("dotsh ipc call island bluetooth"))
hl.bind("SUPER + ALT + A", run("dotsh ipc call island sound"))
hl.bind("SUPER + ALT + P", run("dotsh ipc call island power"))
hl.bind(key(mod, "P"), run("dotsh ipc call island packages")) -- yay : mettre à jour, installer, supprimer
hl.bind(key(mod, "M"), run("dotsh ipc call island monitor")) -- moniteur : CPU, GPU, RAM
hl.bind("CTRL + SHIFT + Escape", run("dotsh ipc call island monitor"))
hl.bind("SUPER + ALT + L", run("dotsh ipc call lock lock"))
hl.bind(key(shift, "L"), run("dotsh ipc call lock lock"))
hl.bind("SUPER + ALT + S", run("pkill orca || exec orca"), { locked = true })

-- Média / luminosité (fonctionnent écran verrouillé)
local lockrep = { locked = true, repeating = true }
local lock    = { locked = true }
hl.bind("XF86AudioRaiseVolume", run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.0"), lockrep)
hl.bind("XF86AudioLowerVolume", run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1-"), lockrep)
hl.bind("XF86AudioMute", run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), lock)
hl.bind("XF86AudioMicMute", run("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), lock)
for _, p in ipairs({ { "Play", "play-pause" }, { "Stop", "stop" }, { "Prev", "previous" }, { "Next", "next" } }) do
    hl.bind("XF86Audio" .. p[1], run("playerctl " .. p[2]), lock)
end
hl.bind("XF86MonBrightnessUp", run("dotsh ipc call brightness up"), lockrep)
hl.bind("XF86MonBrightnessDown", run("dotsh ipc call brightness down"), lockrep)

-- Fenêtres
hl.bind(key(mod, "C"), hl.dsp.window.close())
hl.bind(key(mod, "Tab"), overview("toggle"))

-- Focus (niri : gauche/droite = colonnes, haut/bas = fenêtres de la colonne)
directions(function(k, dir) hl.bind(key(mod, k), hl.dsp.focus({ direction = dir })) end)

-- Déplacer (Shift+Bas/Haut : dans la colonne sinon vers le workspace suivant)
directions(function(k, dir)
    if k == "L" or k == "H" then return end -- Mod+Shift+L : verrouillage, Mod+Shift+H : screen-claude.
    if dir == "d" then
        hl.bind(key(shift, k), run(helper .. " move-or-ws down"))
    elseif dir == "u" then
        hl.bind(key(shift, k), run(helper .. " move-or-ws up"))
    else
        hl.bind(key(shift, k), hl.dsp.window.move({ direction = dir }))
    end
end)

-- Première / dernière colonne
hl.bind(key(mod, "Home"), run(helper .. " focus first"))
hl.bind(key(mod, "End"), run(helper .. " focus last"))
hl.bind(key(ctrl, "Home"), run(helper .. " move first"))
hl.bind(key(ctrl, "End"), run(helper .. " move last"))

-- Moniteurs
directions(function(k, dir) hl.bind(key(ctrl, k), hl.dsp.focus({ monitor = dir })) end)
directions(function(k, dir) hl.bind(key(mctrl, k), hl.dsp.window.move({ monitor = dir })) end)

-- Workspaces relatifs (r± = sur le moniteur courant, crée un workspace vide au bout comme niri)
local relws = { { "Page_Down", "r+1" }, { "Page_Up", "r-1" }, { "U", "r+1" }, { "I", "r-1" } }
for _, p in ipairs(relws) do hl.bind(key(mod, p[1]), hl.dsp.focus({ workspace = p[2] })) end
for _, p in ipairs(relws) do hl.bind(key(ctrl, p[1]), hl.dsp.window.move({ workspace = p[2] })) end
-- niri move-workspace-down/up (réordonner les workspaces) : pas d'équivalent Hyprland.

-- Molette : pas de changement de workspace. Seulement le focus colonne.
hl.bind(key(shift, "mouse_down"), hl.dsp.focus({ direction = "r" }))
hl.bind(key(shift, "mouse_up"), hl.dsp.focus({ direction = "l" }))
hl.bind(key(mctrl, "mouse_down"), hl.dsp.window.move({ direction = "r" }))
hl.bind(key(mctrl, "mouse_up"), hl.dsp.window.move({ direction = "l" }))

-- Workspaces numérotés (clavier fr)
local ws_keys = {
    "ampersand", "eacute", "quotedbl", "apostrophe", "parenleft",
    "minus", "egrave", "underscore", "ccedilla",
}
for i, k in ipairs(ws_keys) do hl.bind(key(mod, k), hl.dsp.focus({ workspace = i })) end
hl.bind(key(mod, "G"), hl.dsp.focus({ workspace = 10 }))
hl.bind(key(mod, "S"), hl.dsp.focus({ workspace = 11 }))
for i, k in ipairs(ws_keys) do hl.bind(key(shift, k), hl.dsp.window.move({ workspace = i })) end
hl.bind(key(shift, "G"), hl.dsp.window.move({ workspace = 10 }))

-- Colonnes niri ≈ groupes Hyprland (onglets)
hl.bind(key(mod, "bracketleft"), hl.dsp.window.move({ direction = "l", group_aware = true }))
hl.bind(key(mod, "bracketright"), hl.dsp.window.move({ direction = "r", group_aware = true }))
hl.bind(key(mod, "comma"), hl.dsp.window.move({ into_group = "l" }))
hl.bind(key(mod, "period"), hl.dsp.window.move({ out_of_group = true }))
hl.bind(key(shift, "W"), hl.dsp.group.toggle())

-- Tailles
hl.bind(key(mod, "R"), run(helper .. " preset width"))
hl.bind(key(mctrl, "R"), run(helper .. " preset height"))
hl.bind(key(ctrl, "R"), run(helper .. " preset height reset"))
hl.bind(key(mod, "F"), hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(key(shift, "F"), hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind(key(ctrl, "F"), hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(key(ctrl, "C"), hl.dsp.window.center())

-- resize ne prend que des pixels : on calcule ±10 % de la taille courante.
local function resize_pct(px, py)
    return function()
        local w = hl.get_active_window()
        if not w then return end
        hl.dispatch(hl.dsp.window.resize({
            x = math.floor(w.size.x * px),
            y = math.floor(w.size.y * py),
            relative = true,
        }))
    end
end
hl.bind(key(mod, "parenright"), resize_pct(-0.1, 0))
hl.bind(key(mod, "equal"), resize_pct(0.1, 0))
hl.bind(key(shift, "parenright"), resize_pct(0, -0.1))
hl.bind(key(shift, "equal"), resize_pct(0, 0.1))

-- Flottant
hl.bind(key(mod, "V"), hl.dsp.window.float())
hl.bind(key(shift, "V"), run("dotsh ipc call island clipboard"))

-- Captures
-- Captures d'écran : sélecteur de Dot sur l'écran figé (re-presser annule).
hl.bind("Print", run("dotsh ipc call shot take region true"))
hl.bind("CTRL + Print", run("dotsh ipc call shot take screen true"))
hl.bind("ALT + Print", run("dotsh ipc call shot take window true"))
hl.bind(key(shift, "S"), run("dotsh ipc call shot take region false"))
hl.bind(key(shift, "H"), run("~/.local/bin/screen-claude"))       -- screen → Claude → notes.md (+ clipboard)
hl.bind(key(shift, "C"), run("~/.local/bin/screen-claude ctx"))   -- screen → notes.md seulement (contexte)
hl.bind(key(shift, "X"), run("~/.local/bin/screen-claude clean")) -- efface notes.md (contexte)
hl.bind(key(shift, "O"), run("~/.local/bin/screen-claude kill"))  -- tue tous les claude -p
-- Enregistrement : même sélecteur, re-presser arrête (point rouge dans l'îlot).
hl.bind(key(shift, "R"), run("dotsh ipc call shot take record true"))

-- Passthrough (≈ toggle-keyboard-shortcuts-inhibit) : Mod+Escape pour entrer/sortir
hl.bind(key(mod, "Escape"), hl.dsp.submap("passthrough"))
hl.define_submap("passthrough", function()
    hl.bind(key(mod, "Escape"), hl.dsp.submap("reset"))
end)

-- ── Session ──────────────────────────────────────────────────────────────────
hl.bind(key(shift, "E"), hl.dsp.exit())
hl.bind("CTRL + ALT + Delete", run("dotsh ipc call island power"))
-- dpms directement dans un bind = comportement indéfini (wiki) : passer par un timer.
hl.bind(key(shift, "P"), function()
    hl.timer(function()
        hl.dispatch(hl.dsp.dpms({ action = "disable" }))
    end, { timeout = 500, type = "oneshot" })
end)

-- Souris
hl.bind(key(mod, "mouse:272"), hl.dsp.window.drag(), { mouse = true })
hl.bind(key(mod, "mouse:273"), hl.dsp.window.resize(), { mouse = true })
