# Bun compiles for another architecture by itself, so this stage runs on the machine that builds, never under emulation.
FROM --platform=$BUILDPLATFORM oven/bun:1.3.13 AS build
WORKDIR /app
COPY package.json bun.lock tsconfig.json ./
RUN bun install --frozen-lockfile
COPY bin ./bin
COPY src ./src
# The packages are those of the machine that builds. A native add-on (.node) among them would not fit the other architecture: stop then.
RUN bun build ./bin/bun-cli.ts --target bun --outdir /tmp/bundle && \
  { [ -z "$(find /tmp/bundle -name '*.node')" ] || { echo "❌ a native add-on is not the same for every architecture: take --platform out of this stage" >&2; exit 1; }; }
ARG TARGETARCH
# Pick the glibc target matching the image arch (baseline x64 for max CPU compatibility).
RUN target="$([ "${TARGETARCH}" = "arm64" ] && echo bun-linux-arm64 || echo bun-linux-x64-baseline)" && \
  bun build ./bin/bun-cli.ts --compile --target="${target}" --outfile /bun-cli

# cc-debian12 carries the libstdc++ the Bun binary links; :nonroot keeps the container unprivileged.
FROM gcr.io/distroless/cc-debian12:nonroot AS runtime
COPY --from=build /bun-cli /usr/bin/bun-cli
USER 65532:65532
ENTRYPOINT ["/usr/bin/bun-cli"]
