# Pinned base tag (never "latest"). The -slim variant keeps the image far below 60 MB.
FROM nginx:1.27-alpine-slim

ARG BUILD_SHA=dev
LABEL org.opencontainers.image.title="devops-intern-final" \
      org.opencontainers.image.revision="${BUILD_SHA}"

COPY nginx.conf /etc/nginx/nginx.conf
COPY index.html /usr/share/nginx/html/index.html

# Surface the build identifier in the page and in the X-Build-SHA response header.
RUN sed -i "s/__BUILD_SHA__/${BUILD_SHA}/g" /usr/share/nginx/html/index.html /etc/nginx/nginx.conf

# Run as the unprivileged "nginx" user that ships with the base image.
USER nginx

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1

CMD ["nginx", "-g", "daemon off;"]
