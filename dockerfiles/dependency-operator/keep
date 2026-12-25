# Go compiles for another architecture by itself, so this stage runs on the machine that builds, never under emulation.
FROM --platform=$BUILDPLATFORM golang:1.26.12-alpine AS build
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download && go mod verify
COPY api ./api
COPY adapters ./adapters
COPY cmd ./cmd
COPY internal ./internal
COPY lib ./lib
ARG TARGETARCH
# KEEP_BUILD_CACHE=1 keeps the compiled packages on the disk of the builder. Never set it for an image that is published: other builds there can write this cache.
ARG KEEP_BUILD_CACHE
RUN --mount=type=cache,target=/go-build-cache GOCACHE=${KEEP_BUILD_CACHE:+/go-build-cache} CGO_ENABLED=0 GOOS=linux GOARCH=$TARGETARCH go build -trimpath -ldflags='-s -w' -o /out/manager ./cmd/manager

FROM gcr.io/distroless/static-debian12:nonroot AS runtime
COPY --from=build /out/manager /manager
USER 65532:65532
ENTRYPOINT ["/manager"]
