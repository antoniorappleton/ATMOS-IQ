#!/bin/bash
# Compila uma cópia de teste do ATMOS IQ e abre-a no simulador numa página escolhida.
# A cópia não tem glance (para o simulador abrir logo a app) e usa uma posição fixa
# de teste. Não altera o projeto.
#
# Uso: tools/sim.sh <página 0-6> [cursor] [detalhe]
#   página  0 Visão Geral, 1 Alertas, 2 Linha do Tempo, 3 Mar & Tempo, 4 API Monitor,
#           5 Weather Timeline, 6 Marine Timeline
#   cursor  horas a somar à hora atual (Timelines)
#   detalhe 1 = mostra os valores exatos
# Variáveis: GARMIN_KEY (chave de programador), LAT/LON (posição de teste),
# MLAT/MLON (ponto marítimo de teste).
set -e
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="$(tr -d '\r\n' < "$APPDATA/Garmin/ConnectIQ/current-sdk.cfg")"
# A chave que assinou o .iq da loja (Desktop/Garmin); a Tools/garmin-key só existe no outro PC.
KEY="${GARMIN_KEY:-$USERPROFILE/Desktop/Garmin/developer_key}"
[ -f "$KEY" ] || KEY="$USERPROFILE/Tools/garmin-key/developer_key"
LAT="${LAT:-38.72}"
LON="${LON:--9.14}"
MLAT="${MLAT:-38.780}"
MLON="${MLON:--9.550}"
OUT="${TEMP:-/tmp}/atmos-sim"

rm -rf "$OUT" && mkdir -p "$OUT"
cp -R "$PROJECT/manifest.xml" "$PROJECT/monkey.jungle" "$PROJECT/resources" "$PROJECT/source" "$OUT/"
# Sem glance: apaga getGlanceView (do comentário anterior até ao fim da função).
sed -i '/Na lista de glances/,/^    }$/d' "$OUT/source/AtmosApp.mc"
sed -i "s|<property id=\"Lat\" type=\"string\"></property>|<property id=\"Lat\" type=\"string\">$LAT</property>|; s|<property id=\"Lon\" type=\"string\"></property>|<property id=\"Lon\" type=\"string\">$LON</property>|" "$OUT/resources/properties/properties.xml"
sed -i "s|<property id=\"MarineLat\" type=\"string\"></property>|<property id=\"MarineLat\" type=\"string\">$MLAT</property>|; s|<property id=\"MarineLon\" type=\"string\"></property>|<property id=\"MarineLon\" type=\"string\">$MLON</property>|" "$OUT/resources/properties/properties.xml"
sed -i "s/    var page as Number = PAGE_OVERVIEW;/    var page as Number = ${1:-0};/" "$OUT/source/views/AtmosView.mc"
if [ -n "$2" ]; then
    # Cursor N horas depois da hora atual.
    sed -i "s/        cursorT = nowHour();/        cursorT = nowHour() + $2 * 3600;/" "$OUT/source/views/AtmosView.mc"
fi
if [ "$3" = 1 ]; then
    sed -i "s/    var detail as Boolean = false;/    var detail as Boolean = true;/" "$OUT/source/views/AtmosView.mc"
fi
# Estado limpo no simulador: definições e cache do ATMOS (KEEP=1 mantém a cache).
SIMAPPS="$TEMP/com.garmin.connectiq/GARMIN/APPS"
# O simulador guarda a app pelo UUID com o nome do 1.º .prg instalado (ATMOS ou ATMOS-TEST).
rm -f "$SIMAPPS"/SETTINGS/ATMOS*.SET
if [ "$KEEP" != 1 ]; then
    rm -f "$SIMAPPS"/DATA/ATMOS*.DAT "$SIMAPPS"/DATA/ATMOS*.IDX
fi
cd "$OUT"
java -Xms1g -Dfile.encoding=UTF-8 -jar "$SDK/bin/monkeybrains.jar" -o atmos.prg -f monkey.jungle \
    -y "$KEY" -d instinct3solar45mm -w 2>&1 | grep -E "ERROR|BUILD"
timeout 30 "$SDK/bin/monkeydo.bat" atmos.prg instinct3solar45mm || true
