#!/bin/bash
# Tira as capturas da loja no simulador (tem de estar aberto e sem ninguém a usá-lo),
# com dados reais do Open-Meteo para um local de demonstração.
#
# Uso: store/tools/capture.sh [nome…]    (a partir da pasta do projeto)
#      Com nomes (ex.: 06-valores 09-glance) refaz só essas, com a cache já existente.
# Variáveis: LAT/LON (terra) e MLAT/MLON (mar); por omissão Bergen e o mar ao largo
# (vento e chuva frequentes: mostram os alertas). Para um dia calmo, por ex. Lisboa:
#   LAT=38.72 LON=-9.14 MLAT=38.78 MLON=-9.55 store/tools/capture.sh
set -e
PROJECT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$PROJECT"
export LAT="${LAT:-60.39}" LON="${LON:-5.32}" MLAT="${MLAT:-60.40}" MLON="${MLON:-4.80}"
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
shot 01-visao-geral 45 0
export KEEP=1
shot 02-alertas 35 1
shot 03-linha-do-tempo 35 2
shot 04-mar 35 3
shot 05-timeline 35 5 3
shot 06-valores 35 5 3 1
shot 07-marine-timeline 35 6 4
shot 08-api-monitor 35 4

# Glance: a app normal (com glance) abre no glance e lê a mesma cache.
[ "$ONLY" = "  " ] || [[ "$ONLY" == *" 09-glance "* ]] || exit 0
SDK="$(tr -d '\r\n' < "$APPDATA/Garmin/ConnectIQ/current-sdk.cfg")"
# A chave que assinou o .iq da loja (Desktop/Garmin); a Tools/garmin-key só existe no outro PC.
KEY="${GARMIN_KEY:-$USERPROFILE/Desktop/Garmin/developer_key}"
[ -f "$KEY" ] || KEY="$USERPROFILE/Tools/garmin-key/developer_key"
java -Dfile.encoding=UTF-8 -jar "$SDK/bin/monkeybrains.jar" -o bin/atmos.prg -f monkey.jungle \
    -y "$KEY" -d instinct3solar45mm 2>&1 | grep -E "ERROR|BUILD"
# Duas vezes: o "fantasma" que o simulador deixa no ecrã preto passa a ser o próprio glance.
for pass in 1 2; do
    timeout 30 "$SDK/bin/monkeydo.bat" bin/atmos.prg instinct3solar45mm > /dev/null 2>&1 &
    sleep 12
done
powershell -NoProfile -File tools/shot.ps1 -out "$RAW/09-glance.png"
python store/tools/crop.py "$RAW/09-glance.png" "$OUT/09-glance.png"
