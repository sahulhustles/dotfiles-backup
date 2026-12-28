
#!/usr/bin/env bash

# ==============================================================================
# Fedora 45 Minimal -> Niri + Noctalia Installer
#
# Desktop:
#   Niri + Noctalia Shell + Noctalia Greeter + greetd
#
# Applications:
#   Kitty, Cava, VLC, MPD, Thunar
#
# System:
#   Wayland, XDG Portals, PipeWire, WirePlumber
#
# Dotfiles:
#   dotfiles/.config -> ~/.config
#   dotfiles/.local  -> ~/.local
#
# Features:
#   - Fedora 45 validation
#   - Automatic system update
#   - Package installation
#   - Terra repository for Noctalia Greeter
#   - Timestamped configuration backups
#   - Safe .config and .local deployment
#   - Noctalia settings deployment
#   - Runtime directory creation
#   - greetd configuration
#   - Service configuration
#   - Installation logging
#
# Run:
#   chmod +x install.sh
#   ./install.sh
#
# IMPORTANT:
#   Run as a normal user, NOT with sudo.
# ==============================================================================

set -Eeuo pipefail

# ------------------------------------------------------------------------------
# Colors
# ------------------------------------------------------------------------------

BOLD='\033[1m'
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# ------------------------------------------------------------------------------
# Logging
# ------------------------------------------------------------------------------

log_info() {
    printf "${BLUE}[INFO]${NC} %s\n" "$*"
}

log_success() {
    printf "${GREEN}[OK]${NC} %s\n" "$*"
}

log_warn() {
    printf "${YELLOW}[WARN]${NC} %s\n" "$*"
}

log_error() {
    printf "${RED}[ERROR]${NC} %s\n" "$*" >&2
}

on_error() {
    local exit_code=$?
    printf "\n${RED}[ERROR]${NC} Installation failed at line %s (exit code %s).\n" \
        "${BASH_LINENO[0]:-unknown}" "$exit_code" >&2
    printf "Check the installation log for details.\n" >&2
    exit "$exit_code"
}

trap on_error ERR

# ------------------------------------------------------------------------------
# Pre-flight Checks
# ------------------------------------------------------------------------------

if [[ "$EUID" -eq 0 ]]; then
    log_error "Do not run this script using sudo."
    log_error "Run: ./install.sh"
    exit 1
fi

if [[ ! -f /etc/os-release ]]; then
    log_error "Cannot identify operating system."
    exit 1
fi

source /etc/os-release

if [[ "${ID:-}" != "fedora" || "${VERSION_ID:-}" != "45" ]]; then
    log_error "This installer requires Fedora 45."
    log_error "Detected: ${PRETTY_NAME:-Unknown}"
    exit 1
fi

if ! command -v dnf &>/dev/null; then
    log_error "DNF package manager not found."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DOTFILES_DIR="${SCRIPT_DIR}/dotfiles"
CONFIG_SRC="${DOTFILES_DIR}/.config"
LOCAL_SRC="${DOTFILES_DIR}/.local"

TARGET_CONFIG="${HOME}/.config"
TARGET_LOCAL="${HOME}/.local"

if [[ ! -d "$CONFIG_SRC" ]]; then
    log_error "Missing source directory: ${CONFIG_SRC}"
    exit 1
fi

# ------------------------------------------------------------------------------
# Installation Log
# ------------------------------------------------------------------------------

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
LOG_FILE="${HOME}/fedora-niri-install-${TIMESTAMP}.log"

exec > >(tee -a "$LOG_FILE") 2>&1

log_info "Installation log: ${LOG_FILE}"

# ------------------------------------------------------------------------------
# Backup System
# ------------------------------------------------------------------------------

BACKUP_ROOT="${HOME}/.dotfiles-backup-${TIMESTAMP}"
BACKUP_CREATED=false

ensure_backup_dir() {
    if [[ "$BACKUP_CREATED" == false ]]; then
        mkdir -p "$BACKUP_ROOT"
        BACKUP_CREATED=true
        log_warn "Backup directory: ${BACKUP_ROOT}"
    fi
}

