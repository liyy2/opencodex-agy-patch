#!/usr/bin/env bash
# Apply the Antigravity (agy acp) patch that matches an npm-installed OpenCodex.
set -euo pipefail

patch_dir="$(cd "$(dirname "$0")" && pwd)"
package_dir="${OPENCODEX_PKG:-$(npm root -g)/@bitkyc08/opencodex}"
version="$(node -p "require(process.argv[1]).version" "$package_dir/package.json")"
patch_file="$patch_dir/opencodex-$version-agy-acp.patch"
if [ ! -f "$patch_file" ]; then
  supported="$(cd "$patch_dir" && ls opencodex-*-agy-acp.patch | sed 's/^opencodex-//; s/-agy-acp\.patch$//' | paste -sd ' ' -)"
  echo "No patch for OpenCodex $version in $package_dir. Patches exist for: $supported." >&2
  exit 1
fi

# Stops here, before any change, if the patch does not apply or was already applied.
patch --dry-run --forward -p1 -d "$package_dir" < "$patch_file" > /dev/null

backup_dir="${OPENCODEX_AGY_PATCH_BACKUP:-$HOME/.opencodex/agy-patch-backup-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$backup_dir"
cp -R "$package_dir/src" "$backup_dir/"
patch --forward -p1 -d "$package_dir" < "$patch_file"
echo "Patched $package_dir with $(basename "$patch_file"). The original src folder is in $backup_dir."
echo "Run 'ocx restart' to load the patched code."
