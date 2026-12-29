#!/usr/bin/env bash
# Install the tools shared by every image.
set -euo pipefail

: "${PNPM_VERSION:?PNPM_VERSION must be set}"
export DEBIAN_FRONTEND=noninteractive

packages=(
  ca-certificates
  curl
  git
  iproute2       # ss
  jq
  openssh-client
  procps         # ps, pgrep
  unzip
  zstd           # faster actions/cache archives
)

apt-get update
apt-get install -y --no-install-recommends "${packages[@]}"
rm -rf /var/lib/apt/lists/*

# Installed through npm because Node.js 25+ no longer ships Corepack.
rm -f /usr/local/bin/pnpm /usr/local/bin/pnpx
# pnpm's install script swaps in the native binary; newer npm blocks it by default.
npm install -g --no-fund --no-audit --allow-scripts=pnpm "pnpm@${PNPM_VERSION}"
rm -rf /root/.npm /root/.cache /root/.local
pnpm --version
rm -rf /root/.cache /root/.local
