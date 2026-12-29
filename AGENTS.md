# node-ci-images

Read `README.md` first.

- `images.yaml` lists what is published. `scripts/matrix.mjs` expands it into a Docker Bake file. Keep the version list in `README.md` in sync.
- `Dockerfile` has a `base` stage and a `browsers` stage. `IMAGE_STAGE` selects one. Do not set `PLAYWRIGHT_*` variables in `base`.
- Keep build args declared right before the `RUN` that uses them. An earlier declaration breaks layer sharing between variants.
- Do not name a build arg `NODE_VERSION`. The upstream Node image already exports it.
- Images run as root. Some consumers run Kaniko inside the job container on Kubernetes runners, where `--user` cannot be overridden.
- Install pnpm with npm. Node.js 25+ does not ship Corepack.
- Keep `kubectl` in `/kaniko/kubectl` with a symlink on `PATH`. Kaniko preserves `/kaniko` when it unpacks a base image, and consumers rely on that path after a build.
- Do not export `DOCKER_CONFIG` or `SSL_CERT_DIR` for the whole image. Consumers set them for the Kaniko call.
- Keep project-specific tools such as cloud CLIs out of the images.
- Check which Playwright versions consumers still use before removing one.
- The smoke test launches Chromium with `--ozone-platform=x11` and related flags because consumers use them.
- Never overwrite a dated tag.
