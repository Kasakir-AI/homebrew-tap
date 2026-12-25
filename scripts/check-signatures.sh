#!/bin/bash
# Every app in Casks/ must be signed with a Developer ID and notarized by Apple.
# Downloads each cask's disk image (Homebrew checks its sha256) and asks macOS. Installs nothing.
# Usage: scripts/check-signatures.sh [cask ...]
set -euo pipefail
cd "$(dirname "$0")/.."

casks=("$@")
if [[ "${#casks[@]}" -eq 0 ]]
then
  for file in Casks/*.rb
  do
    casks+=("$(basename "${file}" .rb)")
  done
fi

mount="$(mktemp -d)"
trap 'hdiutil detach -quiet "${mount}" 2>/dev/null || true; rmdir "${mount}" 2>/dev/null || true' EXIT

failed=0
for cask in "${casks[@]}"
do
  brew fetch --quiet --cask "kasakir-ai/tap/${cask}" >/dev/null
  image="$(brew --cache --cask "kasakir-ai/tap/${cask}")"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "${mount}" "${image}"
  apps=("${mount}"/*.app)
  if [[ ! -d "${apps[0]}" ]]
  then
    echo "FAIL ${cask}: no app in the disk image"
    failed=1
  fi
  for app in "${apps[@]}"
  do
    [[ -d "${app}" ]] || continue
    verdict="$(spctl --assess --type execute -vv "${app}" 2>&1 || true)"
    if ! codesign --verify --deep --strict "${app}"
    then
      echo "FAIL ${cask}: the signature is not valid"
      failed=1
    elif [[ "${verdict}" != *": accepted"* || "${verdict}" != *"source=Notarized Developer ID"* ]]
    then
      echo "FAIL ${cask}: not notarized (${verdict##*$'\n'})"
      failed=1
    else
      echo "ok   ${cask}: signed with Developer ID and notarized"
    fi
  done
  hdiutil detach -quiet "${mount}"
done
exit "${failed}"
