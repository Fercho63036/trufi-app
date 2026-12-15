#!/bin/bash
set -euo pipefail

usage() {
  printf '%s\n' 'Uso: scripts/run_trufibol_android.sh [ID_ANDROID]'
}

if [[ $# -eq 1 && ( "$1" == '--help' || "$1" == '-h' ) ]]; then
  usage
  exit 0
fi
if [[ $# -gt 1 || ( $# -eq 1 && "$1" == -* ) ]]; then
  usage >&2
  exit 2
fi

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
flutter="${FLUTTER_BIN:-flutter}"
env_file="$repo_root/.env"

if ! command -v "$flutter" >/dev/null; then
  printf '%s\n' 'No se encuentra Flutter. Configura PATH o FLUTTER_BIN.' >&2
  exit 1
fi
if [[ ! -f "$env_file" ]]; then
  printf '%s\n' 'Falta .env en trufi-app. Copia .env.example a .env y configura tu clave localmente.' >&2
  exit 1
fi

if ! command -v adb >/dev/null; then
  printf '%s\n' 'No se encuentra adb. Añade Android platform-tools a PATH.' >&2
  exit 1
fi
devices="$(adb devices | awk '$2 == "device" { print $1 }')"
device="${1:-}"
if [[ -z "$device" && -n "$devices" && "$devices" != *$'\n'* ]]; then
  device="$devices"
fi
if [[ -z "$device" ]] || ! grep -Fxq -- "$device" <<< "$devices"; then
  printf '%s\n' 'Conecta un Android autorizado o indica su ID exacto de adb devices.' >&2
  exit 2
fi

# Flutter interpreta el archivo; no cargarlo como codigo shell ni mostrar valores.
cd -- "$repo_root"
exec "$flutter" run --debug --no-pub -d "$device" "--dart-define-from-file=$env_file"
