# Техническое задание (ТЗ)
# Проект: Local VPN Hub (Linux Prototype)
# Версия: 1.0

## 1. Цель проекта

Создать **локальную VPN-платформу**, состоящую из:

1. **Docker-контейнера** с OpenVPN Server + NAT + DNS forwarder + сетевые обработчики.
2. **Локального VPN-клиента** на хосте, который подключается к контейнеру по адресу `127.0.0.1`.
3. **Демона (службы)**, который:
   - управляет контейнером,
   - проверяет состояние сети,
   - генерирует `.ovpn` файл,
   - обеспечивает корректный запуск/остановку.

Прототип разрабатывается **под Linux**, затем будет перенесён на Windows.

---

## 2. Общая архитектура

```

┌────────────────────────────────────────────┐
│                 Host Linux                 │
│                                            │
│  ┌────────────┐    127.0.0.1:1194  ┌──────┐│
│  │ OpenVPN    │  ─────────────────▶│      ││
│  │ Client     │                    │ Demon││
│  └─────▲──────┘                    │      ││
│        │                           └───┬──┘│
│        │                               │    │
└────────┼───────────────────────────────┼────┘
│                               │
▼                               │ Docker API
┌─────────────────────────────────────────┴─────────┐
│                 Docker Container                   │
│                                                    │
│   OpenVPN Server  →  iptables NAT  →  DNS Forward  │
│                   →  Traffic Modules               │
└────────────────────────────────────────────────────┘

```

---

## 3. Основные компоненты

### 3.1. Контейнер (Docker)
Функциональность:
- запуск OpenVPN Server
- поднятие `tun0`
- NAT через iptables
- DNS-проксирование (dnsmasq)
- запуск кастомных сетевых модулей (опционально)
- API health-check (через HTTP или просто exit code)

Ожидается, что контейнер слушает локальный порт:
```

local 0.0.0.0
port 1194
proto tcp

```

---

### 3.2. Демон (Linux service)
Функции:
- проверка зависимости: установлен ли Docker
- запуск контейнера
- остановка контейнера
- перезапуск при сбоях
- генерация `localvpn.ovpn`
- устранение конфликтов маршрутизации
- предоставление простого REST API:
  - `/status`
  - `/start`
  - `/stop`
  - `/generate`
- логирование

---

### 3.3. Клиентский .ovpn файл
Демон генерирует:
- встроенное CA
- встроенный клиентский ключ
- встроенный сертификат
- встроенный tls-auth key (если используется)

Формат файла:

```

client
dev tun
proto tcp
remote 127.0.0.1 1194
nobind
persist-key
persist-tun
verb 3

<ca>
...
</ca>
<cert>
...
</cert>
<key>
...
</key>
<tls-auth>
...
</tls-auth>
key-direction 1
```

---

## 4. Структура репозитория

```
repo/
 ├─ cmd/
 │   └─ daemon/
 │        ├─ main.go
 │        ├─ service.go
 │        ├─ controller.go
 │        ├─ generator.go
 │        ├─ docker.go
 │        ├─ routes.go
 │        └─ config.go
 │
 ├─ container/
 │   ├─ Dockerfile
 │   ├─ openvpn/
 │   │   ├─ server.conf
 │   │   ├─ entrypoint.sh
 │   │   ├─ gen_certs.sh
 │   │   └─ dh.pem
 │   ├─ iptables/
 │   │   └─ nat.sh
 │   └─ dns/
 │       └─ dnsmasq.conf
 │
 ├─ configs/
 │   ├─ client_template.ovpn
 │   ├─ server_template.conf
 │   └─ daemon.example.yaml
 │
 ├─ scripts/
 │   ├─ install.sh
 │   ├─ uninstall.sh
 │   └─ build_container.sh
 │
 ├─ systemd/
 │   └─ localvpn.service
 │
 ├─ docs/
 │   ├─ technical_spec.md
 │   ├─ architecture.md
 │   └─ api.md
 │
 ├─ Makefile
 └─ README.md
```

---

## 5. Подробный план работ (что нужно написать)

### 5.1. Dockerfile

Задачи:

* установить OpenVPN
* установить iptables
* настроить dnsmasq
* добавить entrypoint
* добавить скрипты генерации certs

---

### 5.2. server.conf (шаблон)

Минимальный рабочий конфиг сервера:

* TCP 1194
* tun0
* push routes
* push DNS
* embedded ca/key/cert

