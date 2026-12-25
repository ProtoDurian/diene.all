# ### bun-base-dockerfile
# #### source: bun-base
# The bundle is plain JavaScript, the same for every architecture: it is made once, on the machine that builds.
FROM --platform=$BUILDPLATFORM oven/bun:1.3.13-alpine AS build
WORKDIR /app
COPY package.json bun.lock ./
RUN bun install --frozen-lockfile
COPY tsconfig.json ./
COPY src ./src
RUN bun build ./src/index.ts --outdir ./dist --target bun && \
  { [ -z "$(find ./dist -name '*.node')" ] || { echo "❌ a native add-on is not the same for every architecture: take --platform out of this stage" >&2; exit 1; }; }

FROM oven/bun:1.3.13-alpine AS runtime
WORKDIR /app
RUN apk add --no-cache minio-client=0.20250521.015954-r5 && ln -s /usr/bin/mcli /usr/local/bin/mc
COPY --from=build /app/dist ./dist
COPY config ./config
COPY migrations ./migrations
COPY seed ./seed
RUN mkdir -p ./dist/run && chown bun:bun ./dist/run
ENV BUN_CONSUMER_ROOT=/app
USER bun
ENTRYPOINT ["bun", "dist/index.js"]
CMD ["worker"]
