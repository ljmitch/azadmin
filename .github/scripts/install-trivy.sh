#!/usr/bin/env bash
set -euo pipefail

version=0.77.0
checksum=c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6
destination="${RUNNER_TEMP:?This installer runs on the Linux CI worker}/azadmin-trivy"
mkdir -p "$destination"
archive="$destination/trivy.tar.gz"
curl --fail --silent --show-error --location --retry 3 \
  "https://github.com/aquasecurity/trivy/releases/download/v${version}/trivy_${version}_Linux-64bit.tar.gz" \
  --output "$archive"
printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check --status
tar --extract --gzip --no-same-owner --file "$archive" --directory "$destination" trivy
rm -- "$archive"
printf '%s\n' "$destination" >> "${GITHUB_PATH:?}"
"$destination/trivy" --version