backup_move() {
    local target="$1"

    [[ -e "$target" || -L "$target" ]] || return 0

    ensure_backup_dir

    local relative_path="${target#"$HOME"/}"
    local backup_path="${BACKUP_ROOT}/${relative_path}"

    mkdir -p "$(dirname "$backup_path")"

    mv -- "$target" "$backup_path"

    log_success "Backed up: ${target}"
}

backup_copy() {
    local target="$1"

    [[ -e "$target" || -L "$target" ]] || return 0

    ensure_backup_dir

    local relative_path="${target#"$HOME"/}"
    local backup_path="${BACKUP_ROOT}/${relative_path}"

    mkdir -p "$(dirname "$backup_path")"

    cp -a -- "$target" "$backup_path"

    log_success "Preserved existing data: ${target}"
}

# ------------------------------------------------------------------------------
# Sudo Authentication
# ------------------------------------------------------------------------------

echo ""
echo -e "${BOLD}${CYAN}==============================================${NC}"
echo -e "${BOLD}${CYAN} Fedora 45 - Niri + Noctalia Installer       ${NC}"
echo -e "${BOLD}${CYAN}==============================================${NC}"

log_info "Requesting administrator permissions..."

sudo -v

log_success "Administrator authentication successful."

# ------------------------------------------------------------------------------
# Step 1: Update Fedora
# ------------------------------------------------------------------------------

echo ""
log_info "Step 1: Updating Fedora..."

sudo dnf upgrade --refresh -y

log_success "Fedora updated."

# ------------------------------------------------------------------------------
# Step 2: Essential Utilities
# ------------------------------------------------------------------------------

echo ""
log_info "Step 2: Installing essential utilities..."

ESSENTIAL_PACKAGES=(
    git
    curl
    wget
    unzip
    zip
    tar
    jq
    nano
    vim
    xdg-utils
    xdg-user-dirs
    NetworkManager
    dbus
)

sudo dnf install -y "${ESSENTIAL_PACKAGES[@]}"

log_success "Essential utilities installed."

# ------------------------------------------------------------------------------
# Step 3: Niri and Wayland
# ------------------------------------------------------------------------------

echo ""
log_info "Step 3: Installing Niri and Wayland dependencies..."

WAYLAND_PACKAGES=(
    niri
    xdg-desktop-portal
    xdg-desktop-portal-gtk
    xdg-desktop-portal-gnome
    wl-clipboard
    grim
    slurp
    polkit
    mesa-dri-drivers
    mesa-vulkan-drivers
)

sudo dnf install -y "${WAYLAND_PACKAGES[@]}"

log_success "Niri and Wayland installed."

# ------------------------------------------------------------------------------
# Step 4: Noctalia Shell
# ------------------------------------------------------------------------------

echo ""
log_info "Step 4: Installing Noctalia Shell..."

sudo dnf install -y noctalia

log_success "Noctalia Shell installed."

# ------------------------------------------------------------------------------
# Step 5: greetd and Noctalia Greeter
# ------------------------------------------------------------------------------

echo ""
log_info "Step 5: Installing greetd and Noctalia Greeter..."

sudo dnf install -y greetd

# Terra repository provides Noctalia Greeter packages.

if ! rpm -q terra-release &>/dev/null; then

    log_info "Adding Terra repository..."

    sudo dnf install -y \
        --nogpgcheck \
        --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
        terra-release

else

    log_success "Terra repository already installed."

fi

log_info "Installing Noctalia Greeter..."

sudo dnf install -y noctalia-greeter

log_success "Noctalia Greeter installed."

# ------------------------------------------------------------------------------
# Step 6: Audio System
# ------------------------------------------------------------------------------

echo ""
log_info "Step 6: Installing PipeWire audio system..."

AUDIO_PACKAGES=(
    pipewire
    pipewire-pulseaudio
    pipewire-alsa
    wireplumber
)

sudo dnf install -y "${AUDIO_PACKAGES[@]}"

log_success "PipeWire and WirePlumber installed."

