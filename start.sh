#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
PORT="${PORT:-4567}"
HOST="${HOST:-127.0.0.1}"
exec ruby server.rb
