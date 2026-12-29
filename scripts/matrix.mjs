#!/usr/bin/env node
// Expands images.yaml into build groups and a Docker Bake definition.
//
//   matrix.mjs groups [--subset]          GitHub Actions matrix of build groups
//   matrix.mjs bake [options] > bake.json Docker Bake file
//   matrix.mjs list [options]             one "<tag> <node> <playwright|-> [browsers]" per line
//
// Options: --group <id>  --subset  --image <repo>  --stamp <suffix>  --source <url>  --revision <sha>
import { execFileSync } from 'node:child_process'
import { parseArgs } from 'node:util'

const SUPPORTED = ['chromium-headless-shell', 'chromium', 'firefox', 'webkit']

const { values: opts, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    config: { type: 'string', default: 'images.yaml' },
    group: { type: 'string' },
    subset: { type: 'boolean', default: false },
    image: { type: 'string', default: 'node-ci-images' },
    stamp: { type: 'string' },
    source: { type: 'string' },
    revision: { type: 'string' },
  },
})

function fail(message) {
  console.error(`${opts.config}: ${message}`)
  process.exit(1)
}

function loadConfig() {
  let json
  try {
    json = execFileSync('yq', ['-o=json', '.', opts.config], { encoding: 'utf8' })
  } catch (err) {
    fail(`cannot read config with mikefarah/yq: ${err.message}`)
  }
  return JSON.parse(json)
}

function list(value, key, pattern) {
  if (!Array.isArray(value) || value.length === 0) fail(`"${key}" must be a non-empty list`)
  const items = value.map((v) => {
    if (typeof v !== 'string' || !pattern.test(v))
      fail(`invalid ${key} entry ${JSON.stringify(v)} (quote versions)`)
    return v
  })
  if (new Set(items).size !== items.length) fail(`"${key}" has duplicates`)
  return items
}

function expand(config) {
  const debian = config.debian ?? 'trixie'
  const pnpm = String(config.pnpm ?? '12')
  const kubectl = config.kubectl ?? 'v1.37.0'
  const kaniko = config.kaniko ?? 'v1.28.5-slim'
  if (!/^v\d+\.\d+\.\d+$/.test(kubectl)) fail(`invalid kubectl version "${kubectl}"`)
  if (!/^v\d+\.\d+\.\d+(-[a-z0-9.-]+)?$/.test(kaniko)) fail(`invalid kaniko tag "${kaniko}"`)
  const nodes = list(config.node, 'node', /^\d+$/)
  const variants = Object.entries(config.variants ?? {}).map(([name, browsers]) => {
    if (!/^[a-z0-9][a-z0-9-]*$/.test(name) || name === 'base')
      fail(`invalid variant name "${name}"`)
    const items = list(browsers, `variants.${name}`, new RegExp(`^(${SUPPORTED.join('|')})$`))
    if (items.includes('chromium') && items.includes('chromium-headless-shell')) {
      fail(`variant "${name}": chromium already includes chromium-headless-shell`)
    }
    return { name, browsers: items }
  })
  const playwrights = variants.length
    ? list(config.playwright, 'playwright', /^\d+\.\d+\.\d+$/)
    : []

  const common = { debian, pnpm, kubectl, kaniko }
  const images = []
  for (const node of nodes) {
    // The base image rides along with the first Playwright group to share layers.
    images.push({
      ...common,
      node,
      playwright: '',
      variant: 'base',
      browsers: [],
      tag: `${node}-base`,
      group: playwrights.length ? `${node}-pw${playwrights[0]}` : node,
    })
    for (const playwright of playwrights) {
      for (const { name, browsers } of variants) {
        images.push({
          ...common,
          node,
          playwright,
          variant: name,
          browsers,
          tag: `${node}-pw${playwright}-${name}`,
          group: `${node}-pw${playwright}`,
        })
      }
    }
  }
  return { images, nodes, playwrights, variants }
}

// One image per Node version and per variant, rotating through the combinations.
function subset({ images, nodes, playwrights, variants }) {
  const picked = new Set()
  const pick = (node, playwright, variant) =>
    picked.add(
      images.find((i) => i.node === node && i.playwright === playwright && i.variant === variant),
    )
  pick(nodes[0], '', 'base')
  const count = variants.length ? Math.max(variants.length, nodes.length) : 0
  for (let i = 0; i < count; i++) {
    pick(
      nodes[i % nodes.length],
      playwrights[i % playwrights.length],
      variants[i % variants.length].name,
    )
  }
  if (!variants.length) for (const node of nodes) pick(node, '', 'base')
  return images.filter((i) => picked.has(i))
}

function bake(images) {
  const target = {}
  for (const img of images) {
    const deps = [
      ...new Set(img.browsers.map((b) => (b === 'chromium-headless-shell' ? 'chromium' : b))),
    ].sort()
    const args = {
      NODE_MAJOR: img.node,
      DEBIAN_RELEASE: img.debian,
      PNPM_VERSION: img.pnpm,
      KUBECTL_VERSION: img.kubectl,
      KANIKO_TAG: img.kaniko,
      IMAGE_STAGE: 'base',
    }
    const labels = {
      'org.opencontainers.image.title': `node-ci-images:${img.tag}`,
    }
    if (opts.source) labels['org.opencontainers.image.source'] = opts.source
    if (opts.revision) labels['org.opencontainers.image.revision'] = opts.revision
    if (img.playwright) {
      Object.assign(args, {
        IMAGE_STAGE: 'browsers',
        PLAYWRIGHT_VERSION: img.playwright,
        BROWSER_DEPS: deps.join(' '),
        BROWSERS: img.browsers.join(' '),
      })
      labels['io.github.node-ci-images.playwright'] = img.playwright
      labels['io.github.node-ci-images.browsers'] = img.browsers.join(',')
    }
    const tags = [`${opts.image}:${img.tag}`]
    if (opts.stamp) tags.push(`${opts.image}:${img.tag}-${opts.stamp}`)
    // Bake target names allow only [a-zA-Z0-9_-].
    target[`t-${img.tag.replaceAll('.', '_')}`] = {
      context: '.',
      dockerfile: 'Dockerfile',
      platforms: ['linux/amd64'],
      args,
      labels,
      tags,
    }
  }
  return { group: { default: { targets: Object.keys(target) } }, target }
}

const expanded = expand(loadConfig())
let images = opts.subset ? subset(expanded) : expanded.images
if (opts.group) images = images.filter((i) => i.group === opts.group)
if (!images.length) fail(`no images match group "${opts.group}"`)

switch (positionals[0]) {
  case 'groups':
    console.log(JSON.stringify([...new Set(images.map((i) => i.group))]))
    break
  case 'bake':
    console.log(JSON.stringify(bake(images), null, 2))
    break
  case 'list':
    for (const i of images)
      console.log([i.tag, i.node, i.playwright || '-', ...i.browsers].join(' '))
    break
  default:
    console.error('Usage: matrix.mjs groups|bake|list [options]')
    process.exit(2)
}
