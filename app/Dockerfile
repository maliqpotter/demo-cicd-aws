# ---- Tahap build ----
FROM public.ecr.aws/docker/library/golang:1.24-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
ARG VERSION=dev
RUN CGO_ENABLED=0 go build -ldflags "-s -w -X main.version=${VERSION}" -o /out/app .

# ---- Tahap test: dipanggil dengan `docker build --target test` (lihat buildspec.yml) ----
FROM build AS test
RUN go test ./...

# ---- Tahap runtime: image kecil, tanpa shell, jalan sebagai non-root ----
FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /out/app /app
EXPOSE 8080
USER nonroot
ENTRYPOINT ["/app"]
