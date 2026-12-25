# Admin console image (F081, D-068): builds apps/admin to static files, then serves them with nginx, which also
# forwards /api/ to course-service so the console calls it from its own origin (no CORS, no cookies).
# Build context: the repo root (infra/deploy/docker-compose.yml).
FROM node:24.24.0-alpine3.25 AS build
WORKDIR /repo/apps/admin
COPY apps/admin/package.json apps/admin/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY apps/admin ./
COPY packages/api-contract /repo/packages/api-contract
# The generated API types must match the committed contract; then the static build.
RUN npm run api:check && npm run build

FROM nginx:1.30.9-alpine
COPY infra/deploy/admin-nginx.conf /etc/nginx/conf.d/default.conf
COPY infra/deploy/admin-headers.conf /etc/nginx/snippets/admin-headers.conf
COPY --from=build /repo/apps/admin/dist /usr/share/nginx/html
EXPOSE 80
