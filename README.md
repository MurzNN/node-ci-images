# node-ci-images

Container images for Node.js CI jobs, with common CI tools, pnpm and Playwright browsers already installed. Each image carries only the browsers you choose, so a Chromium-only pipeline does not pull Firefox and WebKit or install system libraries on every run.

Images are published to `ghcr.io/murznn/node-ci-images` for `linux/amd64`.

## Usage

Pick the tag that matches your Node.js major version and the exact `@playwright/test` version in your lockfile:

```yaml
jobs:
  e2e:
    runs-on: ubuntu-latest
    container:
      image: ghcr.io/murznn/node-ci-images:24-pw1.66.1-chromium-headless
    steps:
      - uses: actions/checkout@v7
      - run: pnpm install --frozen-lockfile
      - run: pnpm exec playwright test
```

There is no `playwright install` step. Playwright finds the preinstalled browsers through `PLAYWRIGHT_BROWSERS_PATH`.

## Tags

| Tag                               | Contents                                           |
| --------------------------------- | -------------------------------------------------- |
| `<node>-base`                     | Node.js and CI tools, no browsers                  |
| `<node>-pw<playwright>-<variant>` | Node.js, CI tools and the browsers of that variant |
| `<tag>-<YYYYMMDD-HHMM>`           | One specific build (UTC). Never overwritten        |

Example: `ghcr.io/murznn/node-ci-images:24-pw1.61.1-chromium-headless`.

The short tags move on every rebuild and follow the latest patch release of their Node.js major. Pin a dated tag or a digest when you need a fixed build.

### Published versions

[`images.yaml`](images.yaml) is the source of truth. Currently:

- Node.js `24` and `26`
- Playwright `1.61.1` and `1.66.1`

| Variant             | Browsers                                                                                                |
| ------------------- | ------------------------------------------------------------------------------------------------------- |
| `chromium-headless` | Chromium headless shell only. The smallest option, and what Playwright uses by default in headless mode |
| `chromium`          | Full Chromium and the headless shell. Use it for `channel: 'chromium'`                                  |
| `firefox`           | Firefox                                                                                                 |

## What is inside

- Official `node:<version>-trixie-slim` (Debian 13), running as root
- pnpm 12
- `git`, `curl`, `ca-certificates`, `jq`, `procps`, `iproute2`, `openssh-client`, `unzip`, `zstd`
- `kubectl` and the [Kaniko](https://github.com/osscontainertools/kaniko) executor
- In browser variants: the Playwright browsers in `/ms-playwright`, with their system libraries and fonts

Browser variants set two environment variables:

- `PLAYWRIGHT_BROWSERS_PATH=/ms-playwright`
- `PLAYWRIGHT_VERSION`, the Playwright release the browsers were built for

The Playwright npm package itself is not included. Install it with your project dependencies.

### Building and deploying with Kaniko and kubectl

Every image includes `kubectl` on `PATH` and Kaniko at `/kaniko/executor`. Their versions are pinned in [`images.yaml`](images.yaml).

Kaniko unpacks the base image of your Dockerfile over the container's root filesystem. Point it at its own certificates and credentials, and call `kubectl` by its path under `/kaniko` afterwards, because Kaniko leaves that directory alone:

```bash
mkdir -p /kaniko/.docker
# Write registry credentials to /kaniko/.docker/config.json

DOCKER_CONFIG=/kaniko/.docker SSL_CERT_DIR=/kaniko/ssl/certs \
KANIKO_PRE_CLEANUP=false KANIKO_CLEANUP=false \
  /kaniko/executor --context="dir://$PWD" --dockerfile="$PWD/Dockerfile" \
  --destination=registry.example.com/app:latest

/kaniko/kubectl rollout restart deployment/app
```

Run Kaniko near the end of a job. Other tools in the container may stop working once it has replaced system libraries.

### Checking the Playwright version

A different Playwright release usually looks for a different browser build. This step turns that into a clear error:

```yaml
- name: Check Playwright version
  run: |
    installed="$(node -p "require('./node_modules/@playwright/test/package.json').version")"
    if [ "$installed" != "$PLAYWRIGHT_VERSION" ]; then
      echo "::error::Project uses Playwright $installed, image has $PLAYWRIGHT_VERSION"
      exit 1
    fi
```

## Adding a version or variant

Edit [`images.yaml`](images.yaml). Every combination of Node.js version, Playwright version and variant is published.

```yaml
variants:
  chromium-firefox: [chromium, firefox]
  webkit: [webkit]
```

Supported browsers are `chromium-headless-shell`, `chromium`, `firefox` and `webkit`. Removing an entry stops future builds of that image. Tags that were already published stay in the registry.

## Building locally

Requires Docker Buildx, Node.js and [yq](https://github.com/mikefarah/yq) v4.

```bash
node scripts/matrix.mjs list
node scripts/matrix.mjs bake --group 24-pw1.66.1 > docker-bake.json
docker buildx bake -f docker-bake.json --load

docker run --rm -v "$PWD/scripts/smoke-test.sh:/smoke-test.sh:ro" \
  node-ci-images:24-pw1.66.1-firefox bash /smoke-test.sh 24 1.66.1 firefox
```

## Publishing

[`.github/workflows/build.yml`](.github/workflows/build.yml) builds and publishes every image on pushes to `main`, on manual runs and weekly. Pull requests build a subset without publishing. An image is pushed only after [`scripts/smoke-test.sh`](scripts/smoke-test.sh) has checked its tools and launched each of its browsers.

## License

The files in this repository are under the [MIT license](LICENSE). The images also contain Node.js, Debian packages and browsers, which keep their own licenses.
