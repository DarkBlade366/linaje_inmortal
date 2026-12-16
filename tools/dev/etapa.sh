#!/usr/bin/env bash
# Development only: opens the game a few seconds before a stage of the first
# realm, after the automatic player has lived the stages before it, so that
# stage can be tried by hand. Never touches the real saves: the game lives in
# user://prueba_etapa/ and is made again on every run.
# Usage, from the project folder:
#   tools/dev/etapa.sh <stage 1-9> [seed] [profile: occasional|steady|dedicated]
set -euo pipefail
cd "$(dirname "$0")/../.."
stage="${1:-}"
if [[ ! "$stage" =~ ^[1-9]$ ]]; then
	echo "Uso: tools/dev/etapa.sh <etapa 1-9> [semilla] [perfil]" >&2
	exit 1
fi
seed="${2:-7}"
profile="${3:-steady}"
folder="user://prueba_etapa/"
echo "Jugando solo hasta la etapa $stage (unos segundos)..."
made="$(nice godot --headless --audio-driver Dummy --path . -s tools/dev/stage_game.gd -- \
	--stage="$stage" --seed="$seed" --profile="$profile" --folder="$folder" 2>&1 || true)"
if ! grep -q "STAGE GAME READY" <<<"$made"; then
	echo "No se pudo preparar la partida:" >&2
	grep -iE "error|did not|usage|must" <<<"$made" >&2 || echo "$made" | tail -20 >&2
	exit 1
fi
grep "STAGE GAME READY" <<<"$made"
echo "En Cultivo, abajo, tienes botones de prueba: velocidad, +horas, Traer suceso, +Recursos."
godot --path . -- --save-folder="$folder" --dev-tools
