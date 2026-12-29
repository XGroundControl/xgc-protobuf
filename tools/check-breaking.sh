#!/usr/bin/env bash

set -euo pipefail

against_ref="${1:-}"
if [[ -z "${against_ref}" ]]; then
  echo "usage: $0 <git-ref>" >&2
  exit 2
fi

product_version() {
  awk -F': *' '/^version:[[:space:]]*/ {print $2; exit}'
}

protocol_epoch() {
  local version="$1"
  local major minor
  version="${version%%~*}"
  version="${version%%-*}"
  IFS=. read -r major minor _ <<<"${version}"
  if [[ ! "${major}" =~ ^[0-9]+$ || ! "${minor}" =~ ^[0-9]+$ ]]; then
    echo "invalid protocol product version: $1" >&2
    exit 2
  fi
  if [[ "${major}" == "0" ]]; then
    printf '0.%s\n' "${minor}"
  else
    printf '%s\n' "${major}"
  fi
}

metadata=.xgc2/product.yml
if [[ -f .xgc2/release.yml ]]; then
  [[ ! -e "$metadata" ]] || { echo "ambiguous descriptor" >&2; exit 1; }
  metadata=.xgc2/release.yml
fi
baseline="$(git rev-parse --verify --end-of-options "${against_ref}^{commit}")"
current_version="$(product_version < "$metadata")"
base_version="$(git show "${baseline}:$metadata" | product_version)"
current_epoch="$(protocol_epoch "${current_version}")"
base_epoch="$(protocol_epoch "${base_version}")"

if [[ "${current_epoch}" != "${base_epoch}" ]]; then
  echo "Protocol epoch changed ${base_epoch} -> ${current_epoch}; intentional breaking check reset."
  exit 0
fi

# Compare the immutable schema and its Buf policy from the same commit.
# A directory input does not require a second Git transport or clone.
snapshot="$(mktemp -d)"
trap 'rm -rf -- "$snapshot"' EXIT
git archive --format=tar "$baseline" -- buf.yaml proto | tar --no-same-owner -xf - -C "$snapshot"
[[ -s "$snapshot/buf.yaml" && -d "$snapshot/proto" ]] || {
  echo "The baseline has no schema or Buf configuration." >&2
  exit 1
}
buf breaking --against "$snapshot"
