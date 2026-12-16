#!/bin/bash
# Corre os testes unitários (tests/*.mc) no simulador do Connect IQ.
# O simulador tem de estar aberto. Variável: GARMIN_KEY (chave de programador).
set -e
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="$(tr -d '\r\n' < "$APPDATA/Garmin/ConnectIQ/current-sdk.cfg")"
# A chave que assinou o .iq da loja (Desktop/Garmin); a Tools/garmin-key só existe no outro PC.
KEY="${GARMIN_KEY:-$USERPROFILE/Desktop/Garmin/developer_key}"
[ -f "$KEY" ] || KEY="$USERPROFILE/Tools/garmin-key/developer_key"
OUT="${TEMP:-/tmp}/atmos-test"
rm -rf "$OUT" && mkdir -p "$OUT"
cp -R "$PROJECT/manifest.xml" "$PROJECT/resources" "$PROJECT/source" "$PROJECT/tests" "$OUT/"
printf 'project.manifest = manifest.xml\nbase.sourcePath = source;tests\n' > "$OUT/monkey.jungle"
cd "$OUT"
java -Xms1g -Dfile.encoding=UTF-8 -jar "$SDK/bin/monkeybrains.jar" -o atmos-test.prg -f monkey.jungle \
    -y "$KEY" -d instinct3solar45mm --unit-test -w 2>&1 | grep -E "ERROR|BUILD"
MSYS_NO_PATHCONV=1 "$SDK/bin/monkeydo.bat" atmos-test.prg instinct3solar45mm /t
