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
flutter='/Users/ferchopv/development/flutter/bin/flutter'
env_file="$repo_root/.env"

if [[ ! -x "$flutter" ]]; then
  printf '%s\n' 'No se encuentra el SDK Flutter 3.47.9 configurado.' >&2
  exit 1
fi
if [[ ! -f "$env_file" ]]; then
  printf '%s\n' 'Falta .env en trufi-app. Copia .env.example a .env y configura tu clave localmente.' >&2
  exit 1
fi

# Flutter interpreta el archivo; no cargarlo como codigo shell ni mostrar valores.
cd -- "$repo_root"
run_args=(run --debug --no-pub "--dart-define-from-file=$env_file")
if [[ $# -eq 1 ]]; then
  run_args+=(-d "$1")
fi
exec "$flutter" "${run_args[@]}"
