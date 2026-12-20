#!/usr/bin/env bash
# Before the first switch only. Quit KiCad and run as drew with /persist mounted.
set -euo pipefail
case ${1:-} in
--check | --apply) ;;
*)
  echo "Usage: $0 --check | --apply" >&2; exit 2
  ;;
esac

mountpoint -q /persist || {
  echo "/persist is not mounted" >&2; exit 1
}
paths=(.config/kicad .local/share/kicad)
for path in "${paths[@]}"; do
  src="$HOME/$path"
  dst="/persist$src"
  [[ -d $src && ! -L $src && ! -L $dst ]] || {
    echo "Unexpected path: $path" >&2; exit 1
  }
  if [[ -e $dst ]]; then
    diff -qr --no-dereference "$src" "$dst" || {
      echo "Conflicting destination: $dst. No files were copied." >&2
      exit 1
    }
  fi
done

for path in "${paths[@]}"; do
  src="$HOME/$path"
  dst="/persist$src"
  if [[ ! -e $dst ]]; then
    echo "Copy $src to $dst"
    [[ $1 == --apply ]] || continue
    cp -aT --no-clobber "$src" "$dst"
  fi
  diff -qr --no-dereference "$src" "$dst"
  echo "Verified $dst"
done
