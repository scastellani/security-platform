#!/usr/bin/env bash
# Write the JSON plan of a Terraform root, offline: no AWS credentials, no API calls (#23, ADR 0012).
# A temporary provider override gives dummy credentials and skips every validation call; -refresh=false reads
# nothing. Works because our configs avoid data sources (inputs instead). M4 replaces this with a real plan (OIDC).
# Usage: bash scripts/plan-json.sh <root dir> <out.json>    (env: TF_IMAGE, TF_VAR_* for the root's inputs)
set -euo pipefail
dir=$1 out=$2
TF_IMAGE=${TF_IMAGE:-hashicorp/terraform@sha256:6d6999dfef9c3b8c2e2b34bd13cd8c5f856b17565933d505c62add4893891a0f}
override="$dir/zz_offline_plan_override.tf"
trap 'rm -f "$override" "$dir/tfplan"' EXIT
cat > "$override" <<'HCL'
provider "aws" {
  access_key                  = "offline-plan"
  secret_key                  = "offline-plan"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}
HCL
envs=(); while IFS= read -r v; do envs+=(-e "$v"); done < <(env | grep -o '^TF_VAR_[A-Za-z0-9_]*' || true)
lock=(); [ -f "$dir/.terraform.lock.hcl" ] && lock=(-lockfile=readonly)
tf() { MSYS_NO_PATHCONV=1 docker run --rm "${envs[@]}" -v "$PWD:/src" -w "/src/$dir" "$TF_IMAGE" "$@"; }
tf init -input=false -backend=false "${lock[@]}" >/dev/null
tf plan -input=false -refresh=false -lock=false -out=tfplan -no-color >/dev/null
tf show -json tfplan > "$out"
echo "plan JSON: $out ($(grep -o '"address"' "$out" | wc -l) addresses)" >&2
