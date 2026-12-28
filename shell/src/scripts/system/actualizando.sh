# Mientras «vortex actualizar» tiene pedido que no se apague (systemd-inhibit), apagar o reiniciar desde el
# shell no lo salta: lo dice y sale con 75. Lo incluyen poweroff.sh y reboot.sh.
marca="${XDG_RUNTIME_DIR:-/tmp}/vortex-actualizando"
pid=""
[[ -s "$marca" ]] && read -r pid <"$marca"
if [[ "$pid" =~ ^[0-9]+$ && "$(cat "/proc/$pid/comm" 2>/dev/null)" == systemd-inhibit ]]; then
    source "$(dirname "${BASH_SOURCE[0]}")/../i18n.sh"
    notify-send -a "Vortexine's OS" -i system-software-update "$(t "lock.power.updating_title")" "$(t "lock.power.updating")" 2>/dev/null
    exit 75
fi
