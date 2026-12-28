#!/usr/bin/env bash

source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/config.sh"

lat="$1"
lon="$2"

# Con «19,43» o texto, jq fallaba y se guardaba «general» vacío: se perdían tus ajustes.
if ! [[ "$lat" =~ ^-?[0-9]+(\.[0-9]+)?$ && "$lon" =~ ^-?[0-9]+(\.[0-9]+)?$ ]]; then
    echo "uso: serpantinum location_manual LATITUD LONGITUD (con punto decimal, p. ej. 19.43 -99.13)" >&2
    exit 1
fi

now=$(date +%s)
bdc="$(curl -sL --max-time 10 "https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=${lat}&longitude=${lon}&localityLanguage=en")"

city="$(echo "$bdc" | jq -r '.city // .locality // .principalSubdivision // "Unknown"')"
country="$(echo "$bdc" | jq -r '.countryName // "Unknown"')"
code="$(echo "$bdc" | jq -r '.countryCode // "Unknown" | ascii_upcase')"
region="$(echo "$bdc" | jq -r '.principalSubdivision // "Unknown"')"

tz_req="$(curl -s --max-time 10 "https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&timezone=auto")"
tz="$(echo "$tz_req" | jq -r '.timezone // "UTC"')"

json="$(jq -n \
    --arg lat "$lat" \
    --arg lon "$lon" \
    --arg city "$city" \
    --arg region "$region" \
    --arg country "$country" \
    --arg code "$code" \
    --arg tz "$tz" \
    --argjson ts "$now" \
    '{
        latitude: ($lat|tonumber),
        longitude: ($lon|tonumber),
        city: $city,
        region: $region,
        country_name: $country,
        country_code: $code,
        timezone: $tz,
        source: "manual",
        updated_at: $ts
    }')"

gen="$(get_setting "general" '{}')"
updated="$(echo "$gen" | jq --argjson loc "$json" 'if type == "object" then . else {} end | .location = $loc')"
set_setting "general" "$updated" || exit 1
"$(dirname "$(realpath "${BASH_SOURCE[0]}")")/weather.sh" --getdata >/dev/null 2>&1 &
