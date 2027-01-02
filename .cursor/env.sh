# shellcheck shell=sh
# Source this file to put the toolchains from .cursor/install.sh first on PATH:
#   . .cursor/env.sh
# It does nothing on a machine where .cursor/install.sh has not run.

_sdks_home="${POSTSHIBA_SDKS_HOME:-$HOME/.local/share/postshiba-sdks}"
if [ -f "$_sdks_home/env" ]; then
  # shellcheck source=/dev/null
  . "$_sdks_home/env"
fi
unset _sdks_home
