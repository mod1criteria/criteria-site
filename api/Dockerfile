# The build context is the repository root, not `api/`, because the service
# reads `products.json` from the root — the same registry the site builds from.
# Build with: docker build -f api/Dockerfile -t <image> .

# --- build ---------------------------------------------------------------
FROM node:24-alpine AS build
WORKDIR /app
COPY api/package.json api/package-lock.json ./
RUN npm ci
COPY api/tsconfig.json ./
COPY api/src ./src
RUN npm run build

# --- production dependencies ---------------------------------------------
FROM node:24-alpine AS deps
WORKDIR /app
COPY api/package.json api/package-lock.json ./
RUN npm ci --omit=dev

# --- runtime -------------------------------------------------------------
FROM node:24-alpine
ENV NODE_ENV=production
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY api/package.json ./
# Lands at /app/products.json, one level above dist/index.js — which is the
# first path the service looks in.
COPY products.json ./
USER node
EXPOSE 8080
CMD ["node", "dist/index.js"]
