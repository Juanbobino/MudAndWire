#!/usr/bin/env bash
# Exports the Godot port for the browser into build/web at the repository root.
#   godot/tools/export_web.sh           export only
#   godot/tools/export_web.sh --serve   export, then serve it on http://localhost:8060
# Needs Godot's export templates for the same version as the `godot` command
# (Editor > Manage Export Templates > Download and Install, in the editor).
set -euo pipefail

cd "$(dirname "$0")/.."
root="$(cd .. && pwd)"
version="$(godot --version | cut -d. -f1-4)"   # e.g. 4.7.2.stable

case "$(uname -s)" in
  Darwin) templates="$HOME/Library/Application Support/Godot/export_templates/$version" ;;
  *) templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$version" ;;
esac
if [ ! -f "$templates/web_nothreads_release.zip" ]; then
  echo "Godot $version web export templates are not installed (looked in $templates)." >&2
  echo "Install them from the Godot editor: Editor > Manage Export Templates > Download and Install." >&2
  exit 1
fi

mkdir -p "$root/build/web"
godot --headless --path . --import
godot --headless --path . --export-release "Web" "$root/build/web/index.html"
echo "Web build written to $root/build/web"

if [ "${1:-}" = "--serve" ]; then
  echo "Serving on http://localhost:8060 (Ctrl+C to stop)"
  python3 -m http.server 8060 --directory "$root/build/web"
fi
