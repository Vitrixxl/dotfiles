#!/usr/bin/env bash
# Installe les dépendances de ces dotfiles et pose les symlinks.
# Cible : Arch Linux (fonctionne aussi sur Artix).
#
#   ./install.sh              tout faire
#   ./install.sh --no-deps    ne pas installer de paquets
#   ./install.sh --no-links   ne pas toucher aux symlinks
#   ./install.sh --no-apps    seulement le bureau, sans les applis en plus (APPS)
#   ./install.sh --no-dot     ne pas installer le bureau Dot
#   ./install.sh --no-private ne pas installer dot-drop et rdock (dépôts privés)
set -euo pipefail

DOTFILES="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
BACKUP="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
do_deps=1 do_links=1 do_apps=1 do_dot=1 do_private=1

for arg in "$@"; do
    case "$arg" in
        --no-deps)  do_deps=0 ;;
        --no-links) do_links=0 ;;
        --no-apps)  do_apps=0 ;;
        --no-dot)   do_dot=0 ;;
        --no-private) do_private=0 ;;
        -h|--help)  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Option inconnue : $arg" >&2; exit 2 ;;
    esac
done

info() { printf '\033[1;34m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }

# ── Paquets ──────────────────────────────────────────────────────────────────
# yay est installé en premier, puis il installe tout (dépôts et AUR).
# "a|b" : a s'il existe dans les dépôts (Arch), sinon b depuis l'AUR (Artix).
PACKAGES=(
    # Connexion : greetd affiche le greeter de Dot dans cage
    greetd cage
    # Session Hyprland
    hyprland hyprlock hyprtoolkit xorg-xwayland dbus polkit
    # Portails : partage d'écran sous Hyprland et sélecteur de fichiers GTK
    xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    # Dot, le bureau : de quoi le compiler, ses polices et ce qu'il pilote
    rust pkgconf fontconfig libxkbcommon pam otf-geist otf-geist-mono
    networkmanager bluez bluez-utils upower power-profiles-daemon hyprsunset
    grim slurp wl-clipboard cliphist wf-recorder xdg-terminal-exec xdg-user-dirs sound-theme-freedesktop
    # Ses fenêtres Packages (yay ; checkupdates vient de pacman-contrib), Files et Notes
    pacman-contrib python fd glib2
    # Navigateur
    brave-bin desktop-file-utils
    # Terminal, shell, launcher, fichiers. Dot sert lui-même les notifications ;
    # libnotify fournit notify-send et la bibliothèque qu'utilisent Electron et Brave.
    foot fish fuzzel libnotify thunar btop fastfetch mpv
    # Secret Service : les mots de passe des applis Electron
    gnome-keyring
    # Téléphone (dot-drop) : souris et clavier à distance (la règle uinput vient d'ydotool) ; rdock : le réseau
    ydotool wtype openssl passt iproute2
    # gh : se connecter à GitHub, pour les dépôts privés
    github-cli openssh rsync
    # Audio, touches média, luminosité
    pipewire pipewire-audio pipewire-alsa pipewire-jack pipewire-pulse libpulse wireplumber playerctl brightnessctl
    # jq : hypr-helper
    jq
    # Neovim : plugins (git), treesitter (tree-sitter-cli + gcc), LSP (ceux de Vue passent par bun)
    neovim git gcc tree-sitter-cli ripgrep fd
    go gopls "bun|bun-bin" "lua-language-server|lua-language-server-git"
    # Conteneurs : moteur Docker, Compose et Buildx
    docker docker-compose docker-buildx
    # Agents de code : Claude Code, Codex CLI et T3 Code (AUR)
    claude-code openai-codex-bin "t3code-bin|t3code-nightly-bin"
    # Discord : Equibop (AUR)
    "equibop|equibop-bin"
    # Steam (dépôt lib32 sur Artix, multilib sur Arch)
    steam
    # Curseur Bibata Modern Classic (AUR), thème GTK adw-gtk3, icônes, polices
    bibata-cursor-theme-bin adw-gtk-theme adwaita-icon-theme adwaita-fonts
    noto-fonts noto-fonts-cjk noto-fonts-emoji ttf-dejavu ttf-liberation
)

# Les applis : installées après le bureau, pour qu'aucune ne le bloque.
APPS=(
    # Quotidien
    spotify claude-desktop elecwhat-bin stremio-bin chromium
    # Image, son, vidéo
    gimp kdenlive audacity obs-studio droidcam droidcam-obs-plugin
    # Fichiers : miniatures, clés USB, iPhone, mots de passe, son
    ffmpegthumbnailer tumbler ntfs-3g exfatprogs ifuse usbmuxd seahorse pavucontrol
    # Réseau et terminal
    tailscale cloudflared nmap tmux vim ncdu dust kiri
    # Développement
    dotnet-sdk zig musl rust-musl rust-aarch64-musl rust-wasm webkit2gtk-4.1 python-gobject
)

# Pilotes selon les cartes graphiques du PC (constructeur PCI des classes 0x03…).
# nvidia-open correspond au noyau linux standard.
has_gpu() {                               # has_gpu <constructeur>
    local d
    for d in /sys/bus/pci/devices/*; do
        [[ "$(<"$d/class")" = 0x03* && "$(<"$d/vendor")" = "$1" ]] && return 0
    done
    return 1
}
NVIDIA=0x10de INTEL=0x8086 AMD=0x1002
has_gpu $NVIDIA && PACKAGES+=(nvidia-open nvidia-utils nvidia-prime lib32-nvidia-utils)
has_gpu $NVIDIA && APPS+=(nvidia-settings nvidia-container-toolkit)
has_gpu $INTEL  && PACKAGES+=(vulkan-intel lib32-vulkan-intel)
has_gpu $AMD    && PACKAGES+=(vulkan-radeon lib32-vulkan-radeon)
# Son des portables Intel récents.
has_gpu $INTEL  && PACKAGES+=(sof-firmware)
# Portable MSI : ventilateurs, seuil de charge. DroidCam et msi-ec compilent un module du noyau.
APPS+=(linux-headers)
grep -qs '^Micro-Star' /sys/class/dmi/id/sys_vendor && APPS+=(msi-ec-dkms-git mcontrolcenter-bin)

ensure_yay() {
    command -v yay >/dev/null && return
    info "Installation de yay (AUR)"
    sudo pacman -S --needed --noconfirm base-devel git
    local tmp; tmp="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    (cd "$tmp/yay-bin" && makepkg -si --noconfirm)
    rm -rf "$tmp"
}

# Paquets 32 bits (Steam) : dépôt [lib32] sur Artix, [multilib] sur Arch,
# commentés par défaut dans /etc/pacman.conf.
enable_lib32() {
    local conf=/etc/pacman.conf repo
    grep -qE '^\[(lib32|multilib)\]' "$conf" && return 0     # déjà activé
    if grep -qx '#\[lib32\]' "$conf"; then repo=lib32
    elif grep -qx '#\[multilib\]' "$conf"; then repo=multilib
    else warn "Dépôt 32 bits introuvable dans $conf : Steam ne pourra pas s'installer."; return 0
    fi
    info "Activation du dépôt [$repo] dans $conf"
    sudo cp "$conf" "$conf.bak"
    sudo sed -i "/^#\[$repo\]\$/,/^#Include/ s/^#//" "$conf"
}

install_deps() {
    command -v pacman >/dev/null || { warn "pacman introuvable : installe les paquets à la main."; return; }
    enable_lib32
    # Jamais de paquets récents sur un système en retard : Arch ne gère pas les mises à jour partielles.
    sudo pacman -Syu || warn "Mise à jour du système incomplète."
    ensure_yay                                         # yay d'abord, tout le reste passe par lui
    install_packages "${PACKAGES[@]}"
    install_bun_lsp
}

# Les paquets des dépôts d'un coup, ceux de l'AUR un par un : un qui casse n'empêche pas les autres.
install_packages() {
    local todo=() aur=() failed=() entry name fallback need_go_gopls=0
    for entry in "$@"; do
        name="${entry%%|*}"; fallback="${entry##*|}"
        if pacman -Qq "$name" >/dev/null 2>&1 || pacman -Qq "$fallback" >/dev/null 2>&1; then
            continue                                   # déjà installé
        elif [ "$name" = rust ] && command -v cargo >/dev/null; then
            continue                                   # rustup déjà en place
        elif [ "$name" = bun ] && command -v bun >/dev/null; then
            continue
        elif [ "$name" = claude-code ] && command -v claude >/dev/null; then
            continue                                   # installeur natif déjà en place
        elif [ "$name" = openai-codex-bin ] && command -v codex >/dev/null; then
            continue
        elif [ "$name" = gopls ]; then                 # paquet sur Arch, go install sinon
            if command -v gopls >/dev/null || [ -x "$(go env GOPATH 2>/dev/null)/bin/gopls" ]; then continue; fi
            if pacman -Si gopls >/dev/null 2>&1; then todo+=(gopls); else need_go_gopls=1; fi
        elif [ "$name" = bibata-cursor-theme-bin ] && [ -d "$HOME/.icons/$CURSOR_THEME" ]; then
            continue                                   # curseur déjà installé à la main
        elif [ "$name" = adw-gtk-theme ] && [ -d "$HOME/.local/share/themes/adw-gtk3" ]; then
            continue                                   # thème déjà installé à la main
        elif [[ "$name" = otf-geist* ]] && fc-list : family 2>/dev/null | grep -i 'Geist' >/dev/null; then
            continue                                   # police déjà installée à la main
        elif pacman -Si "$name" >/dev/null 2>&1; then
            todo+=("$name")
        else
            aur+=("$fallback")                         # absent des dépôts : AUR
        fi
    done

    if [ ${#todo[@]} -gt 0 ]; then
        info "Dépôts : ${todo[*]}"
        sudo pacman -S --needed "${todo[@]}" || warn "Installation incomplète : on continue."
    fi
    for name in "${aur[@]}"; do
        info "AUR : $name"
        yay -S --needed --answerclean None --answerdiff None "$name" || failed+=("$name")
    done
    [ ${#failed[@]} -eq 0 ] || warn "Pas installés (relance le script pour réessayer) : ${failed[*]}"

    if [ "$need_go_gopls" = 1 ]; then
        info "Installation de gopls via go install"
        go install golang.org/x/tools/gopls@latest || warn "gopls non installé."
    fi
}

install_apps() {
    command -v yay >/dev/null || { warn "yay introuvable : applis non installées."; return 0; }
    install_packages "${APPS[@]}"
    if pacman -Qq droidcam >/dev/null 2>&1 && [ ! -e /etc/modprobe.d/droidcam.conf ]; then
        # Sans ça, les navigateurs ne voient pas la caméra de DroidCam.
        echo 'options v4l2loopback exclusive_caps=1 card_label=DroidCam' | sudo tee /etc/modprobe.d/droidcam.conf >/dev/null
    fi
    if has_systemd && pacman -Qq tailscale >/dev/null 2>&1; then
        sudo systemctl enable --now tailscaled.service || warn "tailscaled non activé."
    fi
}

# Serveurs LSP Vue 3 de Neovim : pas de node ici, bun les installe (dans ~/.bun)
# et les lance (cf. config/nvim/lua/lsp.lua).
BUN_LSP=(@vue/language-server @vtsls/language-server)

install_bun_lsp() {
    local bun pkg todo=()
    bun="$(command -v bun || true)"
    [ -z "$bun" ] && [ -x "$HOME/.bun/bin/bun" ] && bun="$HOME/.bun/bin/bun"
    [ -z "$bun" ] && { warn "bun introuvable : serveurs LSP Vue non installés."; return; }
    for pkg in "${BUN_LSP[@]}"; do
        [ -d "$HOME/.bun/install/global/node_modules/$pkg" ] || todo+=("$pkg")
    done
    [ ${#todo[@]} -eq 0 ] && return
    info "bun add -g : ${todo[*]}"
    "$bun" add -g "${todo[@]}" || warn "Serveurs LSP Vue non installés."
}

# ── Audio ────────────────────────────────────────────────────────────────────
# Avec systemd (Arch), pipewire, pipewire-pulse et wireplumber sont des services
# utilisateur. Sans systemd (Artix), c'est config/pipewire + Hyprland qui les lancent.
has_systemd() { [ -d /run/systemd/system ]; }

setup_audio() {
    has_systemd || return 0
    info "Activation des services utilisateur pipewire"
    systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service \
        || warn "Services pipewire non activés (pas de session utilisateur ?)."
}

# ── Réseau ───────────────────────────────────────────────────────────────────
# Dot pilote le Wi-Fi par NetworkManager. Un autre gestionnaire se disputerait
# l'interface : il est désactivé. Celui qui tourne encore garde la connexion
# jusqu'au redémarrage, le temps de finir l'installation.
OTHER_NETWORK_UNITS=(connman.service iwd.service dhcpcd.service
    systemd-networkd.service systemd-networkd.socket)

setup_network() {
    local user="${SUDO_USER:-${USER:-$(id -un)}}"
    if ! id -nG "$user" | tr ' ' '\n' | grep -qx wheel; then
        warn "$user n'est pas dans le groupe wheel : Dot ne pourra pas enregistrer de réseau Wi-Fi (sudo usermod -aG wheel $user)."
    fi
    if ! has_systemd; then
        warn "NetworkManager : active son service avec le système d'init de ta distribution et arrête ConnMan."
        return 0
    fi

    local unit running=() enabled=()
    for unit in "${OTHER_NETWORK_UNITS[@]}"; do
        systemctl is-active --quiet "$unit" && running+=("$unit")
        [ "$(systemctl is-enabled "$unit" 2>/dev/null)" = enabled ] && enabled+=("$unit")
    done
    if [ ${#enabled[@]} -gt 0 ]; then
        info "Désactivation de ${enabled[*]}"
        sudo systemctl disable "${enabled[@]}" || warn "Non désactivé : ${enabled[*]}."
    fi
    if systemctl is-active --quiet NetworkManager.service || [ ${#running[@]} -gt 0 ]; then
        info "Activation de NetworkManager au démarrage"
        sudo systemctl enable NetworkManager.service || warn "NetworkManager non activé."
    else
        info "Activation et démarrage de NetworkManager"
        sudo systemctl enable --now NetworkManager.service || warn "NetworkManager non activé."
    fi
    if [ ${#running[@]} -gt 0 ]; then
        warn "${running[*]} gère encore le réseau : redémarre pour passer à NetworkManager (Wi-Fi de Dot)."
    fi
}

# ── Bluetooth, profils d'énergie ─────────────────────────────────────────────
setup_services() {
    has_systemd || { warn "Active bluetooth et power-profiles-daemon avec le système d'init de ta distribution."; return 0; }
    sudo systemctl enable --now bluetooth.service power-profiles-daemon.service \
        || warn "Bluetooth ou profils d'énergie non activés."
    sudo systemctl enable fstrim.timer || warn "fstrim non activé."
    systemctl --user enable --now ydotool.service || warn "ydotool non activé."
}

# ── Docker ───────────────────────────────────────────────────────────────────
setup_docker() {
    command -v dockerd >/dev/null || { warn "Docker non installé : configuration ignorée."; return 0; }

    local docker_user="${SUDO_USER:-${USER:-$(id -un)}}"
    if ! getent group docker >/dev/null; then
        sudo groupadd --system docker \
            || { warn "Impossible de créer le groupe docker."; return 0; }
    fi
    if [ "$docker_user" != root ] && ! id -nG "$docker_user" | tr ' ' '\n' | grep -qx docker; then
        info "Ajout de $docker_user au groupe docker"
        if sudo usermod -aG docker "$docker_user"; then
            info "Docker sans sudo : déconnecte-toi puis reconnecte-toi pour appliquer le groupe."
        else
            warn "Impossible d'ajouter $docker_user au groupe docker."
        fi
    fi

    if has_systemd; then
        info "Activation et démarrage de Docker"
        sudo systemctl enable --now containerd.service docker.service \
            || warn "Services Docker non activés ou non démarrés."
    else
        warn "Docker : active le service avec le système d'init de ta distribution."
    fi
}

# ── Curseur et thème ──────────────────────────────────────────────────────────────────
# Hyprland le reçoit par XCURSOR_THEME (config/hypr/hyprland.lua) et GTK par
# settings.ini ; ce thème par défaut couvre XWayland et les autres applis.
CURSOR_THEME=Bibata-Modern-Classic
CURSOR_SIZE=24

setup_theme() {
    local index="$HOME/.icons/default/index.theme"
    if ! grep -qx "Inherits=$CURSOR_THEME" "$index" 2>/dev/null; then
        info "Curseur par défaut : $CURSOR_THEME"
        mkdir -p "$(dirname "$index")"
        printf '[Icon Theme]\nName=Default\nComment=Default Cursor Theme\nInherits=%s\n' \
            "$CURSOR_THEME" > "$index"
    fi
    # Applis qui lisent GSettings (libadwaita, portail) ; sans session, settings.ini suffit.
    if command -v gsettings >/dev/null; then
        gsettings set org.gnome.desktop.interface cursor-theme "$CURSOR_THEME" 2>/dev/null \
            && gsettings set org.gnome.desktop.interface cursor-size "$CURSOR_SIZE" 2>/dev/null \
            && gsettings set org.gnome.desktop.interface color-scheme prefer-dark 2>/dev/null \
            && gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3-dark 2>/dev/null \
            || warn "Thème non appliqué dans GSettings (pas de session ?)."
    fi
}

# ── Symlinks ─────────────────────────────────────────────────────────────────
link() {                                  # link <source dans le repo> <cible>
    local src="$1" dst="$2"
    if [ "$(readlink -f "$dst" 2>/dev/null)" = "$(readlink -f "$src")" ]; then
        return                                         # déjà en place
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        mkdir -p "$BACKUP"
        mv "$dst" "$BACKUP/"
        warn "$dst existait : déplacé dans $BACKUP/"
    fi
    mkdir -p "$(dirname "$dst")"
    ln -s "$src" "$dst"
    info "lien  $dst -> $src"
}

# Liens vers des fichiers retirés du dépôt (ancien sélecteur hypr-screenshot, mako) :
# ils ne pointent plus sur rien et sont supprimés.
remove_stale_links() {
    local l
    for l in "$HOME"/.config/* "$HOME"/.local/bin/* "$HOME/.local/share/hypr-screenshot"; do
        [ -L "$l" ] && [ ! -e "$l" ] || continue
        case "$(readlink "$l")" in
            "$DOTFILES"/*) rm "$l"; info "lien orphelin supprimé : $l" ;;
        esac
    done
}

install_links() {
    local d
    remove_stale_links
    for d in "$DOTFILES"/config/*; do
        if [ "$(basename "$d")" = pipewire ] && has_systemd; then
            continue                                   # config réservée aux systèmes sans systemd
        fi
        # La configuration Hyprland locale et celle du dépôt restent indépendantes.
        if [ "$(basename "$d")" = hypr ]; then
            if [ -L "$HOME/.config/hypr" ]; then
                mkdir -p "$BACKUP"
                cp -aL "$HOME/.config/hypr" "$BACKUP/hypr-copy"
                rm "$HOME/.config/hypr"
                cp -a "$BACKUP/hypr-copy" "$HOME/.config/hypr"
            fi
            mkdir -p "$HOME/.config/hypr"
            local source target
            for source in "$d"/*; do
                target="$HOME/.config/hypr/$(basename "$source")"
                if [ -L "$target" ]; then
                    cp -L "$target" "$target.copy"
                    rm "$target"
                    mv "$target.copy" "$target"
                elif [ ! -e "$target" ]; then
                    cp -a "$source" "$target"
                fi
            done
            info "Hyprland : fichiers locaux conservés, aucun lien vers le dépôt."
            continue
        fi
        link "$d" "$HOME/.config/$(basename "$d")"
    done
    for d in "$DOTFILES"/bin/*; do
        link "$d" "$HOME/.local/bin/$(basename "$d")"
    done
    for d in "$DOTFILES"/applications/*.desktop; do
        # Ce lanceur passe par prime-run : sans carte NVIDIA, celui du paquet suffit.
        [ "$(basename "$d")" = brave-browser.desktop ] && ! has_gpu $NVIDIA && continue
        link "$d" "$HOME/.local/share/applications/$(basename "$d")"
    done
    if command -v update-desktop-database >/dev/null; then
        update-desktop-database "$HOME/.local/share/applications" \
            || warn "Cache des lanceurs non actualisé."
    fi
}

# ── Dot (Rust, dépôt séparé) ─────────────────────────────────────────────────
SRC="$HOME/.local/src"

fetch() {                                 # fetch <dépôt> : le clone dans ~/.local/src, ou le met à jour
    local dir="$SRC/$1"
    if [ -d "$dir/.git" ]; then
        git -C "$dir" pull --ff-only --quiet || warn "$1 : version locale conservée."
    else
        info "$1 : clonage dans $dir"
        mkdir -p "$SRC"
        git clone --quiet "https://github.com/Vitrixxl/$1.git" "$dir"
    fi
}

install_dot() {
    fetch dot-rs || { warn "Dot non installé : clonage impossible."; return 0; }
    info "Compilation de Dot (quelques minutes la première fois)"
    "$SRC/dot-rs/install.sh" || { warn "Dot ne compile pas : bureau et greeter non installés."; return 0; }

    if ! command -v greetd >/dev/null || ! command -v cage >/dev/null; then
        warn "greetd ou cage manquant : greeter non installé. Relance ce script une fois le paquet installé."
        return 0
    fi
    info "Greeter Dot"
    sudo "$SRC/dot-rs/greeter/install.sh" || { warn "Greeter non installé."; return 0; }
    if has_systemd; then
        # --force : prend la place de l'ancien gestionnaire de connexion. Sans --now : la session reste ouverte.
        sudo systemctl enable --force greetd.service || warn "greetd non activé."
        sudo systemctl set-default graphical.target >/dev/null
    else
        warn "greetd : active le service avec le système d'init de ta distribution."
    fi
}

# ── Dépôts privés : dot-drop (le téléphone) et rdock (les conteneurs) ────────
install_private() {
    if ! gh auth status >/dev/null 2>&1; then
        if [ -t 0 ] && command -v gh >/dev/null; then
            local answer
            read -rp "dot-drop et rdock sont dans des dépôts privés. Se connecter à GitHub maintenant ? [O/n] " answer || answer=n
            case "$answer" in [nN]*) ;; *) gh auth login --hostname github.com --git-protocol https --web || true ;; esac
        fi
        gh auth status >/dev/null 2>&1 \
            || { warn "Pas connecté à GitHub : dot-drop et rdock non installés. Plus tard : gh auth login, puis relance ce script."; return 0; }
    fi
    gh auth setup-git                                  # git clone passe par ce compte

    if fetch dot-drop; then
        "$SRC/dot-drop/setup.sh" || warn "dot-drop non installé."
    else
        warn "dot-drop : clonage impossible."
    fi

    if [ -e "$HOME/.local/bin/rdock" ] && [ ! -d "$SRC/rdock" ]; then
        info "rdock : déjà installé depuis un autre dossier, conservé."
    elif fetch rdock && (cd "$SRC/rdock" && cargo build --release --locked); then
        local b
        for b in rdock rdock-gui; do link "$SRC/rdock/target/release/$b" "$HOME/.local/bin/$b"; done
        install -Dm644 "$SRC/rdock/rdock-gui/assets/rdock.svg" -t "$HOME/.local/share/icons/hicolor/scalable/apps"
        sed "s|^Exec=|&$HOME/.local/bin/|" "$SRC/rdock/rdock-gui/assets/rdock.desktop" \
            | install -Dm644 /dev/stdin "$HOME/.local/share/applications/rdock.desktop"
        if has_systemd; then
            "$HOME/.local/bin/rdock" serve --service on || warn "Socket de rdock non activé."
        fi
    else
        warn "rdock non installé."
    fi
}

[ "$do_deps"  = 1 ] && { install_deps; setup_audio; setup_network; setup_services; setup_docker; }
[ "$do_links" = 1 ] && { install_links; setup_theme; }
[ "$do_dot"   = 1 ] && install_dot
[ "$do_private" = 1 ] && install_private
[ "$do_deps$do_apps" = 11 ] && install_apps

if [ "$do_deps" = 1 ] && has_gpu $NVIDIA; then
    info "NVIDIA : après la première installation du pilote, redémarre puis vérifie nvidia-smi."
fi

# ── Rappels ──────────────────────────────────────────────────────────────────
echo
case "$(getent passwd "$USER" | cut -d: -f7)" in
    */fish) ;;
    *) if command -v fish >/dev/null; then
           info "Shell de login : fish"
           sudo chsh -s "$(command -v fish)" "$USER" || warn "Shell de login inchangé : chsh -s /usr/bin/fish"
       fi ;;
esac
info "Terminé : redémarre pour arriver sur Dot. Les plugins Neovim s'installent au premier lancement de nvim."
