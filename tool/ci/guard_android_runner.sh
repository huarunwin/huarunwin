#!/bin/bash
# Install outside the checkout and runner directory on the dedicated runner.
# This hook is defense in depth. Only dispatch reviewed code to this Mac.
set -eu

deny() {
  echo '::error::This runner only accepts protected Android builds.' >&2
  exit 1
}

repo=huarunwin/huarunwin
[[ ${GITHUB_REPOSITORY:-} == "$repo" ]] || deny
[[ ${GITHUB_JOB:-} == android-core || ${GITHUB_JOB:-} == android ]] || deny
[[ ${GITHUB_EVENT_NAME:-} == push || ${GITHUB_EVENT_NAME:-} == workflow_dispatch ]] || deny
[[ ${GITHUB_REF_PROTECTED:-} == [Tt]rue ]] || deny
ref=${GITHUB_REF:-}
version='^refs/tags/v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ $ref == refs/heads/dev || $ref =~ $version ]] || deny
[[ ${GITHUB_WORKFLOW_REF:-} == "$repo/.github/workflows/release.yml@$ref" ]] || deny
[[ -n ${GITHUB_SHA:-} && ${GITHUB_WORKFLOW_SHA:-} == "$GITHUB_SHA" ]] || deny
