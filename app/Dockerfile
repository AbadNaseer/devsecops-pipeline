# syntax=docker/dockerfile:1.7

# Base images are pinned by tag here and updated by Dependabot. Dependabot is
# configured to open PRs with the resolved digest, at which point we switch each
# FROM to `image:tag@sha256:...` form. See .github/dependabot.yml.

# ---- builder: install deps, compile TypeScript --------------------------------
FROM node:20.15.1-bookworm-slim AS builder
WORKDIR /build

# Use BuildKit cache for npm store; fall back gracefully if not available.
COPY package.json package-lock.json* ./
RUN --mount=type=cache,target=/root/.npm \
    npm ci --ignore-scripts

COPY tsconfig.json ./
COPY src ./src
RUN npm run build \
 && npm prune --omit=dev --ignore-scripts

# ---- runtime: distroless, non-root, read-only-capable -------------------------
FROM gcr.io/distroless/nodejs20-debian12:nonroot AS runtime
WORKDIR /app

ENV NODE_ENV=production \
    PORT=3000

COPY --from=builder --chown=nonroot:nonroot /build/node_modules ./node_modules
COPY --from=builder --chown=nonroot:nonroot /build/dist ./dist
COPY --from=builder --chown=nonroot:nonroot /build/package.json ./package.json

USER nonroot
EXPOSE 3000

# distroless/nodejs has node as entrypoint; CMD is the script.
CMD ["dist/server.js"]
