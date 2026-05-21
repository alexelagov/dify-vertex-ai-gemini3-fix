#!/usr/bin/env bash
# Build a patched Dify Vertex AI plugin .difypkg with Gemini 3.x function calling fix.
#
# Usage: ./build.sh
# Output: ./vertex_ai.difypkg

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="${SCRIPT_DIR}/.build"
PATCH_FILE="${SCRIPT_DIR}/gemini3-function-calling.patch"
UPSTREAM_REPO="https://github.com/langgenius/dify-official-plugins.git"

# Pin to the upstream commit the patch was generated against.
# Update this when refreshing the patch.
UPSTREAM_REF="main"

log() { printf "\033[1;34m[build]\033[0m %s\n" "$*"; }
die() { printf "\033[1;31m[build] error:\033[0m %s\n" "$*" >&2; exit 1; }

# --- prerequisites ---------------------------------------------------------

command -v git >/dev/null || die "git is required"
command -v curl >/dev/null || die "curl is required"

# uv (used by dify CLI to export requirements.txt)
if ! command -v uv >/dev/null; then
  log "uv not found, installing to \$HOME/.local/bin"
  curl -LsSf https://astral.sh/uv/install.sh | sh >/dev/null
  export PATH="$HOME/.local/bin:$PATH"
fi

# dify-plugin CLI
DIFY_BIN="${WORK_DIR}/dify-plugin"
if [[ ! -x "${DIFY_BIN}" ]]; then
  log "downloading dify-plugin CLI"
  mkdir -p "${WORK_DIR}"
  case "$(uname -s)-$(uname -m)" in
    Darwin-arm64)  ASSET="dify-plugin-darwin-arm64" ;;
    Darwin-x86_64) ASSET="dify-plugin-darwin-amd64" ;;
    Linux-x86_64)  ASSET="dify-plugin-linux-amd64" ;;
    Linux-aarch64) ASSET="dify-plugin-linux-arm64" ;;
    *) die "unsupported platform: $(uname -s)-$(uname -m)" ;;
  esac
  LATEST=$(curl -sL https://api.github.com/repos/langgenius/dify-plugin-daemon/releases/latest \
    | grep '"tag_name"' | head -1 | sed -E 's/.*"([^"]+)".*/\1/')
  curl -sL -o "${DIFY_BIN}" \
    "https://github.com/langgenius/dify-plugin-daemon/releases/download/${LATEST}/${ASSET}"
  chmod +x "${DIFY_BIN}"
fi

# --- fetch upstream --------------------------------------------------------

PLUGIN_SRC="${WORK_DIR}/dify-official-plugins"
if [[ ! -d "${PLUGIN_SRC}" ]]; then
  log "cloning upstream (${UPSTREAM_REF})"
  git clone --depth 1 --branch "${UPSTREAM_REF}" "${UPSTREAM_REPO}" "${PLUGIN_SRC}"
else
  log "upstream already cloned, pulling latest"
  git -C "${PLUGIN_SRC}" fetch --depth 1 origin "${UPSTREAM_REF}"
  git -C "${PLUGIN_SRC}" reset --hard "origin/${UPSTREAM_REF}"
fi

# --- apply patch -----------------------------------------------------------

log "applying patch"
git -C "${PLUGIN_SRC}" apply --check "${PATCH_FILE}" \
  || die "patch does not apply cleanly. Upstream may have changed — open an issue."
git -C "${PLUGIN_SRC}" apply "${PATCH_FILE}"

# --- package ---------------------------------------------------------------

log "packaging plugin"
cd "${SCRIPT_DIR}"
"${DIFY_BIN}" plugin package "${PLUGIN_SRC}/models/vertex_ai"

# --- checksum --------------------------------------------------------------

OUT="${SCRIPT_DIR}/vertex_ai.difypkg"
if command -v shasum >/dev/null; then
  SHA=$(shasum -a 256 "${OUT}" | awk '{print $1}')
elif command -v sha256sum >/dev/null; then
  SHA=$(sha256sum "${OUT}" | awk '{print $1}')
else
  SHA="(install shasum/sha256sum to compute)"
fi

log "done"
echo
echo "  output:   ${OUT}"
echo "  size:     $(wc -c < "${OUT}" | tr -d ' ') bytes"
echo "  sha256:   ${SHA}"
echo
echo "Install in Dify: Settings → Plugins → Install from local file"
