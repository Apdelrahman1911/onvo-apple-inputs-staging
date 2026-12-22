#!/usr/bin/env bash
# Prove that an anonymous client cannot pull a GHCR reference.
#
#   scripts/ci/apple-linux/assert-ghcr-anonymous-denied.sh ghcr.io/OWNER/NAME[:TAG|@sha256:DIGEST]
#
# Exits 0 only when GHCR refuses anonymous access with HTTP 401 or 403.
set -euo pipefail

reference=${1:?usage: assert-ghcr-anonymous-denied.sh ghcr.io/OWNER/NAME[:TAG|@DIGEST]}
[[ "$reference" =~ ^ghcr\.io/([a-z0-9._-]+/[a-z0-9._/-]+)(:[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}|@sha256:[0-9a-f]{64})$ ]] || {
  echo "Unsupported GHCR reference: $reference" >&2
  exit 2
}
repository=${BASH_REMATCH[1]}
suffix=${BASH_REMATCH[2]}
if [[ "$suffix" == @* ]]; then
  manifest_ref=${suffix#@}
else
  manifest_ref=${suffix#:}
fi

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
token_status=$(curl --silent --show-error --proto '=https' --max-time 30 --retry 2 \
  --output "$work/token.json" --write-out '%{http_code}' \
  "https://ghcr.io/token?scope=repository:${repository}:pull&service=ghcr.io")
case "$token_status" in
  401|403)
    echo "anonymous_token_status=$token_status (denied) reference=$reference"
    exit 0
    ;;
  200) ;;
  *) echo "Unexpected anonymous token status $token_status for $reference" >&2; exit 1 ;;
esac
token=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("token", ""))' "$work/token.json")
headers=(--header 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.v2+json')
if [[ -n "$token" ]]; then
  headers+=(--header "Authorization: Bearer $token")
fi
manifest_status=$(curl --silent --show-error --proto '=https' --max-time 30 --retry 2 \
  --output /dev/null --write-out '%{http_code}' "${headers[@]}" \
  "https://ghcr.io/v2/${repository}/manifests/${manifest_ref}")
case "$manifest_status" in
  401|403)
    echo "anonymous_manifest_status=$manifest_status (denied) reference=$reference"
    ;;
  *)
    echo "::error::Anonymous manifest request for $reference returned HTTP $manifest_status; the package must stay private." >&2
    exit 1
    ;;
esac
