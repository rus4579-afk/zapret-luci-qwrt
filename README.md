# zapret-luci-setup

LuCI интерфейс для [bol-van/zapret](https://github.com/bol-van/zapret) на OpenWRT/QWRT.

## Возможности

- **56 готовых стратегий** обхода DPI:
  - [Flowseal](https://github.com/Flowseal/zapret-discord-youtube) (20): general, ALT—ALT12, SIMPLE FAKE, FAKE TLS AUTO
  - [StressOzz](https://github.com/StressOzz/Zapret-Manager) (11): v1-v9, Discord, Games
  - YouTube (25): Yv01-Yv25
- Интеграция с **OpenClash** — Discord голосовые работают через zapret
- Русский интерфейс
- Тест доступности домена прямо из LuCI
- `stop`/`start` реально управляют iptables правилами

## Требования

- OpenWRT 21.02+ / QWRT / ImmortalWrt
- zapret установлен в `/opt/zapret`
- LuCI с поддержкой CBI
- iptables + fw3 (`FWTYPE=iptables`)
- OpenClash — опционально

## Установка

```sh
# Скопировать на роутер (scp, WinSCP и т.д.)
scp -r zapret-luci-setup root@192.168.1.1:/tmp/

# На роутере
sh /tmp/zapret-luci-setup/install.sh
```

## Удаление

```sh
sh /path/to/zapret-luci-setup/install.sh --remove
```

## Структура

```
zapret-luci-setup/
├── install.sh
├── README.md
└── files/
    ├── luci/
    │   ├── controller/zapret.lua       # Контроллер + RPC
    │   └── cbi/
    │       ├── zapret_main.lua         # Обзор
    │       ├── zapret_nfqws.lua        # NFQWS_OPT редактор
    │       ├── zapret_tpws.lua         # TPWS
    │       ├── zapret_lists.lua        # Списки хостов
    │       └── zapret_strategies.lua   # 56 пресетов стратегий
    ├── fake/                           # Бинарные fake файлы для стратегий
    ├── ipset/
    │   └── zapret-hosts-google.txt
    └── hooks/
        ├── firewall.zapret             # fw3 хук — чистка дублей + Discord RTC
        └── discord_rtc_hook.sh
```

## Что делает install.sh

1. Проверяет наличие zapret, LuCI, iptables
2. Копирует LuCI файлы (со бэкапом `*.bak`)
3. Устанавливает fake файлы (только если нет или отличается размер)
4. Устанавливает `zapret-hosts-google.txt`
5. Обновляет `firewall.zapret` — чистка дублирующихся NFQUEUE правил
6. Патчит `init.d/openwrt/zapret` — `stop/start` управляют iptables
7. При наличии OpenClash — добавляет cron для Discord RTC правила
8. Перезапускает zapret + fw3

## Установка zapret на QWRT (Xiaomi BE7000 / IPQ9554)

Если zapret ещё не установлен — нужна ручная установка из-за особенностей QWRT.

### Проблема
`install_easy.sh` из bol-van/zapret падает с ошибкой:
```
could not install prerequisites
```
Причина: скрипт пытается установить `iptables-mod-u32` которого нет в QWRT репозиториях.

### Решение — патч перед установкой

```sh
# Скачиваем zapret v72.12
cd /tmp
wget https://github.com/bol-van/zapret/releases/download/v72.12/zapret-v72.12.zip
unzip zapret-v72.12.zip
cd zapret-v72.12

# Патчим installer.sh — убираем iptables-mod-u32 из зависимостей
sed -i 's/iptables-mod-conntrack-extra iptables-mod-u32/iptables-mod-conntrack-extra/' \
    common/installer.sh

# Устанавливаем
./install_easy.sh
```

После установки zapret окажется в `/opt/zapret` — затем запускай `install.sh` из этого пакета.

## Flow Offloading на QWRT/IPQ9554 (Xiaomi BE7000)

### Как это устроено

На QWRT/IPQ9554 используется **Qualcomm ECM+PPE/SFE** — проприетарный аппаратный accelerator.
Он работает **в обход iptables** на уровне ядра, поэтому zapret его не обнаруживает
(`is_ipt_flow_offload_avail` ищет `FLOWOFFLOAD` в `/proc/net/ip_tables_targets` — его нет).

Текущий статус: `FLOWOFFLOAD=donttouch` — zapret не трогает UCI `firewall.flow_offloading`.

### Почему это не проблема

zapret перехватывает только **первые 9 пакетов** нового соединения (`connbytes 1:9`).
ECM ускоряет соединение позже — после того как nfqws уже сделал своё дело.
DPI-обман происходит на первых пакетах — ECM не мешает.

### Если возникнут проблемы

Временно остановить ECM (до перезагрузки):
```sh
echo 1 > /sys/kernel/debug/ecm/front_end_ipv4_stop
echo 1 > /sys/kernel/debug/ecm/front_end_ipv6_stop
```

Постоянно отключить ECM:
```sh
/etc/init.d/qca-nss-ecm stop
# Или через LuCI: Network → Offloading
```

Восстановить:
```sh
/etc/init.d/qca-nss-ecm start
```

### Результат практического теста

Тест: вход в голосовой канал Discord при активном ECM.

```
NFQUEUE TCP: 687 пакетов обработано zapret  ✓
NFQUEUE UDP: 0 (Discord RTC идёт напрямую, минуя OpenClash — так и задумано)
ECM ускорено TCP: 6 соединений (подключается после первых пакетов)
```

**Вывод: ECM не мешает zapret. Отключать не нужно.**

Советы "отключить flow offloading" в интернете относятся к стандартному
iptables `FLOWOFFLOAD` модулю — он перехватывает трафик до NFQUEUE и действительно
ломает zapret. На QWRT/IPQ9554 этого модуля нет. ECM работает иначе —
ускоряет уже установленные соединения, после того как zapret обработал
первые пакеты через connbytes 1:9.
