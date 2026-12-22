#!/usr/bin/env bash
# Encrypt harvested Apple inputs to ci/apple-linux/age-recipient.txt and push the ciphertext
# to a PRIVATE GHCR package. Never adds org.opencontainers.image.source so public repos
# never inherit public visibility onto the package.
set -euo pipefail
umask 077

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)
input=${1:?INPUT_DIR}
repository=${2:?GHCR_REPOSITORY}
tag=${3:-}
: "${GH_TOKEN:?GH_TOKEN with packages:write is required}"
[[ "$repository" =~ ^ghcr\.io/[a-z0-9._-]+/[a-z0-9._-]+$ ]]

recipient=$(tr -d '\r\n' < "$root/ci/apple-linux/age-recipient.txt")
[[ "$recipient" =~ ^age1[a-z0-9]+$ ]]

for file in xcode-sdk-input.tar.zst sdk.sha256 XcodeSystemResources.pkg package.sha256 manifest.json; do
  test -s "$input/$file"
done
(cd "$input" && shasum -a 256 -c sdk.sha256 package.sha256)

manifest_info=$(python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); print(m["sdk_sha256"], m["package_sha256"], m["xcode_version"], m["xcode_build"])' "$input/manifest.json")
read -r sdk_sha package_sha xcode_version xcode_build <<< "$manifest_info"

if [[ -z "$tag" ]]; then
  tag=$(printf 'xcode-%s-%s-v1' "$xcode_version" "$xcode_build" | tr '[:upper:]' '[:lower:]')
fi
[[ "$tag" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]]

assert_denied() { bash "$root/scripts/ci/apple-linux/assert-ghcr-anonymous-denied.sh" "$1"; }

work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/apple-inputs-publish.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
registry="$work/registry.json"
printf '%s' "$GH_TOKEN" | oras login --registry-config "$registry" --username "${GITHUB_ACTOR:-oauth2}" \
  --password-stdin ghcr.io >/dev/null

echo '== Before upload: verifying private visibility'
assert_denied "$repository:$tag"

printf 'ONVO Apple input store visibility probe %s\n' "${GITHUB_RUN_ID:-manual}" > "$work/probe.txt"
(cd "$work" && oras push --registry-config "$registry" --no-tty \
  --artifact-type application/vnd.onvo.apple-inputs.probe.v1 \
  "$repository:probe" probe.txt:text/plain >/dev/null)
assert_denied "$repository:probe"

(cd "$input" && zip -q -0 "$work/apple-inputs.zip" xcode-sdk-input.tar.zst sdk.sha256 XcodeSystemResources.pkg package.sha256 manifest.json)
age --encrypt --recipient "$recipient" --output "$work/apple-inputs.zip.age" "$work/apple-inputs.zip"
rm -f "$work/apple-inputs.zip"
ciphertext_sha256=$(shasum -a 256 "$work/apple-inputs.zip.age" | cut -d' ' -f1)

(cd "$work" && oras push --registry-config "$registry" --no-tty \
  --artifact-type application/vnd.onvo.apple-inputs.encrypted.v1 \
  "$repository:$tag" apple-inputs.zip.age:application/octet-stream >/dev/null)

digest=$(oras resolve --registry-config "$registry" "$repository:$tag")
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]

echo '== After upload: verifying private visibility'
assert_denied "$repository:$tag"
assert_denied "$repository@$digest"

lock="$work/inputs.lock"
cat > "$lock" <<EOF
# Encrypted private Apple input store (ciphertext only; decryptable with APPLE_INPUTS_AGE_IDENTITY).
APPLE_INPUTS_REF=$repository@$digest
APPLE_INPUTS_TAG=$tag
APPLE_INPUTS_CIPHERTEXT_SHA256=$ciphertext_sha256
APPLE_INPUTS_SDK_SHA256=$sdk_sha
APPLE_INPUTS_PACKAGE_SHA256=$package_sha
APPLE_INPUTS_XCODE_VERSION=$xcode_version
APPLE_INPUTS_XCODE_BUILD=$xcode_build
EOF
cat "$lock"
if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
  { echo '### Private Apple input store (`ci/apple-linux/inputs.lock`)'; echo '```'; cat "$lock"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
fi
