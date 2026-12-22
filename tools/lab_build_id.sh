#!/bin/bash
# Pinball Lab · the build stamp (macOS). Every lab build carries its own id inside the app, so a report names the commit
# of the app that played — whichever tool built it (playlab_run.sh, shotlab_run.sh, lab_health.py) and however many
# builds ago build-id.txt was written.
#
#   ID=$(tools/lab_build_id.sh describe)        # BEFORE building: commit · dirty files · branch · time
#   tools/lab_build_id.sh write <app> "$ID"     # after a build that succeeded: put it in the app
#   tools/lab_build_id.sh read <app>            # the id, or "unstamped build …" if the app was rebuilt since by
#                                               # something that doesn't stamp (Xcode, a bare xcodebuild)
set -euo pipefail
STAMP=lab-build-id.txt

# The code's checksum: a Debug build keeps the code in GreyInvasionPinball.debug.dylib beside a tiny executable.
code_sum() {
  find "$1" -maxdepth 1 -type f \( -name GreyInvasionPinball -o -name '*.debug.dylib' \) | LC_ALL=C sort \
    | while IFS= read -r f; do shasum "$f" | cut -d' ' -f1; done | shasum | cut -d' ' -f1
}

case "${1:-}" in
  describe)
    DIRTY=$(git status --porcelain --untracked-files=no 2>/dev/null | awk '{print $2}' | xargs -n1 basename 2>/dev/null | tr '\n' ',' | sed 's/,$//' || true)
    if [ -n "$DIRTY" ]; then DIRTY="dirty: $DIRTY"; else DIRTY=clean; fi
    printf '%s · %s · %s · %s\n' "$(git rev-parse --short HEAD 2>/dev/null || echo nogit)" "$DIRTY" \
      "$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?')" "$(date '+%Y-%m-%d %H:%M')"
    ;;
  write)
    APP=${2:?app}; ID=${3:?id}
    printf '%s\n%s\n' "$ID" "$(code_sum "$APP")" > "$APP/$STAMP"
    ;;
  read)
    APP=${2:?app}
    if [ ! -f "$APP/$STAMP" ]; then echo "unstamped build"
    elif [ "$(sed -n 2p "$APP/$STAMP")" != "$(code_sum "$APP")" ]; then
      echo "unstamped build (rebuilt after $(sed -n 1p "$APP/$STAMP" | cut -d' ' -f1))"
    else sed -n 1p "$APP/$STAMP"; fi
    ;;
  *) echo "usage: lab_build_id.sh describe | write <app> <id> | read <app>" >&2; exit 64;;
esac