---

### 5.3. Скрипты контейнера

#### `entrypoint.sh`

* генерирует ключи если нет
* запускает iptables NAT
* запускает dnsmasq
* запускает openvpn server

#### `nat.sh`

Настройка NAT:

```
iptables -t nat -A POSTROUTING -o eth0 -j MASQUERADE
```

#### `gen_certs.sh`

Использует easyrsa или openssl.

---

## 5.4. Демон (Go)

### Файл: `main.go`

* инициализация службы
* загрузка конфига
* запуск HTTP API

### Файл: `service.go`

* управление жизненным циклом службы

### `docker.go`

Методы:

* `StartContainer()`
* `StopContainer()`
* `IsContainerRunning() bool`
* `PullImage()`
* `GenerateClientCert()`

### `controller.go`

Бизнес-логика:

* проверка статуса
* перезапуск
* health-check пинг порта 1194

### `generator.go`

Генерирует:

* localvpn.ovpn (на основе template)
* встроенные ключи

### `routes.go`

REST API:

* GET `/status`
* POST `/start`
* POST `/stop`
* POST `/generate`

### `config.go`

Работа с YAML:

```
port: 1194
image: localvpn/openvpn
client_output_path: "~/.localvpn/localvpn.ovpn"
```

---

## 5.5. systemd unit

`localvpn.service`:

```
[Unit]
Description=Local VPN Gateway
After=network-online.target docker.service
Wants=docker.service

[Service]
ExecStart=/usr/local/bin/localvpn-daemon
Restart=always

[Install]
WantedBy=multi-user.target
```

---

## 5.6. client_template.ovpn

Шаблон, который `generator.go` заполняет ключами.

---

## 5.7. install.sh

* установки зависимостей (docker, openvpn)
* установка бинарника демона
* включение systemd unit
* построение контейнера

---

## 6. Требования к MVP

Рабочий MVP должен:

1. Запускаться командой:

   ```
   sudo systemctl start localvpn
   ```
2. Автоматически запускать контейнер.
3. Генерировать рабочий `localvpn.ovpn`.
4. Позволять подключиться к `127.0.0.1` через OpenVPN-клиент.
5. Перекидывать трафик через контейнер.
6. Иметь рабочий REST API:

   * `/status`
   * `/start`
   * `/stop`
   * `/generate`

---

## 7. Следующие шаги после Linux-прототипа

1. Перенести контейнерную часть под Windows (WSL2 или Docker Desktop).
2. Переписать демон на Win-service (Go).
3. Генерировать .ovpn для OpenVPN-GUI в Windows.
4. Установщик для Windows (NSIS/QtIFW).
5. Добавить GUI (опционально).

---

## Быстрый старт: Docker-контейнер OpenVPN

1. Собрать образ: `docker build -t localvpn container`.
2. Запустить сервер и получить конфиг клиента:
   ```
   docker run --rm \
     --cap-add=NET_ADMIN --device /dev/net/tun \
     -p 1194:1194/tcp \
     -v $(pwd)/output:/output \
     localvpn
   ```
   После старта готовый `localvpn.ovpn` лежит в `output/`.
3. Опционально сохранить PKI между перезапусками: добавить `-v $(pwd)/pki:/etc/openvpn/pki`.
4. Настраиваемое через переменные окружения: `OVPN_REMOTE` (по умолчанию 127.0.0.1), `OVPN_PORT` (1194), `OVPN_PROTO` (tcp), `OVPN_DNS` (1.1.1.1), `OVPN_NETWORK` (по умолчанию 10.99.0.0/24 — смените, если пересекается с другим VPN). Клиентский интерфейс называется `tun-localvpn`, чтобы не конфликтовать с другими VPN. NAT включён по умолчанию (`ENABLE_NAT=1`), можно отключить `ENABLE_NAT=0`. DNS forwarder можно отключить `ENABLE_DNSMASQ=0`.

Скрипт «одной кнопкой»: `bash scripts/quickstart.sh` — соберёт образ, поднимет контейнер в фоне, подождёт `output/localvpn.ovpn`. Остановить: `docker stop localvpn`. Можно менять переменные окружения (IMAGE, OVPN_PORT/PROTO/REMOTE, OUTPUT_DIR, PKI_DIR, CONTAINER_NAME, LOCAL_UID/LOCAL_GID для владельца файлов на хосте).
