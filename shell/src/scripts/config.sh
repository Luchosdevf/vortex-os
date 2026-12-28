#!/usr/bin/env bash

source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/caching.sh"

CONFIG_SETTINGS_JSON="${QS_SETTINGS:-$HOME/.config/serpantinum/settings.json}"

_config_ensure_settings() {
    local dir
    dir="$(dirname "$CONFIG_SETTINGS_JSON")"
    [[ -d "$dir" ]] || mkdir -p "$dir"
    [[ -s "$CONFIG_SETTINGS_JSON" ]] || echo '{}' > "$CONFIG_SETTINGS_JSON"
}

# Cambia settings.json con jq: temporal y mv, para que el disco lleno o un corte no lo dejen a medias. Si es un
# enlace se escribe en su destino; conserva los permisos.
_config_cambiar() {
    local destino tmp nuevo
    destino="$(readlink -f -- "$CONFIG_SETTINGS_JSON")" && [[ -w "$destino" ]] &&
        nuevo="$(jq "$@" "$destino" 2>/dev/null)" && [[ -n "$nuevo" ]] &&
        tmp="$(mktemp "${destino%/*}/.vortex-XXXXXX")" || return 1
    chmod --reference="$destino" "$tmp" && printf '%s\n' "$nuevo" | cat > "$tmp" &&
        sync "$tmp" && mv -f -- "$tmp" "$destino" && return 0
    rm -f -- "$tmp"
    return 1
}

get_setting() {
    local key="$1"
    local fallback="${2:-}"
    _config_ensure_settings
    local val
    val="$(jq -r --arg k "$key" 'if has($k) then .[$k] else "__MISSING__" end' "$CONFIG_SETTINGS_JSON" 2>/dev/null)"
    if [[ "$val" == "__MISSING__" || "$val" == "null" ]]; then
        printf '%s' "$fallback"
    else
        printf '%s' "$val"
    fi
}

set_setting() {
    local key="$1"
    local value="$2"
    _config_ensure_settings

    local json_value
    # Si ya es JSON (también false y null) se guarda tal cual; si no, como texto.
    if jq -n --argjson v "$value" 1 > /dev/null 2>&1; then
        json_value="$value"
    else
        json_value="$(jq -Rn --arg v "$value" '$v')"
    fi

    _config_cambiar --arg k "$key" --argjson v "$json_value" '. + {($k): $v}' && return 0
    echo "no pude guardar «$key» en $CONFIG_SETTINGS_JSON" >&2
    return 1
}

update_settings_bulk() {
    local json_obj="$1"
    _config_ensure_settings
    _config_cambiar --argjson patch "$json_obj" '. + $patch' && return 0
    echo "no pude guardar los ajustes en $CONFIG_SETTINGS_JSON" >&2
    return 1
}
