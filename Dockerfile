FROM alpine:3.20 AS build

ARG HUGO_VERSION=0.173.2
RUN apk add --no-cache curl libc6-compat libstdc++ libgcc && \
    curl -fsSL "https://github.com/gohugoio/hugo/releases/download/v${HUGO_VERSION}/hugo_extended_${HUGO_VERSION}_Linux-64bit.tar.gz" \
      | tar -xz -C /usr/local/bin hugo
WORKDIR /src
COPY . .
RUN hugo --minify --destination /public

FROM nginx:1.25-alpine

RUN apk update && \
    apk upgrade && \
    apk add --no-cache \
        dumb-init \
        curl && \
    rm -rf /var/cache/apk/*

RUN deluser --remove-home nginx || true && \
    addgroup -g 1000 nginx && \
    adduser -u 1000 -G nginx -s /bin/sh -D nginx

RUN mkdir -p /var/cache/nginx/client_temp /var/cache/nginx/proxy_temp /var/cache/nginx/fastcgi_temp /var/cache/nginx/uwsgi_temp /var/cache/nginx/scgi_temp && \
    chown -R nginx:nginx /var/cache/nginx && \
    chmod -R 755 /var/cache/nginx

# Update nginx.conf to use /tmp for PID file (non-root compatible)
RUN sed -i 's|pid\s*/var/run/nginx.pid;|pid /tmp/nginx.pid;|g' /etc/nginx/nginx.conf

RUN rm /etc/nginx/conf.d/default.conf
COPY --chown=nginx:nginx nginx-http.conf /etc/nginx/conf.d/01-http.conf
COPY --chown=nginx:nginx nginx-security.conf /etc/nginx/conf.d/02-security.conf
COPY --chown=nginx:nginx nginx.conf /etc/nginx/conf.d/03-default.conf


COPY --from=build --chown=nginx:nginx /public/ /usr/share/nginx/html/


RUN find /usr/share/nginx/html -type d -exec chmod 755 {} \; && \
    find /usr/share/nginx/html -type f -exec chmod 644 {} \;


HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

USER nginx

ENTRYPOINT ["/usr/bin/dumb-init", "--"]
EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"] 