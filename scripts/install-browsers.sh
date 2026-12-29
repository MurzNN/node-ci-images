#!/usr/bin/env bash
# Usage: install-browsers.sh deps|install
#   deps     install OS libraries for the families in BROWSER_DEPS
#   install  download the browsers listed in BROWSERS
set -euo pipefail

: "${PLAYWRIGHT_VERSION:?PLAYWRIGHT_VERSION must be set}"
: "${PLAYWRIGHT_BROWSERS_PATH:?PLAYWRIGHT_BROWSERS_PATH must be set}"
export DEBIAN_FRONTEND=noninteractive
export PLAYWRIGHT_SKIP_BROWSER_GC=1

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

npm install --prefix "$work" --no-fund --no-audit --cache "$work/.npm" \
  "playwright-core@${PLAYWRIGHT_VERSION}"
playwright() { node "$work/node_modules/playwright-core/cli.js" "$@"; }

case "${1:-}" in
  deps)
    read -r -a targets <<< "${BROWSER_DEPS:?BROWSER_DEPS must be set}"
    playwright install-deps "${targets[@]}"
    ;;
  install)
    read -r -a targets <<< "${BROWSERS:?BROWSERS must be set}"
    playwright install "${targets[@]}"
    # The temporary installer is gone, so its client link is useless.
    rm -rf "${PLAYWRIGHT_BROWSERS_PATH}/.links"
    chmod -R a+rX "${PLAYWRIGHT_BROWSERS_PATH}"
    ;;
  *)
    echo "Usage: $0 deps|install" >&2
    exit 2
    ;;
esac

rm -rf /var/lib/apt/lists/* /root/.npm /root/.cache
