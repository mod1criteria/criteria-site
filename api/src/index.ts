import { readFileSync, existsSync } from 'node:fs'
import { serve } from '@hono/node-server'
import { Hono } from 'hono'
import { Firestore, FieldValue } from '@google-cloud/firestore'

const PORT = Number(process.env.PORT ?? 8080)
const GITHUB_TOKEN = process.env.GITHUB_TOKEN
const CACHE_TTL_MS = 5 * 60 * 1000

/**
 * Products are read from `products.json` at the repository root — the same file
 * the site builds from. Keeping a second copy here would drift, and a drifted
 * list breaks in the worst way: the site renders a product whose releases this
 * service refuses to serve.
 *
 * The two candidate paths are the two shapes this file runs in. In the
 * container `dist/index.js` sits one level below the registry; under `tsx`,
 * `src/index.ts` sits two levels below it.
 */
const REGISTRY_CANDIDATES = [
  new URL('../products.json', import.meta.url),
  new URL('../../products.json', import.meta.url),
]

type Product = {
  slug: string
  name: string
  sourceRepo: string
  releasesRepo: string
  installerPattern: string
}

function loadProducts(): Product[] {
  const found = REGISTRY_CANDIDATES.find((url) => existsSync(url))
  if (!found) throw new Error('products.json not found next to the service')
  const parsed = JSON.parse(readFileSync(found, 'utf8')) as { products?: Product[] }
  if (!parsed.products?.length) throw new Error('products.json lists no products')
  return parsed.products
}

const products = loadProducts()
const bySlug = new Map(products.map((p) => [p.slug, p]))

/**
 * Product the bare `/api/releases*` routes answer for. Those routes exist only
 * so pages cached before the multi-product rollout keep working; the edge holds
 * HTML for up to five minutes after a deploy.
 */
const defaultProduct = products[0]!

const db = new Firestore({ ignoreUndefinedProperties: true })
const app = new Hono()

/**
 * Hono omits the charset, and clients that do not assume UTF-8 for JSON then
 * decode Korean release notes as Latin-1. Stating it costs nothing.
 */
const JSON_UTF8 = { 'content-type': 'application/json; charset=utf-8' }
const CACHED_JSON = { ...JSON_UTF8, 'cache-control': 'public, max-age=300' }

type GhAsset = {
  name: string
  size: number
  browser_download_url: string
  download_count: number
}

type GhRelease = {
  tag_name: string
  name: string | null
  body: string | null
  html_url: string
  published_at: string
  prerelease: boolean
  draft: boolean
  assets: GhAsset[]
}

const cache = new Map<string, { at: number; value: unknown }>()

async function cached<T>(key: string, load: () => Promise<T>): Promise<T> {
  const hit = cache.get(key)
  if (hit && Date.now() - hit.at < CACHE_TTL_MS) return hit.value as T
  const value = await load()
  cache.set(key, { at: Date.now(), value })
  return value
}

async function gh<T>(path: string): Promise<T> {
  const res = await fetch(`https://api.github.com${path}`, {
    headers: {
      accept: 'application/vnd.github+json',
      'user-agent': 'criteria-site',
      ...(GITHUB_TOKEN ? { authorization: `Bearer ${GITHUB_TOKEN}` } : {}),
    },
  })
  if (!res.ok) throw new Error(`GitHub ${path} responded ${res.status}`)
  return (await res.json()) as T
}

function toRelease(r: GhRelease) {
  return {
    version: r.tag_name,
    title: r.name ?? r.tag_name,
    notes: r.body ?? '',
    url: r.html_url,
    publishedAt: r.published_at,
    prerelease: r.prerelease,
    assets: r.assets.map((a) => ({
      name: a.name,
      size: a.size,
      url: a.browser_download_url,
      downloads: a.download_count,
    })),
  }
}

async function latestOf(product: Product) {
  const release = await cached(`latest:${product.slug}`, () =>
    gh<GhRelease>(`/repos/${product.releasesRepo}/releases/latest`),
  )
  return toRelease(release)
}

async function listOf(product: Product) {
  const releases = await cached(`list:${product.slug}`, () =>
    gh<GhRelease[]>(`/repos/${product.releasesRepo}/releases?per_page=20`),
  )
  return releases.filter((r) => !r.draft).map(toRelease)
}

