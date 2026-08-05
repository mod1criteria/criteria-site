/**
 * The product registry, and the outward-facing addresses derived from it.
 *
 * The list itself lives in `products.json` at the repository root because the
 * API reads the very same file. Duplicating it here would drift, and a drifted
 * list fails in the worst way — the site renders a product whose releases the
 * API refuses to serve.
 *
 * Installers are published to public release repositories while the product
 * source stays private, so the links below deliberately do not point at a
 * source repository.
 */
import registry from '../../products.json'
import type { Lang } from './i18n/ui'

export interface Product {
  /** URL segment (`/apps/<slug>`) and Firestore document id. Stable once shipped. */
  slug: string
  name: string
  /** Recorded for humans; never read by the site. */
  sourceRepo: string
  releasesRepo: string
  /** Matches the release asset to offer as the download. */
  installerPattern: string
  tagline: Record<Lang, string>
}

export const products: Product[] = registry.products

export const productSlugs: string[] = products.map((p) => p.slug)

/**
 * Product the bare `/api/releases*` routes fall back to. Those routes exist
 * only so pages cached before the multi-product rollout keep working.
 */
export const defaultProduct: Product = products[0]

export function getProduct(slug: string): Product {
  const product = products.find((p) => p.slug === slug)
  // Routes are generated from `productSlugs`, so an unknown slug means the
  // registry and the build fell out of step. Fail loudly rather than render
  // a broken page.
  if (!product) throw new Error(`Unknown product slug: ${slug}`)
  return product
}

export const releasesUrl = (product: Product): string =>
  `https://github.com/${product.releasesRepo}/releases`

export const latestReleaseUrl = (product: Product): string => `${releasesUrl(product)}/latest`