# ------------------------------------------------------------------------------
# Step 7: Additional Applications
# ------------------------------------------------------------------------------

echo ""
log_info "Step 7: Installing additional applications..."

install_optional_package() {
    local package="$1"

    if rpm -q "$package" &>/dev/null; then
        log_success "${package} is already installed."
        return 0
    fi

    log_info "Installing ${package}..."

    if sudo dnf install -y "$package"; then
        log_success "${package} installed."
    else
        log_warn "Could not install ${package}. Skipping."
    fi
}

OPTIONAL_PACKAGES=(
    kitty
    cava
    vlc
    mpd
    thunar
    gvfs
    gvfs-mtp
    udisks2
    pavucontrol
    brightnessctl
    playerctl
    fastfetch
    xwayland-satellite
    swappy
    gnome-keyring
    accountsservice
)

for package in "${OPTIONAL_PACKAGES[@]}"; do
    install_optional_package "$package"
done

log_success "Additional applications processed."

# ------------------------------------------------------------------------------
# Step 8: Fonts and Themes
# ------------------------------------------------------------------------------

echo ""
log_info "Step 8: Installing fonts and icon themes..."

FONT_PACKAGES=(
    fontconfig
    google-noto-sans-fonts
    google-noto-emoji-color-fonts
    adwaita-icon-theme
    jetbrains-mono-fonts
)

for package in "${FONT_PACKAGES[@]}"; do
    install_optional_package "$package"
done

if command -v fc-cache &>/dev/null; then
    fc-cache -f
fi

log_success "Fonts and icon themes processed."

# ------------------------------------------------------------------------------
# Step 9: Deploy .config
# ------------------------------------------------------------------------------

echo ""
log_info "Step 9: Deploying ~/.config configurations..."

mkdir -p "$TARGET_CONFIG"

shopt -s dotglob nullglob

