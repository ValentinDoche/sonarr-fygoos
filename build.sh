#!/bin/bash
# Build one Sonarr package per architecture:
#   1. download the Sonarr release matching package/manifest's version
#      (checked against the SHA-256 that GitHub publishes for each asset),
#   2. compile the shared gateway (gateway-fygoos, pinned in src/go.mod),
#   3. pack with fnpack, then fix file modes (fnpack on Windows packs scripts
#      as 0666).
#   FNPACK=/path/to/fnpack ./build.sh   ->  dist/sonarr-arm64.fpk, dist/sonarr-x86.fpk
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

for pair in arm64:arm x64:x86; do
  upstream="${pair%%:*}" platform="${pair##*:}"
  goarch="$upstream"; [ "$goarch" = x64 ] && goarch=amd64
  file="Sonarr.main.$VERSION.linux-$upstream.tar.gz"

  if [ ! -f "$CACHE/$file" ]; then
    curl -fsSL "https://github.com/Sonarr/Sonarr/releases/download/v$VERSION/$file" -o "$CACHE/$file.part"
    mv "$CACHE/$file.part" "$CACHE/$file"
  fi
  digest="$(python -I - "$CACHE/release.json" "$file" <<'PY'
import json, sys
for a in json.load(open(sys.argv[1]))["assets"]:
    if a["name"] == sys.argv[2]:
        print(a["digest"].split(":", 1)[1])
PY
)"
  [ -n "$digest" ] || { echo "No digest for $file" >&2; exit 1; }
  echo "$digest  $CACHE/$file" | sha256sum -c --quiet -

  # Stage a copy of the package for this architecture.
  stage=".build/$platform"
  rm -rf "$stage" && mkdir -p "$stage"
  cp -r package/. "$stage/"
  sed -i "s/^platform=.*/platform=$platform/" "$stage/manifest"
  mkdir -p "$stage/app/bin"
  # Sonarr reads ../package_info only when it runs from a folder named bin.
  mkdir -p "$stage/app/sonarr"
  tar -xzf "$CACHE/$file" -C "$stage/app/sonarr"
  mv "$stage/app/sonarr/Sonarr" "$stage/app/sonarr/bin"
  # Sonarr shows this instead of its own updater.
  cat > "$stage/app/sonarr/package_info" <<INFO
PackageVersion=$VERSION ($PKG_VERSION)
PackageAuthor=[ValentinD](https://github.com/ValentinDoche/sonarr-fygoos)
UpdateMethod=External
UpdateMethodMessage=Updates come with new versions of the FygoOS package in the App Center.
Branch=main
INFO
  (cd src && CGO_ENABLED=0 GOOS=linux GOARCH=$goarch \
    go build -trimpath -ldflags="-s -w" -o "../$stage/app/bin/gateway" \
    github.com/ValentinDoche/gateway-fygoos/cmd/gateway)

  (cd "$stage" && "$FNPACK" build --nosign)
  mv "$stage"/*.fpk "dist/sonarr-$platform.fpk"
  [ "$platform" = arm ] && mv "dist/sonarr-arm.fpk" "dist/sonarr-arm64.fpk"
done
for f in dist/sonarr-arm64.fpk dist/sonarr-x86.fpk; do python -I tools/fixperms.py "$f"; done
rm -rf .build
echo "Built dist/sonarr-arm64.fpk and dist/sonarr-x86.fpk (Sonarr $VERSION)"
