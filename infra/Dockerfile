# Go compiles for another architecture by itself, so this stage runs on the machine that builds, never under emulation.
FROM --platform=$BUILDPLATFORM golang:1.26.5-alpine AS build
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download && go mod verify
COPY adapters ./adapters
COPY cmd ./cmd
COPY lib ./lib
ARG TARGETARCH
# KEEP_BUILD_CACHE=1 keeps the compiled packages on the disk of the builder. Never set it for an image that is published: other builds there can write this cache.
ARG KEEP_BUILD_CACHE
RUN --mount=type=cache,target=/go-build-cache GOCACHE=${KEEP_BUILD_CACHE:+/go-build-cache} CGO_ENABLED=0 GOOS=linux GOARCH=$TARGETARCH go build -trimpath -ldflags='-s -w' -o /out/go-base ./cmd/go-base

FROM gcr.io/distroless/static-debian12:nonroot AS runtime
COPY --from=build /out/go-base /go-base
USER 65532:65532
ENTRYPOINT ["/go-base"]
CMD ["slug", "Diene Go Base"]
