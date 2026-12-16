#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
upstream="OpenMouse-Project/Desktop"
sources_file="$repo_root/sources.json"
udev_rule="$repo_root/udev/69-openmouse-desktop.rules"
udev_helper="$repo_root/udev/openmouse-desktop-is-mouse"

curl_args=(-fsSL)
if [ -n "${GH_TOKEN:-}" ]; then
  curl_args+=(-H "Authorization: Bearer ${GH_TOKEN}")
fi

current_version="$(jq -r '.version' "$sources_file")"
release_json="$(curl "${curl_args[@]}" "https://api.github.com/repos/${upstream}/releases/latest")"
tag="$(printf '%s' "$release_json" | jq -r '.tag_name')"

if [[ ! "$tag" =~ ^v.+ ]]; then
  echo "Unexpected release tag: $tag" >&2
  exit 1
fi

latest_version="${tag#v}"
if [ "$latest_version" = "$current_version" ]; then
  echo "Already up to date (${current_version})"
  exit 0
fi

sha_url="$(printf '%s' "$release_json" | jq -r '.assets[] | select(.name == "openmouse-desktop-linux-x86_64.tar.gz.sha256") | .browser_download_url')"
if [ -z "$sha_url" ]; then
  echo "Release ${tag} has no openmouse-desktop-linux-x86_64.tar.gz.sha256 asset" >&2
  exit 1
fi

hex_sha256="$(curl -fsSL "$sha_url" | awk 'NR==1 { print $1 }')"
if [[ ! "$hex_sha256" =~ ^[0-9a-fA-F]{64}$ ]]; then
  echo "Invalid SHA-256 from ${sha_url}: ${hex_sha256}" >&2
  exit 1
fi

sri_hash="$(nix hash convert --hash-algo sha256 --to sri "$hex_sha256")"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Sync udev rules and helper from the tagged upstream installer (unit-tested upstream to match hid_access.rs).
curl -fsSL "https://raw.githubusercontent.com/${upstream}/${tag}/install-linux.sh" | tr -d '\r' > "$tmp/install-linux.sh"

extract_heredoc() {
  local marker="$1"
  awk -v m="$marker" '
    $0 ~ ("<<'\''" m "'\''$") { in_block=1; next }
    $0 == m && in_block { in_block=0; exit }
    in_block { print }
  ' "$tmp/install-linux.sh"
}

extract_heredoc "OPENMOUSE_UDEV_RULE" > "$tmp/rules"
extract_heredoc "OPENMOUSE_UDEV_HELPER" > "$tmp/helper"

if ! grep -qF 'SUBSYSTEM=="hidraw"' "$tmp/rules" || ! grep -qF '@ACCESS@' "$tmp/rules"; then
  echo "Failed to extract valid udev rules from ${tag}/install-linux.sh" >&2
  exit 1
fi

if ! head -n 1 "$tmp/helper" | grep -q '^#!/bin/sh$'; then
  echo "Failed to extract valid udev helper from ${tag}/install-linux.sh" >&2
  exit 1
fi

jq -n --arg version "$latest_version" --arg hash "$sri_hash" \
  '{ version: $version, hash: $hash }' > "$tmp/sources.json"

install -m 0644 "$tmp/sources.json" "$sources_file"
install -m 0644 "$tmp/rules" "$udev_rule"
install -m 0755 "$tmp/helper" "$udev_helper"

echo "Updated OpenMouse Desktop: ${current_version} -> ${latest_version}"
