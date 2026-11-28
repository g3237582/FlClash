#!/usr/bin/env bash
# Copy EasyTier FFI sources onto the Clash.Meta submodule working tree,
# then patch upstream's native EasyTier outbound so ffi-library still works.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
overlay="$root/core/easytier_overlay"
dest="$root/core/Clash.Meta"

if [[ ! -d "$overlay" ]]; then
  echo "missing $overlay" >&2
  exit 1
fi
if [[ ! -d "$dest" ]]; then
  echo "missing $dest (run git submodule update --init --recursive)" >&2
  exit 1
fi

while IFS= read -r -d '' file; do
  rel="${file#"$overlay"/}"
  mkdir -p "$dest/$(dirname "$rel")"
  cp -a "$file" "$dest/$rel"
done < <(find "$overlay" -type f ! -name SOURCE.txt ! -path "$overlay/patches/*" -print0)

restore_if_replaced() {
  local path="$1"
  local marker="$2"
  if [[ -f "$dest/$path" ]] && ! grep -q "$marker" "$dest/$path"; then
    git -C "$dest" checkout -- "$path"
  fi
}

# An older overlay replaced these with pre-v0.9.5 snapshots.
restore_if_replaced adapter/outbound/easytier.go 'easytier-go'
restore_if_replaced go.mod 'github.com/easytier/easytier/easytier-go'
restore_if_replaced go.sum 'github.com/easytier/easytier/easytier-go'

apply_patch() {
  local patch="$1"
  local file="$2"
  local marker="$3"
  if grep -q "$marker" "$dest/$file"; then
    return 0
  fi
  patch -d "$dest" -p1 --forward --batch <"$patch"
}

apply_patch "$overlay/patches/easytier_ffi.patch" \
  adapter/outbound/easytier.go 'proxy:"ffi-library,omitempty"'
apply_patch "$overlay/patches/easytier_stub.patch" \
  adapter/outbound/easytier_stub.go 'proxy:"ffi-library,omitempty"'

mod="$dest/go.mod"
sum="$dest/go.sum"
if [[ -f "$mod" ]] && ! grep -q 'github.com/ebitengine/purego v' "$mod"; then
  awk '
    !done && /github.com\/dlclark\/regexp2/ {
      print
      print "\tgithub.com/ebitengine/purego v0.8.4"
      done = 1
      next
    }
    { print }
  ' "$mod" >"$mod.tmp"
  mv "$mod.tmp" "$mod"
fi
if [[ -f "$sum" ]] && ! grep -q 'github.com/ebitengine/purego v0.8.4 ' "$sum"; then
  cat >>"$sum" <<'EOF'
github.com/ebitengine/purego v0.8.4 h1:CF7LEKg5FFOsASUj0+QwaXf8Ht6TlFxg09+S9wz0omw=
github.com/ebitengine/purego v0.8.4/go.mod h1:iIjxzd6CiRiOG0UyXP+V1+jWqUXVjPKLAI0mRfJZTmQ=
EOF
fi

echo "Applied EasyTier overlay to $dest"
