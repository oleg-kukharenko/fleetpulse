# The backend binaries (api, simulator) in one small image. Configuration is
# baked in (config/); the environment overlay and secrets come at run time.
ARG GO_IMAGE
ARG RUNTIME_IMAGE
FROM ${GO_IMAGE} AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY pkg ./pkg
COPY backend ./backend
ARG VERSION=dev
RUN CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o /out/api ./backend/cmd/api \
 && CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o /out/simulator ./backend/cmd/simulator

FROM ${RUNTIME_IMAGE}
RUN adduser -D -H -u 10001 fleetpulse
# volumes start from these dirs: the API writes uploaded driver photos
RUN mkdir -p /var/lib/fleetpulse/app /var/lib/fleetpulse/photos && chown -R fleetpulse /var/lib/fleetpulse
COPY --from=build /out/ /usr/local/bin/
# config/ and data/ side by side: simulator.yaml finds the routes as ../data
COPY config /srv/fleetpulse/config
COPY data /srv/fleetpulse/data
USER fleetpulse
ENTRYPOINT ["api", "--config-dir", "/srv/fleetpulse/config"]
