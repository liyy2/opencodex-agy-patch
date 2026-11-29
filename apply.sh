#!/usr/bin/env bash
# Apply the Antigravity (agy acp) patch to an npm-installed OpenCodex 2.100.11.
set -euo pipefail

patch_file="$(cd "$(dirname "$0")" && pwd)/opencodex-2.100.11-agy-acp.patch"
package_dir="${OPENCODEX_PKG:-$(npm root -g)/@bitkyc08/opencodex}"
version="$(node -p "require(process.argv[1]).version" "$package_dir/package.json")"
if [ "$version" != "2.100.11" ]; then
  echo "This patch is for OpenCodex 2.100.11, but $package_dir has version $version." >&2
  exit 1
fi

# Stops here, before any change, if the patch does not apply or was already applied.
patch --dry-run --forward -p1 -d "$package_dir" < "$patch_file" > /dev/null

backup_dir="${OPENCODEX_AGY_PATCH_BACKUP:-$HOME/.opencodex/agy-patch-backup-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$backup_dir"
cp -R "$package_dir/src" "$backup_dir/"
patch --forward -p1 -d "$package_dir" < "$patch_file"
echo "Patched $package_dir. The original src folder is in $backup_dir."
echo "Run 'ocx restart' to load the patched code."
