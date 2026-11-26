#!/bin/bash
# Tira as capturas da loja no simulador (tem de estar aberto e sem ninguém a usá-lo),
# com dados reais do Open-Meteo para um local de demonstração.
#
# Uso: store/tools/capture.sh [nome…]    (a partir da pasta do projeto)
#      Com nomes (ex.: 04-valores 08-glance) refaz só essas, com a cache já existente.
# Variáveis: LAT/LON (terra) e MLAT/MLON (mar); por omissão Belfast e o Mar da Irlanda.
set -e
PROJECT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$PROJECT"
export LAT="${LAT:-54.60}" LON="${LON:--5.90}" MLAT="${MLAT:-54.70}" MLON="${MLON:--5.45}"
RAW="${TEMP:-/tmp}/atmos-store"
OUT="store/screenshots"
mkdir -p "$RAW" "$OUT"

# <nome> <espera em s> <argumentos do sim.sh>
ONLY=" $* "
shot() {
    local name=$1 wait=$2
    shift 2
    [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $name "* ]] || return 0
    bash tools/sim.sh "$@" > "$RAW/$name.log" 2>&1 &
    sleep "$wait"
    powershell -NoProfile -File tools/shot.ps1 -out "$RAW/$name.png"
    python store/tools/crop.py "$RAW/$name.png" "$OUT/$name.png"
}

# A primeira faz os pedidos reais; as outras usam a mesma cache (KEEP=1).
[ "$ONLY" = "  " ] || export KEEP=1
shot 01-overview 45 0
export KEEP=1
shot 02-timeline 35 1
shot 03-cursor 35 1 3
shot 04-valores 35 1 3 1
shot 05-marine 35 2
shot 06-marine-valores 35 2 6 1
shot 07-api-monitor 35 3

# Glance: a app normal (com glance) abre no glance e lê a mesma cache.
[ "$ONLY" = "  " ] || [[ "$ONLY" == *" 08-glance "* ]] || exit 0
SDK="$(tr -d '\r\n' < "$APPDATA/Garmin/ConnectIQ/current-sdk.cfg")"
KEY="${GARMIN_KEY:-$USERPROFILE/Tools/garmin-key/developer_key}"
java -Dfile.encoding=UTF-8 -jar "$SDK/bin/monkeybrains.jar" -o bin/atmos.prg -f monkey.jungle \
    -y "$KEY" -d instinct3solar45mm 2>&1 | grep -E "ERROR|BUILD"
# Duas vezes: o "fantasma" que o simulador deixa no ecrã preto passa a ser o próprio glance.
for pass in 1 2; do
    timeout 30 "$SDK/bin/monkeydo.bat" bin/atmos.prg instinct3solar45mm > /dev/null 2>&1 &
    sleep 12
done
powershell -NoProfile -File tools/shot.ps1 -out "$RAW/08-glance.png"
python store/tools/crop.py "$RAW/08-glance.png" "$OUT/08-glance.png"
