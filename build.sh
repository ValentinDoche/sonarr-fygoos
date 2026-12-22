#!/bin/bash
# Build sonarr.fpk, one package for ARM64 and x86-64:
#   1. download the Sonarr releases matching package/manifest's version
#      (checked against the SHA-256 that GitHub publishes for each asset),
#   2. compile the shared gateway (gateway-fygoos, pinned in src/go.mod),
#   3. pack with fnpack, then fix file modes (fnpack on Windows packs scripts
#      as 0666).
#   FNPACK=/path/to/fnpack ./build.sh   ->  dist/sonarr.fpk
set -e
cd "$(dirname "$0")"
FNPACK="${FNPACK:-fnpack}"
FNPACK="$(command -v "$FNPACK" || realpath "$FNPACK")"

# Sonarr's own version has four parts; fnpack allows three (x.y.z-r), so the
# manifest carries the first three and this file the full one.
SONARR_VERSION=4.0.20.3014
PKG_VERSION="$(sed -n 's/^version=//p' package/manifest)"
[ "${PKG_VERSION%-*}" = "${SONARR_VERSION%.*}" ] \
  || { echo "manifest version $PKG_VERSION does not match Sonarr $SONARR_VERSION" >&2; exit 1; }
VERSION="$SONARR_VERSION"
CACHE=".cache/$VERSION"
mkdir -p "$CACHE" dist

[ -f "$CACHE/release.json" ] || curl -fsSL \
  "https://api.github.com/repos/Sonarr/Sonarr/releases/tags/v$VERSION" -o "$CACHE/release.json"

rm -rf package/app/bin package/app/sonarr-* package/app/licenses
mkdir -p package/app/bin package/app/licenses
for pair in arm64:arm64 x64:amd64; do
  upstream="${pair%%:*}" arch="${pair##*:}"
  file="Sonarr.main.$VERSION.linux-$upstream.tar.gz"

  if [ ! -f "$CACHE/$file" ]; then
    curl -fsSL "https://github.com/Sonarr/Sonarr/releases/download/v$VERSION/$file" -o "$CACHE/$file.part"
    mv "$CACHE/$file.part" "$CACHE/$file"
  fi
  digest="$(python -I - "$CACHE/release.json" "$file" <<'PY'
import json, sys
for a in json.load(open(sys.argv[1], encoding="utf-8"))["assets"]:
    if a["name"] == sys.argv[2]:
        print(a["digest"].split(":", 1)[1])
PY
)"
  [ -n "$digest" ] || { echo "No digest for $file" >&2; exit 1; }
  echo "$digest  $CACHE/$file" | sha256sum -c --quiet -

  # Sonarr reads ../package_info only when it runs from a folder named bin.
  dir="package/app/sonarr-$arch"
  mkdir -p "$dir"
  tar -xzf "$CACHE/$file" -C "$dir"
  mv "$dir/Sonarr" "$dir/bin"
  cp "$dir/bin/LICENSE.md" package/app/licenses/Sonarr-LICENSE.md
  # Sonarr shows this instead of its own updater.
  cat > "$dir/package_info" <<INFO
PackageVersion=$VERSION ($PKG_VERSION)
PackageAuthor=[ValentinD](https://github.com/ValentinDoche/sonarr-fygoos)
UpdateMethod=External
UpdateMethodMessage=download the new sonarr.fpk from the [releases page](https://github.com/ValentinDoche/sonarr-fygoos/releases) and install it over this one, in the FygoOS App Center.
Branch=main
INFO
  (cd src && CGO_ENABLED=0 GOOS=linux GOARCH=$arch \
    go build -trimpath -ldflags="-s -w" -o "../package/app/bin/gateway-$arch" \
    github.com/ValentinDoche/gateway-fygoos/cmd/gateway)
done

(cd package && "$FNPACK" build --nosign)
mv package/*.fpk dist/sonarr.fpk
python -I tools/fixperms.py dist/sonarr.fpk
echo "Built dist/sonarr.fpk (Sonarr $VERSION)"
