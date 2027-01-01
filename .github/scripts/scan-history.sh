#!/usr/bin/env bash
set -euo pipefail
umask 077

# GitHub latest is currently Betterleaks v2.0.3, but `latest` aliases this
# reviewed pin so a later unreviewed v2 patch or a new major cannot land in
# CI without a wrapper review. Checksum verification still uses the release
# metadata for the resolved tag.
pinned_v2=v2.0.3
version="${BETTERLEAKS_VERSION:-$pinned_v2}"
case "$version" in
  latest)
    printf 'Betterleaks latest is pinned to %s; floating GitHub latest is not used.\n' "$pinned_v2"
    version="$pinned_v2"
    selector="tags/$version"
    ;;
  *)
    [[ "$version" =~ ^v2\.[0-9]+\.[0-9]+$ ]] || { echo 'Use a stable Betterleaks v2 tag such as v2.0.3.' >&2; exit 2; }
    selector="tags/$version"
    ;;
esac

if [[ "$(git rev-parse --is-shallow-repository)" != false ]]; then
  echo 'Betterleaks needs a full checkout to scan branch history.' >&2
  exit 2
fi

private_dir="$(mktemp -d)"
trap 'rm -f -- "$private_dir/archive" "$private_dir/betterleaks" "$private_dir/config.toml" "$private_dir/ignore" "$private_dir/findings.json" "$private_dir/scan.log"; rmdir -- "$private_dir"' EXIT
mkdir -p reports
# Authenticate when a token is available: unauthenticated API calls share a
# 60/hr limit per runner egress IP and 403 once strangers exhaust it.
api_headers=()
if [[ -n "${GITHUB_TOKEN:-}" ]]; then
  api_headers=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
fi
release="$(curl -fsSL --retry 3 "${api_headers[@]}" "https://api.github.com/repos/betterleaks/betterleaks/releases/$selector")"
tag="$(jq -er 'select(.draft == false and .prerelease == false) | .tag_name' <<< "$release")"
if [[ ! "$tag" =~ ^v2\.[0-9]+\.[0-9]+$ ]]; then
  echo 'The Betterleaks CLI contract has changed. Review the new major version or select a stable v2 tag such as v2.0.3.' >&2
  exit 2
fi
if [[ "$tag" != "$version" ]]; then
  echo 'Betterleaks version resolution did not return the requested tag.' >&2
  exit 2
fi
asset="betterleaks_${tag#v}_linux_x64.tar.gz"
digest="$(jq -er --arg asset "$asset" '.assets[] | select(.name == $asset) | .digest | select(test("^sha256:[0-9a-f]{64}$"))' <<< "$release")"
curl -fsSL --retry 3 "https://github.com/betterleaks/betterleaks/releases/download/$tag/$asset" -o "$private_dir/archive"
printf '%s  %s\n' "${digest#sha256:}" "$private_dir/archive" | sha256sum -c --status
tar -xzf "$private_dir/archive" --no-same-owner -C "$private_dir" betterleaks
printf 'Betterleaks %s\n' "$tag"

# v2 does not auto-load repository config or ignore files. Keep built-in rules
# and force detection-only mode: -v now means live credential validation.
# The global v1 --timeout flag is gone, so bound the scan with timeout(1).
# Ignore only the SHA-256 of the documented assembly version in scar 1.
# Do not embed that value here: the history scan would flag the wrapper.
# Do not raise --confidence, which would hide other low-confidence findings.
min_version="${tag#v}"
cat > "$private_dir/config.toml" <<EOF
minVersion = "${min_version}"

[extend]
useDefault = true
EOF
printf '%s\n' 'f3c7a7e9c9688919e7b2f78955dca25e684452ea9ffa739507ac3724d5e00c09' > "$private_dir/ignore"
status=0
timeout 300 "$private_dir/betterleaks" git . --revision=HEAD --redact --silent \
  --config "$private_dir/config.toml" --ignore-file "$private_dir/ignore" \
  --no-allow-signatures --validate=false --analyze=false --exit-code 23 \
  -o "$private_dir/findings.json" \
  > "$private_dir/scan.log" 2>&1 || status=$?

if [[ "$status" == 124 ]]; then
  echo 'Betterleaks scan timed out.' >&2
  exit 1
fi
if [[ "$status" != 0 && "$status" != 23 ]]; then
  printf 'Betterleaks scan failed (exit %s).\n' "$status" >&2
  exit 1
fi
count="$(jq -er --arg version "${tag#v}" '
  if .schema_version == "1"
     and (.findings | type == "array")
     and .scan.state == "complete"
     and .scan.betterleaks_version == $version
     and .scan.num_findings == (.findings | length)
  then (.findings | length)
  else error("Expected a complete Betterleaks v2 JSON report")
  end
' "$private_dir/findings.json")"
jq -n --arg version "$tag" --arg archive_sha256 "${digest#sha256:}" --argjson count "$count" \
  '{version:$version,archive_sha256:$archive_sha256,scope:"commits reachable from HEAD",findings:$count}' \
  > reports/betterleaks-summary.json
printf 'Betterleaks history scan: %s findings\n' "$count"
[[ "$status" == 0 && "$count" == 0 ]]
