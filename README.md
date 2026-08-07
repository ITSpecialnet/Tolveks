# Толвекс: Руководство по развёртыванию

Данный репозиторий содержит готовую конфигурацию docker-compose для развёртывания Толвекс (API + веб-админка + PostgreSQL +
nginx-прокси) из образов, опубликованных в `registry.itspecial-tech.ru`.

Образы публичные на чтение — авторизация для запуска не нужна.

> **TLS/HTTPS не предусмотрен в базовой конфигурации.** Встроенный nginx обслуживает только HTTP на
> порту 80. Для производственного развёртывания необходимо установить перед ним внешний reverse-proxy
> с TLS-терминацией. Подробнее — в разделе «[TLS / HTTPS](#tls--https)».

## Предварительные требования

1. Docker Engine 24+ и Docker Compose v2.
2. Файл лицензии `license.lic` — необходимо запросить у менеджера или через форму на сайте https://itspecial.net/.
3. **Два домена** (или поддомена) — отдельно для API и отдельно для веб-админки,
   DNS-записи которых указывают на этот сервер. Например: `api.tolvex.example.com`
   и `admin.tolvex.example.com`. Открыт наружу порт **80** (если хотите HTTPS —
   плюс ещё один порт для внешнего TLS-прокси, обычно 443).
   Для локальной проверки можно оставить значения по умолчанию
   (`api.localhost` / `admin.localhost`).
4. Если планируете выставлять сервис в интернет — внешний reverse-proxy
   с TLS (Caddy / nginx / CloudFlare / cloud LB). См. раздел «TLS / HTTPS».
5. Образы собираются только под `linux/amd64`. На Apple Silicon (M1/M2/M3)
   Docker Desktop запустит их через эмуляцию — работает, но медленнее;
   нативных `arm64`-образов пока нет.

## Запуск

```bash
# 1. Клонировать репозиторий
git clone <repo-url> tolvex && cd tolvex

# 2. Создать каталоги для лицензии и медиа-файлов
mkdir -p license data/api

# 3. Положить файл лицензии
cp /path/to/license.lic ./license/license.lic

# 4. Открыть .env и заполнить пустые поля (см. ниже)
nano .env

# 5. Поднять
docker compose up -d
```

После успешной инициализации сервисов будут доступны (по HTTP):

- Веб-админка — `http://<ADMIN_DOMAIN_NAME>/`
- API — `http://<API_DOMAIN_NAME>/`
- Health-check — `http://<API_DOMAIN_NAME>/health`
- PostgreSQL и контейнеры API/Admin наружу не пробрасываются — только nginx.

Проверить статус: `docker compose ps`. Логи: `docker compose logs -f tolvex.server.api`.

## Обязательные параметры конфигурации (.env)

Минимальный набор полей, которые **должны** быть заполнены до первого запуска:

| Переменная | Что это | Как получить |
|---|---|---|
| `API_DOMAIN_NAME`            | Доменное имя для API                       | Например `api.tolvex.example.com`. DNS A/AAAA → этот сервер. |
| `ADMIN_DOMAIN_NAME`          | Доменное имя для веб-админки               | Например `admin.tolvex.example.com`. DNS A/AAAA → этот сервер. |
| `POSTGRES_PASSWORD`          | Пароль для встроенного PostgreSQL          | Случайная строка (рекомендуется не менее 32 символов) |
| `AuthConfig__SigningKey`     | Секрет для подписи JWT                     | `openssl rand -base64 48` |
| `SeedConfig__SuperEmail`     | Email Super-админа (создаётся на первом старте) | Например `admin@yourcompany.com` |
| `SeedConfig__SuperPassword`  | Пароль Super-админа на первом старте       | `openssl rand -base64 24` (не менее 12 символов: смешанный регистр, цифры, специальные символы) |

Полный список переменных с описаниями — внутри `.env`. Файл лицензии
`./license/license.lic` — единственный внешний ресурс, требующий отдельного получения;
запросите его у менеджера или через форму на сайте https://itspecial.net/.

> Параметры лицензирования (URL CLM-сервера, public RSA-ключ, `product_id`,
> API-ключ) **зашиты в Release-сборку** и не настраиваются через `.env` —
> это умышленно, чтобы исключить подмену через редактирование конфига
> в задеплоенном контейнере.

## Учётная запись Super-админа

На самом первом старте, когда таблица пользователей пуста, API создаёт
единственного пользователя с ролью `super` — это единственный способ войти
в систему первый раз. Логин и пароль берутся из `.env`:

- `SeedConfig__SuperEmail` — будет логином.
- `SeedConfig__SuperPassword` — будет паролем.

Дальше пароль меняется обычным способом — через веб-админку или API.
**Изменение `SeedConfig__SuperPassword` в `.env` задним числом ничего не
перепишет** — сидинг отрабатывает только когда в БД ещё нет ни одного пользователя.

Если оба поля оставить пустыми — контейнер API упадёт на старте с понятной
ошибкой `SeedConfig:SuperPassword is required`. Это сделано намеренно, чтобы
у разных клиентов не оказалось одинаковых дефолтных учёток.

> Если случайно потеряли пароль Super-админа, а в системе других админов нет:
> остановите compose, удалите volume `tolvex_postgres-data` (вместе с данными!)
> и поднимитесь заново — API пересоздаст Super-админа с новыми creds.
> Если данные терять нельзя — обратитесь к менеджеру или через форму на сайте https://itspecial.net/;
> пароль может быть сброшен вручную через SQL.

## TLS / HTTPS

В этом docker-compose **TLS не настраивается**. Встроенный nginx слушает
только HTTP на порту 80 и не знает ничего про сертификаты.

Если сервис доступен из интернета — TLS необходимо настроить самостоятельно
одним из приведённых ниже способов.

### Вариант 1. Caddy (рекомендуется для простого деплоя)

[Caddy](https://caddyserver.com/) сам получает Let's Encrypt сертификаты
и автоматически их обновляет. Минимальный `Caddyfile`:

```caddy
api.tolvex.example.com {
    reverse_proxy 127.0.0.1:80
}

admin.tolvex.example.com {
    reverse_proxy 127.0.0.1:80
}
```

DNS обоих доменов должен указывать на этот сервер, порты **80 и 443**
открыты наружу. Caddy выполнит ACME-challenge на :80 и будет терминировать
TLS на :443. Запросы к встроенному nginx Caddy направляет по HTTP на 127.0.0.1:80.

Caddy по умолчанию корректно проставляет `X-Forwarded-Proto: https` и
`X-Forwarded-Host`, встроенный nginx пробрасывает их дальше в API — медиа-ссылки
и редиректы будут со схемой `https://`.

### Вариант 2. Существующий nginx на хосте

При наличии системного nginx и менеджера сертификатов (certbot и др.)
трафик необходимо проксировать в контейнер. Пример конфигурации:

```nginx
server {
    listen 443 ssl http2;
    server_name api.tolvex.example.com admin.tolvex.example.com;

    ssl_certificate     /etc/letsencrypt/live/tolvex.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/tolvex.example.com/privkey.pem;

    client_max_body_size 100M;

    location / {
        proxy_pass http://127.0.0.1:80;
        proxy_http_version 1.1;

        proxy_set_header Host              $host;
        proxy_set_header X-Real-IP         $remote_addr;
        proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host  $host;

        proxy_set_header Upgrade    $http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}

# 80 → 301 на 443
server {
    listen 80;
    server_name api.tolvex.example.com admin.tolvex.example.com;
    return 301 https://$host$request_uri;
}
```

Чтобы наш контейнер не конфликтовал с системным nginx за порт 80 — поменяйте
в `docker-compose.yml` у сервиса `nginx` маппинг на `127.0.0.1:8080:80`, а в
`proxy_pass` системного nginx укажите `http://127.0.0.1:8080`.

### Вариант 3. CloudFlare / облачный балансировщик

Если перед сервером стоит CloudFlare (или ALB / Yandex Cloud LB / VK Cloud LB
и т.п.), включите у них TLS-терминацию и настройте upstream/origin на
**HTTP-порт 80** этого сервера. Тогда внешний клиент ходит по HTTPS, провайдер
терминирует TLS, к нам приходит plain HTTP с правильно проставленным
`X-Forwarded-Proto: https`.

Пример Caddyfile (если перед Caddy стоит CloudFlare):

```caddy
api.tolvex.example.com {
    reverse_proxy 127.0.0.1:80
}
```

Важно: если ваш фронтовый прокси сам не терминирует TLS, а форвардит трафик
«как есть» на 443 нашего контейнера, **получите ошибку 400 Bad Request — The
plain HTTP request was sent to HTTPS port**. Решается: либо настройте на
фронтовом прокси TLS-терминацию и переключите upstream на порт 80, либо
проксируйте на 80 без TLS изначально.

### Если нужен HTTP без TLS (доверенный LAN / dev)

Никаких дополнительных действий не требуется — выполните `docker compose up -d` в стандартном режиме.
Сервис будет доступен по `http://<API_DOMAIN_NAME>/` и
`http://<ADMIN_DOMAIN_NAME>/`. Допускается использование **только** во внутренней
доверенной сети — пароли и токены передаются в открытом виде.

## Маршрутизация (nginx)

nginx определяет, в какой контейнер слать запрос, по `Host`-заголовку:

- `Host: <API_DOMAIN_NAME>` → `tolvex.server.api:3000`
- `Host: <ADMIN_DOMAIN_NAME>` → `tolvex.web.admin:8080`

Конфигурационный шаблон расположен в `nginx/templates/default.conf.template`. При запуске
`nginx/entrypoint.sh` подставляет домены и лимиты через envsubst и записывает
результат в `/etc/nginx/conf.d/default.conf`.

Включены: gzip-сжатие, `server_tokens off`, security headers
(`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`,
`Permissions-Policy`), отключение `proxy_request_buffering` на `/api/media/*`
(стриминг больших аплоадов), сохранение `X-Forwarded-Proto` от фронтового
прокси (если он есть) — чтобы API строил https:// ссылки даже когда внутрь
к нам приходит HTTP.

### Лимиты на запросы

В `.env` задаются:

- `NGINX_CLIENT_MAX_BODY_SIZE=100M` — максимальный размер загружаемого файла.
- `NGINX_PROXY_READ_TIMEOUT=300s` — таймаут долгих ответов (отчёты, импорты).

Значения подходят для большинства сценариев. При необходимости увеличьте их,
если возникают ошибки при загрузке больших файлов или обработке длительных запросов.

## Хранилище медиа-файлов

По умолчанию используется **Local Storage** — фотографии оборудования, отчёты
и прочие файлы сохраняются на диск рядом с compose, в каталоге `./data/api/Content/`.
Этот каталог бинд-маунтится в контейнер API. Преимущества:

- ничего внешнего поднимать не нужно;
- бэкап — обычное копирование каталога `./data/`;
- ничего никуда не уходит из вашего периметра.

`LocalMediaStorageConfig__PublicBaseUrl` обычно можно оставить пустым: API
сам построит URL из заголовков `X-Forwarded-Proto`/`X-Forwarded-Host`, которые
проставляет встроенный nginx (получится `https://<API_DOMAIN_NAME>/api/media/...`,
если перед нами стоит TLS-прокси).

### Альтернатива: S3 / MinIO

При наличии S3-совместимого хранилища (AWS S3, MinIO, Yandex Object Storage,
Selectel и др.) его можно использовать вместо local storage.
В `.env` раскомментируйте секцию `S3MediaStorageConfig__*` и заполните значения.
Если API видит секцию `S3MediaStorageConfig__*` — он переключается на S3-режим
и игнорирует local storage.

## Структура каталога

```
.
├── docker-compose.yml                — описание сервисов
├── .env                              — конфигурация (правит клиент)
├── license/
│   └── license.lic                   — файл лицензии (кладёте сами)
├── postgres/
│   └── init-databases.sql            — создание main/internal/jobs при первом старте
├── nginx/
│   ├── entrypoint.sh                 — рендерит конфиг из шаблона
│   └── templates/
│       └── default.conf.template     — единственный шаблон (HTTP only)
├── data/
│   ├── api/Content/                  — медиа-файлы (создаётся API на лету)
│   └── licensing/                    — офлайн-кэш последней успешной проверки лицензии
└── README.md
```

`./data/licensing/` можно удалить в любой момент — это только офлайн-фолбэк
на случай недоступности CLM-сервера, он восстановится сам при следующей
успешной онлайн-проверке.

Persistent-данные хранятся в docker volumes (`docker volume ls`):

- `tolvex_postgres-data` — БД PostgreSQL;
- `tolvex_admin-data` — данные веб-админки;
- `tolvex_admin-dpkeys` — Data Protection keys (auth cookies / JWT-encryption).
  **Не потеряйте** — иначе все existing сессии пользователей инвалидируются.

Медиа-файлы лежат прямо на хосте в `./data/api/Content/`.

## Бэкап

Минимальный бэкап перед обновлением — три volume + каталог медиа:

```bash
mkdir -p backup

# 1. PostgreSQL (логический дамп — переносим на любую версию)
docker compose exec -T postgres pg_dumpall -U "${POSTGRES_USER:-tolvex}" \
    > backup/postgres-$(date +%F).sql

# 2. Data Protection keys админки
docker run --rm -v tolvex_admin-dpkeys:/data -v "$(pwd)/backup":/backup alpine \
    tar czf /backup/admin-dpkeys-$(date +%F).tgz -C /data .

# 3. Данные админки
docker run --rm -v tolvex_admin-data:/data -v "$(pwd)/backup":/backup alpine \
    tar czf /backup/admin-data-$(date +%F).tgz -C /data .

# 4. Медиа-файлы (если LocalStorage)
tar czf backup/media-$(date +%F).tgz -C data/api Content
```

Восстановление PostgreSQL:

```bash
cat backup/postgres-YYYY-MM-DD.sql | \
    docker compose exec -T postgres psql -U "${POSTGRES_USER:-tolvex}"
```

## Доступ к БД с хоста

Порт 5432 наружу не пробрасывается. Для разовых запросов / бэкапа:

```bash
docker compose exec postgres psql -U "${POSTGRES_USER:-tolvex}" -d main
```

Для временного проброса порта (например, для подключения внешнего клиента БД)
добавьте в `docker-compose.yml` под `postgres:` блок:

```yaml
ports:
  - "127.0.0.1:5432:5432"
```

Биндинг на `127.0.0.1` гарантирует, что порт недоступен извне. Через
SSH-туннель (`ssh -L 5432:127.0.0.1:5432 user@host`) возможно подключение
к БД как к локальной.

## Логи

Каждый контейнер пишет в JSON-файл, ротация — 5 файлов по 100 МБ
(настроено в `docker-compose.yml`). Просмотр:

```bash
docker compose logs -f tolvex.server.api    # API в реальном времени
docker compose logs --tail 100 nginx        # последние 100 строк nginx
docker compose logs --since 1h postgres     # postgres за час
```

Где физически лежат: `docker inspect <container> --format '{{.LogPath}}'`.

## Часовой пояс

Контейнеры стартуют в UTC. PostgreSQL пишет timestamps в UTC, API возвращает
их в UTC и фронт переводит в локальный TZ пользователя.

Для принудительного использования локального часового пояса в логах / postgres
добавьте в `docker-compose.yml` в соответствующий сервис:

```yaml
environment:
  TZ: "Europe/Moscow"
```

## Обновление версии

В registry образы тегаются по семантическим версиям (`v1.2.3`) и `latest`.

**Обновиться на конкретную версию:**

```bash
# В .env поставить IMAGE_TAG=v1.2.3
docker compose pull
docker compose up -d
```

**Откатиться:** так же — указать предыдущий тег и снова `pull` + `up -d`.

Перед обновлением рекомендуется выполнить резервное копирование (см. раздел «Бэкап»).

## Удаление установки

```bash
# Остановить и удалить контейнеры + сеть
docker compose down

# + удалить volumes (БД, ключи)
docker compose down -v

# + удалить бинд-маунты с хоста (медиа, лицензия)
rm -rf data/ license/
```

## Порты

nginx слушает только порт **80** (HTTP). API и админка наружу напрямую
не пробрасываются — только через nginx. Если нужен HTTPS — TLS-терминация
делается внешним прокси перед нашим контейнером (см. раздел «TLS / HTTPS»).

## Лицензия — куда она монтируется

`./license/` (на хосте) → `/license/` (в контейнере API, read-only). В контейнере
файл доступен как `/license/license.lic`. Имя файла должно совпадать с тем, что
указано в `LICENSE_FILE` в `docker-compose.yml` (по умолчанию — `/license/license.lic`).

## Troubleshooting

**`400 Bad Request — The plain HTTP request was sent to HTTPS port`.**
Это ошибка nginx во _фронтовом_ прокси, не нашего. Значит, какой-то клиент
(или прокси выше) шлёт plain HTTP на порт 443. Проверьте, что внешний
reverse-proxy перед нашим контейнером корректно терминирует TLS и форвардит
на HTTP-порт 80 нашего nginx. См. раздел «TLS / HTTPS».

**Браузер показывает другую страницу (попал в админку вместо API или наоборот).**
nginx маршрутизирует по `Host`-заголовку. Проверьте, что обращаетесь именно
по тому домену, который указали в `.env`, а не по IP-адресу.

**API падает на старте с `SeedConfig:SuperEmail is required` или `SeedConfig:SuperPassword is required`.**
Не заполнены поля `SeedConfig__SuperEmail` / `SeedConfig__SuperPassword` в `.env`.
Заполните и `docker compose up -d` ещё раз. См. раздел «Учётная запись Super-админа».

**Контейнер API не стартует, в логах `Licensing… invalid` или `License file not found`.**
Проверьте, что файл `./license/license.lic` существует и не пустой. Если файл есть,
а ошибка `Licensing… invalid` — лицензия не подходит к данному оборудованию:
обратитесь к менеджеру или через форму на сайте https://itspecial.net/, приложив вывод команды
`docker compose logs tolvex.server.api` — лицензионный файл будет перевыпущен.

**API падает с `Permission denied` при записи в `/home/tolvex.server.api`.**
Каталог `./data/api/` принадлежит root, а контейнер запускается под non-root
(UID 1654, `APP_UID` в `.env`, по умолчанию уже `1654`). Обычно это решает
сервис `data-init` на первом старте. Если он не сработал — выполните вручную:
```bash
sudo chown -R 1654:1654 data/
docker compose up -d
```

**В логах API `Cannot load library libgssapi_krb5.so.2`.**
Безобидное предупреждение — опциональная Kerberos/GSSAPI-поддержка базового
образа .NET, которую Tolvex не использует. Можно игнорировать.

**Админка падает с 500: `Access to the path '/home/app/.aspnet/DataProtection-Keys' is denied`
(или похожая ошибка про `/home/Tolvex`).**
Именованные тома `admin-data`/`admin-dpkeys` создаются Docker'ом от root. На
новых установках это чинит `data-init` сам — убедитесь, что вы обновили
`docker-compose.yml` до версии, где `tolvex.web.admin` в `depends_on`
дожидается `data-init`. Если тома были созданы ДО этого фикса (уже root) —
разовая ручная правка:
```bash
docker compose stop tolvex.web.admin
docker run --rm -v tolvex_admin-data:/d -v tolvex_admin-dpkeys:/k alpine chown -R 1654:1654 /d /k
docker compose up -d
```

**API падает с `Permission denied` при записи в `/var/lib/tolvex` (кэш лицензии).**
Та же причина, что и с `./data/api/` выше — `data-init` теперь заодно
создаёт и chown'ит `./data/licensing/`. Если каталог уже существовал
и принадлежит root — `sudo chown -R 1654:1654 data/licensing` и
`docker compose up -d`. Это не критично: без доступного кэша приложение
просто не сможет работать офлайн при недоступном CLM-сервере.

**В API ошибка подключения к БД на старте.**
Подождите 10–15 секунд после `up -d` — postgres инициализируется при первом
запуске. Если ошибка не уходит — проверьте `POSTGRES_PASSWORD` (он не должен
содержать спецсимволы, которые ломают URL-encoding) и `docker compose logs postgres`.

**`pull access denied` при `docker compose pull`.**
Образы публичные. Если ошибка всё-таки появляется — проверьте, что в `.env`
тег `IMAGE_TAG` существует в registry (опечатка типа `v.1.2.3` вместо `v1.2.3`).

**nginx падает с `host not found in upstream`.**
Значит контейнер API или админки ещё не стартовал. Подождите 10–15 секунд
и перезапустите `docker compose restart nginx`. Если проблема воспроизводится —
просмотрите логи: `docker compose logs tolvex.server.api`.

**`502 Bad Gateway` в браузере.**
API/админка упали или ещё стартуют. `docker compose ps` покажет статусы,
`docker compose logs --tail 100 tolvex.server.api` — причину.

**`413 Request Entity Too Large` при загрузке файла.**
Увеличьте `NGINX_CLIENT_MAX_BODY_SIZE` в `.env` и `docker compose up -d`.

**`504 Gateway Timeout` на долгом отчёте / импорте.**
Увеличьте `NGINX_PROXY_READ_TIMEOUT` в `.env` и `docker compose up -d`.

**Хочу поменять конфиг API после старта.**
Поправьте `.env` и выполните `docker compose up -d` — compose пересоздаст
только те контейнеры, у которых изменились переменные.

**Медиа-ссылки получаются `http://...`, хотя извне у меня HTTPS.**
Внешний reverse-proxy не проставляет `X-Forwarded-Proto: https`. Проверьте
его конфиг — у Caddy это работает по умолчанию, у nginx нужно явно
`proxy_set_header X-Forwarded-Proto $scheme;` на TLS-сервере (см. пример
в разделе «TLS / HTTPS»).

## Поддержка

При возникновении проблем обратитесь к вашему менеджеру или на сайте компании https://itspecial.net/.
При обращении укажите:

- значение `IMAGE_TAG` из вашего `.env`;
- последние 50 строк `docker compose logs --tail 50 tolvex.server.api`;
- что именно делали перед проблемой.
