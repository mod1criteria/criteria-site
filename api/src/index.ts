import { serve } from '@hono/node-server'
import { Hono } from 'hono'
import { Firestore, FieldValue } from '@google-cloud/firestore'

const PORT = Number(process.env.PORT ?? 8080)

/**
 * Public repository the installers are published to. The product source lives
 * in a private repository; only its releases are mirrored here.
 */
const RELEASES_REPO = process.env.RELEASES_REPO ?? 'mod1criteria/Neuron-Release'
const GITHUB_TOKEN = process.env.GITHUB_TOKEN
const CACHE_TTL_MS = 5 * 60 * 1000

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

app.get('/api/health', (c) => c.json({ ok: true, service: 'criteria-api' }, 200, JSON_UTF8))

app.get('/api/releases/latest', async (c) => {
  const release = await cached('latest', () =>
    gh<GhRelease>(`/repos/${RELEASES_REPO}/releases/latest`),
  )
  return c.json(toRelease(release), 200, CACHED_JSON)
})

app.get('/api/releases', async (c) => {
  const releases = await cached('list', () =>
    gh<GhRelease[]>(`/repos/${RELEASES_REPO}/releases?per_page=20`),
  )
  const published = releases.filter((r) => !r.draft).map(toRelease)
  return c.json(published, 200, CACHED_JSON)
})

app.post('/api/downloads', async (c) => {
  const body = (await c.req.json().catch(() => ({}))) as Record<string, unknown>
  const version = String(body.version ?? 'unknown').slice(0, 64)
  const asset = String(body.asset ?? 'unknown').slice(0, 128)
  const versionId = encodeURIComponent(version)

  await Promise.all([
    db.doc('stats/downloads').set(
      { total: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp() },
      { merge: true },
    ),
    db.doc(`stats/downloads/versions/${versionId}`).set(
      { version, count: FieldValue.increment(1) },
      { merge: true },
    ),
    db.collection('downloadEvents').add({
      version,
      asset,
      at: FieldValue.serverTimestamp(),
      country: c.req.header('x-appengine-country') ?? null,
    }),
  ])

  return c.json({ ok: true }, 200, JSON_UTF8)
})

app.get('/api/downloads/stats', async (c) => {
  const [totals, versions] = await Promise.all([
    db.doc('stats/downloads').get(),
    db.collection('stats/downloads/versions').orderBy('count', 'desc').limit(20).get(),
  ])
  return c.json(
    {
      total: (totals.data()?.total as number | undefined) ?? 0,
      versions: versions.docs.map((d) => ({
        version: d.data().version as string,
        count: d.data().count as number,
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
  console.log(`criteria-api listening on :${info.port} (releases: ${RELEASES_REPO})`)
})
