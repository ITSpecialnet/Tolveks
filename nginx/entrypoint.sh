#!/bin/sh
# =============================================================================
# Толвекс — nginx entrypoint.
# =============================================================================
# 1. Валидирует обязательные переменные окружения.
# 2. Рендерит /templates/default.conf.template -> /etc/nginx/conf.d/default.conf
#    через envsubst, подставляя только явно перечисленные переменные (чтобы
#    не сломать nginx-овские $host / $remote_addr и т.п.).
# 3. Запускает nginx в foreground.
#
# Контейнер слушает только HTTP на порту 80. TLS-терминацию делает внешний
# reverse-proxy перед нами (Caddy / nginx / CloudFlare / cloud LB).
# См. ../README.md, раздел «TLS / HTTPS».
# =============================================================================

set -eu

: "${API_DOMAIN_NAME:?API_DOMAIN_NAME is required}"
: "${ADMIN_DOMAIN_NAME:?ADMIN_DOMAIN_NAME is required}"
: "${NGINX_CLIENT_MAX_BODY_SIZE:=100M}"
: "${NGINX_PROXY_READ_TIMEOUT:=300s}"

echo "[nginx] API=$API_DOMAIN_NAME  ADMIN=$ADMIN_DOMAIN_NAME"
echo "[nginx] limits: client_max_body_size=$NGINX_CLIENT_MAX_BODY_SIZE  proxy_read_timeout=$NGINX_PROXY_READ_TIMEOUT"

export API_DOMAIN_NAME ADMIN_DOMAIN_NAME NGINX_CLIENT_MAX_BODY_SIZE NGINX_PROXY_READ_TIMEOUT
envsubst '$API_DOMAIN_NAME $ADMIN_DOMAIN_NAME $NGINX_CLIENT_MAX_BODY_SIZE $NGINX_PROXY_READ_TIMEOUT' \
    < /templates/default.conf.template \
    > /etc/nginx/conf.d/default.conf

exec nginx -g 'daemon off;'