for item in "$CONFIG_SRC"/*; do

    [[ -e "$item" || -L "$item" ]] || continue

    folder_name="$(basename "$item")"
    destination="${TARGET_CONFIG}/${folder_name}"

    backup_move "$destination"

    cp -a -- "$item" "$TARGET_CONFIG/"

    log_success "Installed ~/.config/${folder_name}"

done

log_success ".config deployment completed."

# ------------------------------------------------------------------------------
# Step 10: Deploy .local
# ------------------------------------------------------------------------------

echo ""
log_info "Step 10: Deploying ~/.local data..."

mkdir -p "$TARGET_LOCAL"

if [[ -d "$LOCAL_SRC" ]]; then

    for item in "$LOCAL_SRC"/*; do

        [[ -e "$item" || -L "$item" ]] || continue

        folder_name="$(basename "$item")"
        destination="${TARGET_LOCAL}/${folder_name}"

        if [[ -e "$destination" || -L "$destination" ]]; then

            if [[ -d "$item" && ! -L "$item" ]]; then

                if [[ ! -d "$destination" || -L "$destination" ]]; then
                    backup_move "$destination"
                else
                    backup_copy "$destination"
                fi

            else

                if [[ -d "$destination" && ! -L "$destination" ]]; then
                    backup_move "$destination"
                else
                    backup_copy "$destination"
                fi

            fi

        fi

        if [[ -d "$item" && ! -L "$item" ]]; then

            mkdir -p "$destination"
            cp -a -- "${item}/." "$destination/"

        else

            cp -a -- "$item" "$TARGET_LOCAL/"

        fi

        log_success "Installed ~/.local/${folder_name}"

    done

else

    log_warn "No .local source directory found."

fi

log_success ".local deployment completed."

# ------------------------------------------------------------------------------
# Step 11: Noctalia Settings
# ------------------------------------------------------------------------------

echo ""
log_info "Step 11: Configuring Noctalia settings.toml..."

mkdir -p "${TARGET_CONFIG}/noctalia"
mkdir -p "${TARGET_LOCAL}/state/noctalia"

SETTINGS_SRC=""

if [[ -f "${CONFIG_SRC}/noctalia/settings.toml" ]]; then

    SETTINGS_SRC="${CONFIG_SRC}/noctalia/settings.toml"

elif [[ -f "${LOCAL_SRC}/state/noctalia/settings.toml" ]]; then

    SETTINGS_SRC="${LOCAL_SRC}/state/noctalia/settings.toml"

fi

if [[ -n "$SETTINGS_SRC" ]]; then

    CONFIG_SETTINGS="${TARGET_CONFIG}/noctalia/settings.toml"
    LOCAL_SETTINGS="${TARGET_LOCAL}/state/noctalia/settings.toml"

    for destination in "$CONFIG_SETTINGS" "$LOCAL_SETTINGS"; do

        if [[ -f "$destination" ]] && cmp -s "$SETTINGS_SRC" "$destination"; then
            log_success "Already up to date: ${destination}"
            continue
        fi

        if [[ -e "$destination" || -L "$destination" ]]; then

            ensure_backup_dir

            if [[ "$destination" == "$CONFIG_SETTINGS" ]]; then
                backup_path="${BACKUP_ROOT}/noctalia-config-settings.toml"
            else
                backup_path="${BACKUP_ROOT}/noctalia-state-settings.toml"
            fi

            mkdir -p "$(dirname "$backup_path")"
            cp -a -- "$destination" "$backup_path"

        fi

        cp -a -- "$SETTINGS_SRC" "$destination"

        log_success "Configured: ${destination}"

    done

else

    log_warn "settings.toml not found in dotfiles."

fi

# ------------------------------------------------------------------------------
# Step 12: Runtime Directories
# ------------------------------------------------------------------------------

echo ""
log_info "Step 12: Creating runtime directories..."

RUNTIME_DIRS=(
    "${HOME}/Music"
    "${HOME}/Pictures/Screenshots"
    "${HOME}/.local/share/mpd/playlists"
    "${HOME}/.local/state"
)

for directory in "${RUNTIME_DIRS[@]}"; do

    mkdir -p "$directory"

    log_success "Verified: ${directory}"

done

if command -v xdg-user-dirs-update &>/dev/null; then
    xdg-user-dirs-update
fi

# ------------------------------------------------------------------------------
# Step 13: Configure Noctalia Greeter
# ------------------------------------------------------------------------------

echo ""
log_info "Step 13: Configuring Noctalia Greeter..."

GREETER_SESSION="$(command -v noctalia-greeter-session || true)"

if [[ -z "$GREETER_SESSION" ]]; then
    log_error "noctalia-greeter-session not found."
    exit 1
fi

log_success "Greeter session: ${GREETER_SESSION}"

# Verify greeter account.
if ! getent passwd greeter >/dev/null; then

    log_error "The greetd package did not create the greeter account."
    log_error "Check greetd installation and PAM configuration."
    exit 1

fi

# Initialize greeter system state.
if command -v noctalia-greeter-apply-appearance &>/dev/null; then

    sudo noctalia-greeter-apply-appearance --setup-system

    log_success "Greeter system state initialized."

else

    log_error "Noctalia Greeter initialization utility not found."
    exit 1

fi

# Back up existing greetd configuration.
GREETD_CONFIG="/etc/greetd/config.toml"

if [[ -f "$GREETD_CONFIG" ]]; then

    sudo cp -a \
        "$GREETD_CONFIG" \
        "${GREETD_CONFIG}.backup-${TIMESTAMP}"

    log_warn "Existing greetd configuration backed up."

fi

# Configure greetd.
sudo install -d -m 0755 /etc/greetd

sudo tee "$GREETD_CONFIG" >/dev/null <<EOF
[terminal]
vt = 1

[default_session]
command = "${GREETER_SESSION}"
user = "greeter"
EOF

log_success "greetd configured."

# ------------------------------------------------------------------------------
# Step 14: Verify Desktop Configuration
# ------------------------------------------------------------------------------

echo ""
log_info "Step 14: Verifying desktop components..."

for executable in niri noctalia-shell; do

    if command -v "$executable" &>/dev/null; then
        log_success "${executable} found."
    else
        log_error "${executable} not found."
        exit 1
    fi

done

# Check Niri configuration.
if [[ -d "${TARGET_CONFIG}/niri" ]]; then

    if grep -Rqs 'noctalia-shell' "${TARGET_CONFIG}/niri"; then
        log_success "Noctalia startup reference found."
    else
        log_warn "Noctalia startup command missing from Niri configuration."
        log_warn 'Add: spawn-at-startup "noctalia-shell"'
    fi

else

    log_warn "Niri configuration directory not found."

fi

# Check Niri session.
if find /usr/share/wayland-sessions \
    -maxdepth 1 \
    -iname '*niri*.desktop' \
    -print -quit 2>/dev/null | grep -q .; then

    log_success "Niri Wayland session found."

else

    log_warn "Niri Wayland session entry not found."

fi

# ------------------------------------------------------------------------------
# Step 15: Configure System Services
# ------------------------------------------------------------------------------

echo ""
log_info "Step 15: Configuring system services..."

# Networking.
sudo systemctl enable NetworkManager.service

# Graphical boot.
sudo systemctl set-default graphical.target

# Disable competing display managers.
OTHER_DISPLAY_MANAGERS=(
    gdm.service
    sddm.service
    lightdm.service
    lxdm.service
)

for service in "${OTHER_DISPLAY_MANAGERS[@]}"; do

    if systemctl is-enabled --quiet "$service" 2>/dev/null ||
       systemctl is-active --quiet "$service" 2>/dev/null; then

        log_warn "Disabling ${service}..."

        sudo systemctl disable --now "$service"

    fi

done

# Enable greetd.
# It will start on next boot.

sudo systemctl enable greetd.service

log_success "NetworkManager enabled."
log_success "Graphical boot configured."
log_success "greetd enabled."

# ------------------------------------------------------------------------------
# Step 16: Installation Summary
# ------------------------------------------------------------------------------

echo ""

echo -e "${BOLD}${GREEN}==============================================${NC}"
echo -e "${BOLD}${GREEN}          INSTALLATION COMPLETED              ${NC}"
echo -e "${BOLD}${GREEN}==============================================${NC}"

echo ""
echo -e "${CYAN}Desktop components:${NC}"
echo "  - Fedora 45"
echo "  - Niri Window Manager"
echo "  - Noctalia Shell"
echo "  - Noctalia Greeter"
echo "  - greetd Login Manager"

echo ""
echo -e "${CYAN}Applications:${NC}"
echo "  - Kitty"
echo "  - Cava"
echo "  - VLC"
echo "  - MPD"
echo "  - Thunar"

echo ""
echo -e "${CYAN}System components:${NC}"
echo "  - Wayland"
echo "  - XDG Portals"
echo "  - PipeWire"
echo "  - WirePlumber"
echo "  - NetworkManager"

echo ""
echo -e "${CYAN}Configuration:${NC}"
echo "  - .config deployed"
echo "  - .local deployed"
echo "  - Noctalia settings configured"
echo "  - Runtime directories created"
echo "  - greetd configured"

if [[ "$BACKUP_CREATED" == true ]]; then

    echo ""
    echo -e "${YELLOW}Backups:${NC}"
    echo "  ${BACKUP_ROOT}"

fi

echo ""
echo -e "${CYAN}Installation log:${NC}"
echo "  ${LOG_FILE}"

echo ""
echo -e "${BOLD}${YELLOW}Before rebooting:${NC}"
echo ""
echo "  1. Keep access to a TTY (Ctrl + Alt + F3)."
echo "  2. Verify your Niri configuration."
echo "  3. Ensure Noctalia Shell starts from Niri."
echo "  4. Verify the Niri session entry."
echo ""
echo -e "${BOLD}${GREEN}Reboot when ready:${NC}"
echo ""
echo "  sudo reboot"
echo ""
echo "After reboot:"
echo "  1. Noctalia Greeter should appear."
echo "  2. Select your user."
echo "  3. Enter your password."
echo "  4. Select Niri if prompted."
echo "  5. Enjoy your desktop!"
echo ""
echo -e "${BOLD}${GREEN}Installation finished successfully!${NC}"
echo ""
