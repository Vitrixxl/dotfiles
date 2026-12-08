# dotfiles

Mes configs : Hyprland, [Dot](https://github.com/Vitrixxl/dot), Neovim, foot, fish, btop, GTK, Thunar, pipewire.
Les fichiers vivent ici, `~/.config` pointe dessus par symlink, sauf Hyprland : chaque PC garde sa propre copie (écrans, etc.).

## Installation

Sur un Arch tout juste installé (avec ton utilisateur dans le groupe `wheel`) :

```sh
sudo pacman -Sy --needed git
git clone https://github.com/Vitrixxl/dotfiles.git ~/dotfiles
~/dotfiles/install.sh
```

Redémarre : le PC s'ouvre sur le greeter de Dot, puis sur le bureau.

Le script cible Arch Linux et fonctionne aussi sur Artix. Il installe `yay`, puis toutes les dépendances avec `yay`,
dont les pilotes graphiques du PC (NVIDIA, Intel ou AMD). Il pose ensuite les symlinks et clone
[Dot](https://github.com/Vitrixxl/dot), le bureau, dans `~/.config/quickshell`. Les liens qui pointent vers des
fichiers retirés du dépôt sont supprimés. Un fichier déjà présent est déplacé dans `~/.dotfiles-backup/`,
jamais écrasé. Le script peut être relancé sans risque.

Sur un système avec systemd, la config `pipewire` du repo n'est pas liée : le script active les
services utilisateur pipewire à la place.
Il active aussi `greetd` au prochain démarrage, à la place de l'ancien gestionnaire de connexion, sans interrompre
la session en cours, et fait de fish le shell de login.
Sur Artix, l'activation de greetd reste à faire avec le système d'init utilisé.

Le partage d'écran (Google Meet, etc.) utilise `xdg-desktop-portal-hyprland`,
installé avec les dépendances, ainsi que PipeWire et WirePlumber. Si le portail
vient d'être installé dans une session Hyprland déjà ouverte, reconnecte-toi ou,
avec systemd, relance les portails puis recharge la page de l'appel :

```sh
systemctl --user restart xdg-desktop-portal-hyprland
systemctl --user restart xdg-desktop-portal
```

Le script installe aussi Docker, Compose et Buildx, crée le groupe `docker` si nécessaire
et y ajoute ton utilisateur. Avec systemd, il active et démarre Docker et containerd.
Déconnecte-toi puis reconnecte-toi après l'installation pour utiliser Docker sans `sudo`.
Sur Artix, le service Docker doit être activé avec le système d'init utilisé.

Il installe aussi Claude Code, Codex CLI (`openai-codex-bin`) et T3 Code (`t3code-bin`) depuis l'AUR.
Claude Code et Codex sont ignorés si `claude` ou `codex` sont déjà présents (installeur natif).

Pour Steam, le script active le dépôt 32 bits dans `/etc/pacman.conf` s'il est commenté :
`[lib32]` sur Artix, `[multilib]` sur Arch (sauvegarde dans `/etc/pacman.conf.bak`,
puis `pacman -Syu`). Il installe ensuite `steam` et le pilote 32 bits de la carte graphique.

Options : `--no-deps`, `--no-links`, `--no-dot`.

## Dot, le bureau

- `Super+Space` ou `Super+D` : lanceur.
- `Super+N` : centre de contrôle ; `Super+W` : Wi-Fi ; `Super+Alt+B` : Bluetooth ; `Super+Alt+A` : son.
- `Super+P` : Packages, une fenêtre pour yay. Tout mettre à jour avec un seul mot de passe, chercher, installer, supprimer.
- `Super+M` : moniteur ; `Super+Tab` : vue d'ensemble ; `Super+Shift+V` : presse-papiers.
- `Super+Shift+S` : capture ; `Impr` l'enregistre aussi dans `~/Pictures/screenshots` ; `Super+Shift+R` : enregistrement vidéo.
- `Super+Shift+L` : verrouiller ; `Super+Alt+P` ou `Ctrl+Alt+Suppr` : éteindre, redémarrer, mettre en veille.

Dot pilote le Wi-Fi par NetworkManager : le script l'active et désactive ConnMan, iwd, dhcpcd et systemd-networkd.
Si l'un d'eux gérait encore la connexion, il la garde jusqu'au redémarrage.

Dot est aussi le serveur de notifications. Sans systemd, rien n'exporte l'adresse du bus D-Bus de session au login :
`hyprland.lua` exporte celle du bus existant, ou en démarre un dans `$XDG_RUNTIME_DIR/bus`. Sans cela, Chromium et
Electron (Equibop, Brave, T3 Code) remplacent l'adresse absente par `disabled:` et leurs notifications n'arrivent jamais.

Curseur : Bibata Modern Classic (AUR `bibata-cursor-theme-bin`), appliqué à Hyprland, GTK et XWayland.

## Brave et rendu 3D NVIDIA

Avec une carte NVIDIA, le script installe `nvidia-open`, `nvidia-utils` et `nvidia-prime`. `nvidia-open` va avec le
noyau Arch standard `linux` ; pour un autre noyau, adapter la liste. Après la première installation du pilote,
redémarrer puis vérifier `nvidia-smi`.

Le lanceur `applications/brave-browser.desktop`, lié seulement sur ces PC, prend priorité sur celui du paquet :

```sh
prime-run /opt/brave-bin/brave --ozone-platform=wayland --use-gl=angle --use-angle=gl
```

Quitter complètement Brave avant de le relancer depuis son icône : une instance
déjà ouverte conserve son GPU. Vérifier dans `brave://gpu` que `GL_RENDERER`
mentionne NVIDIA et que WebGL indique `Hardware accelerated`.
Le lancement direct du binaire évite les options de `brave-flags.conf` qui
pourraient forcer l'Intel. La commande `brave` lancée dans un terminal reste inchangée.

## Contenu

- `config/` : lié dans `~/.config/`
- `bin/` : scripts utilisés par Hyprland, liés dans `~/.local/bin/`
- `applications/` : lanceurs liés dans `~/.local/share/applications/`
