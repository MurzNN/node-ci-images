#!/usr/bin/env bash
# Run inside a built image.
# Usage: smoke-test.sh <node-major> [playwright-version] [browser...]
set -euo pipefail

node_major="${1:?Usage: smoke-test.sh <node-major> [playwright-version] [browser...]}"
playwright_version="${2:-}"
shift $(( $# > 1 ? 2 : 1 ))

fail() { echo "FAIL: $*" >&2; exit 1; }

for tool in node npm pnpm git curl jq ps pgrep ss ssh unzip zstd tar gzip; do
  command -v "$tool" >/dev/null || fail "$tool is not installed"
done
[ -s /etc/ssl/certs/ca-certificates.crt ] || fail "CA certificates are missing"

actual_node="$(node --version)"
[[ "$actual_node" == "v${node_major}."* ]] || fail "expected Node.js ${node_major}, got ${actual_node}"
echo "Node.js ${actual_node}, pnpm $(pnpm --version)"

[ -x /kaniko/executor ] || fail "Kaniko executor is missing"
[ -s /kaniko/ssl/certs/ca-certificates.crt ] || fail "Kaniko CA certificates are missing"
[ -x /kaniko/kubectl ] || fail "kubectl is missing from /kaniko"
/kaniko/executor version
kubectl version --client

if [ -z "$playwright_version" ]; then
  [ -z "${PLAYWRIGHT_BROWSERS_PATH:-}" ] || fail "base image sets PLAYWRIGHT_BROWSERS_PATH"
  echo "OK"
  exit 0
fi

[ "${PLAYWRIGHT_VERSION:-}" = "$playwright_version" ] ||
  fail "PLAYWRIGHT_VERSION is '${PLAYWRIGHT_VERSION:-}', expected ${playwright_version}"
[ "$#" -gt 0 ] || fail "no browsers given"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
npm install --prefix "$work" --no-fund --no-audit --loglevel=error "playwright-core@${playwright_version}"

node - "$@" <<'EOF'
const fs = require('node:fs')
const playwright = require(require('node:path').join(process.cwd(), 'node_modules/playwright-core'))

const chromiumArgs = [
  '--no-sandbox',
  '--disable-gpu',
  '--disable-dev-shm-usage',
  '--ozone-platform=x11',
  '--disable-gpu-compositing',
]
const launches = {
  'chromium-headless-shell': [['chromium', { args: chromiumArgs }]],
  chromium: [
    ['chromium', { args: chromiumArgs }],
    ['chromium', { args: chromiumArgs, channel: 'chromium' }],
  ],
  firefox: [['firefox', {}]],
  webkit: [['webkit', {}]],
}

const browsers = process.argv.slice(2)
const installed = fs.readdirSync(process.env.PLAYWRIGHT_BROWSERS_PATH)
if (!browsers.includes('chromium') && installed.some((d) => /^chromium-\d/.test(d))) {
  throw new Error('full Chromium is installed but was not requested')
}

;(async () => {
  for (const name of browsers) {
    if (!launches[name]) throw new Error(`unknown browser ${name}`)
    for (const [type, options] of launches[name]) {
      const browser = await playwright[type].launch({ headless: true, timeout: 60000, ...options })
      const page = await browser.newPage()
      await page.setContent('<h1>ci</h1><p>Привет Բարեւ</p>')
      const text = await page.textContent('h1')
      if (text !== 'ci') throw new Error(`${name}: unexpected page content`)
      await page.screenshot()
      console.log(`${name}${options.channel ? ` (channel ${options.channel})` : ''}: ${browser.version()}`)
      await browser.close()
    }
  }
})().catch((err) => {
  console.error(err)
  process.exit(1)
})
EOF

echo "OK"