app.get('/api/health', (c) =>
  c.json({ ok: true, service: 'criteria-api', products: products.length }, 200, JSON_UTF8),
)

app.get('/api/products', (c) =>
  c.json(
    products.map((p) => ({ slug: p.slug, name: p.name, releasesRepo: p.releasesRepo })),
    200,
    CACHED_JSON,
  ),
)

// Legacy single-product routes, registered first so `latest` is never read as a
// product slug. Remove them once a release cycle has passed.
app.get('/api/releases/latest', async (c) => c.json(await latestOf(defaultProduct), 200, CACHED_JSON))
app.get('/api/releases', async (c) => c.json(await listOf(defaultProduct), 200, CACHED_JSON))

/**
 * Resolves `:product` against the registry. Without this allowlist the path
 * parameter would flow straight into the GitHub API URL and turn the service
 * into an open proxy for arbitrary repositories.
 */
function resolve(slug: string | undefined): Product | undefined {
  return slug ? bySlug.get(slug) : undefined
}

app.get('/api/releases/:product/latest', async (c) => {
  const product = resolve(c.req.param('product'))
  if (!product) return c.json({ error: 'unknown_product' }, 404, JSON_UTF8)
  return c.json(await latestOf(product), 200, CACHED_JSON)
})

app.get('/api/releases/:product', async (c) => {
  const product = resolve(c.req.param('product'))
  if (!product) return c.json({ error: 'unknown_product' }, 404, JSON_UTF8)
  return c.json(await listOf(product), 200, CACHED_JSON)
})

app.post('/api/downloads', async (c) => {
  const body = (await c.req.json().catch(() => ({}))) as Record<string, unknown>
  const product = resolve(String(body.product ?? '')) ?? defaultProduct
  const version = String(body.version ?? 'unknown').slice(0, 64)
  const asset = String(body.asset ?? 'unknown').slice(0, 128)
  const versionId = encodeURIComponent(version)
  const productDoc = db.doc(`stats/downloads/products/${product.slug}`)

  await Promise.all([
    // Site-wide total, kept so the existing counter does not reset.
    db.doc('stats/downloads').set(
      { total: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp() },
      { merge: true },
    ),
    productDoc.set(
      {
        product: product.slug,
        total: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    ),
    productDoc.collection('versions').doc(versionId).set(
      { version, count: FieldValue.increment(1) },
      { merge: true },
    ),
    db.collection('downloadEvents').add({
      product: product.slug,
      version,
      asset,
      at: FieldValue.serverTimestamp(),
      country: c.req.header('x-appengine-country') ?? null,
    }),
  ])

  return c.json({ ok: true }, 200, JSON_UTF8)
})

app.get('/api/downloads/stats', async (c) => {
  const slug = c.req.query('product')

  // Scoped to one product.
  if (slug) {
    const product = resolve(slug)
    if (!product) return c.json({ error: 'unknown_product' }, 404, JSON_UTF8)
    const productDoc = db.doc(`stats/downloads/products/${product.slug}`)
    const [totals, versions] = await Promise.all([
      productDoc.get(),
      productDoc.collection('versions').orderBy('count', 'desc').limit(20).get(),
    ])
    return c.json(
      {
        product: product.slug,
        total: (totals.data()?.total as number | undefined) ?? 0,
        versions: versions.docs.map((d) => ({
          version: d.data().version as string,
          count: d.data().count as number,
        })),
      },
      200,
      JSON_UTF8,
    )
  }

  // Site-wide: the overall total plus a per-product breakdown.
  const [totals, perProduct] = await Promise.all([
    db.doc('stats/downloads').get(),
    db.collection('stats/downloads/products').get(),
  ])
  return c.json(
    {
      total: (totals.data()?.total as number | undefined) ?? 0,
      products: perProduct.docs.map((d) => ({
        product: d.id,
        total: (d.data().total as number | undefined) ?? 0,
      })),
    },
    200,
    JSON_UTF8,
  )
})

app.onError((err, c) => {
  console.error(err)
  return c.json({ error: 'internal_error' }, 500, JSON_UTF8)
})

app.notFound((c) => c.json({ error: 'not_found' }, 404, JSON_UTF8))

serve({ fetch: app.fetch, port: PORT, hostname: '0.0.0.0' }, (info) => {
  console.log(
    `criteria-api listening on :${info.port} (products: ${products.map((p) => p.slug).join(', ')})`,
  )
})
