# The dashboard as a container (deploy/docker-compose.yml, profile web): the
# static build served by nginx, /api proxied to the API service.
ARG NODE_IMAGE
ARG WEB_IMAGE

FROM ${NODE_IMAGE} AS build
WORKDIR /src
COPY dashboard/package.json dashboard/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY dashboard/ ./
RUN npm run build

FROM ${WEB_IMAGE}
COPY deploy/web/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/build /usr/share/nginx/html
