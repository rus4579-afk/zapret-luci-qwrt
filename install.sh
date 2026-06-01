#!/bin/sh
# zapret-luci-setup
# Установка zapret + LuCI интерфейса на QWRT/OpenWRT (iptables/fw3, aarch64)

ZAPRET_BASE="/opt/zapret"
LUCI_CTRL="/usr/lib/lua/luci/controller"
LUCI_CBI="/usr/lib/lua/luci/model/cbi"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
FILES="$SCRIPT_DIR/files"
ZAPRET_VER="v72.12"
ZAPRET_URL="https://github.com/bol-van/zapret/releases/download/${ZAPRET_VER}/zapret-${ZAPRET_VER}.zip"

G='\033[0;32m'; Y='\033[1;33m'; R='\033[0;31m'; C='\033[0;36m'; N='\033[0m'
info()  { printf "${G}[OK]${N} %s\n" "$*"; }
warn()  { printf "${Y}[!!]${N} %s\n" "$*"; }
die()   { printf "${R}[ERR]${N} %s\n" "$*"; exit 1; }
title() { printf "\n${C}══════════════════════════════════════${N}\n${C}  %s${N}\n${C}══════════════════════════════════════${N}\n\n" "$*"; }

check_common() {
    command -v iptables >/dev/null 2>&1 || die "iptables не найден"
    [ -d "$LUCI_CBI" ]  || die "LuCI CBI не найден: $LUCI_CBI"
    [ -d "$LUCI_CTRL" ] || die "LuCI controller не найден: $LUCI_CTRL"
    OPENCLASH=0
    { [ -d "/etc/openclash" ] || pgrep -f clash >/dev/null 2>&1; } && OPENCLASH=1 || true
    [ "$OPENCLASH" = "1" ] && info "OpenClash обнаружен — настроим интеграцию Discord RTC" \
                           || warn "OpenClash не обнаружен — интеграция Discord пропускается"
}

install_zapret() {
    title "Установка zapret ${ZAPRET_VER}"

    if [ -d "$ZAPRET_BASE" ] && [ -x "/etc/init.d/zapret" ]; then
        warn "zapret уже установлен в $ZAPRET_BASE"
        printf "${Y}[?]${N} Переустановить? [y/N]: "; read ans
        [ "$ans" = "y" ] || [ "$ans" = "Y" ] || return 0
    fi

    command -v wget  >/dev/null 2>&1 || die "wget не найден"
    command -v unzip >/dev/null 2>&1 || { opkg install unzip || die "не удалось установить unzip"; }

    info "Скачиваем zapret ${ZAPRET_VER}..."
    cd /tmp
    rm -rf zapret-${ZAPRET_VER} zapret-${ZAPRET_VER}.zip
    wget -q --show-progress -O zapret-${ZAPRET_VER}.zip "$ZAPRET_URL" \
        || wget -q -O zapret-${ZAPRET_VER}.zip "$ZAPRET_URL" \
        || die "Ошибка скачивания $ZAPRET_URL"
    info "Распаковываем..."
    unzip -q zapret-${ZAPRET_VER}.zip
    cd zapret-${ZAPRET_VER}

    # Патч 1: убираем iptables-mod-u32 — отсутствует в QWRT репозиториях
    sed -i 's/ iptables-mod-u32//g' common/installer.sh
    info "Патч iptables-mod-u32 применён"

    # Патч 2: автоответы на вопросы установщика
    # Оставляем только вопрос про IPv6 — всё остальное прописываем заранее в конфиге
    # Запись defaults в config до запуска install_easy.sh
    mkdir -p "$ZAPRET_BASE" 2>/dev/null || true
    # Пишем ответы через env-переменные которые читает installer
    # install_easy.sh читает существующий config если zapret уже установлен
    # Поэтому пишем config заранее в целевую директорию
    ZAPRET_RW="$ZAPRET_BASE"

    printf "\n${Y}══ Вопрос про IPv6 ══${N}\n"
    printf "Отключить IPv6 обработку? (рекомендуется Y если IPv6 не используется)\n"
    printf "${Y}[?]${N} Отключить IPv6? [Y/n]: "; read ipv6ans
    DISABLE_IPV6=1
    [ "$ipv6ans" = "n" ] || [ "$ipv6ans" = "N" ] && DISABLE_IPV6=0 || true

    info "Параметры установки:"
    info "  FWTYPE=iptables"
    info "  DISABLE_IPV6=$DISABLE_IPV6"
    info "  MODE_FILTER=hostlist"
    info "  NFQWS_ENABLE=1"
    info "  NFQWS_PORTS_TCP=80,443,2053,2083,2087,2096,8443"
    info "  NFQWS_PORTS_UDP=443,19294-19344,50000-50100"
    info "  FLOWOFFLOAD=donttouch"

    # Используем expect-подобный подход через heredoc pipe
    # install_easy.sh читает ответы из stdin
    printf "\n${G}Запускаем установщик zapret...${N}\n\n"

    # Формируем ответы для install_easy.sh:
    # 1. "do you want to continue" -> y
    # 2. firewall type -> 1 (iptables)  
    # 3. enable ipv6 -> Y или N
    # 4. filter mode -> 3 (hostlist)
    # 5. tpws socks -> N
    # 6. tpws transparent -> N
    # 7. nfqws -> Y
    # 8.   TCP ports -> (Enter = default 80,443) затем правим
    # 9.   UDP ports -> (Enter = default)
    # 10.  edit options -> N
    # 11. LAN iface -> (Enter = default)
    # 12. download lists -> N
    # 13. tmpdir -> (Enter = default /tmp)
    # 14. flow offloading -> (не спрашивает т.к. FLOWOFFLOAD недоступен на QWRT)

    IPV6_ANS="N"
    [ "$DISABLE_IPV6" = "0" ] && IPV6_ANS="Y"

    printf "y\n1\n${IPV6_ANS}\n3\nN\nN\nY\n80,443,2053,2083,2087,2096,8443\n443,19294-19344,50000-50100\nN\n\nN\n\n" \
        | ./install_easy.sh

    cd /tmp
    rm -rf zapret-${ZAPRET_VER} zapret-${ZAPRET_VER}.zip
    info "zapret ${ZAPRET_VER} установлен"
}

install_luci() {
    title "LuCI интерфейс"
    [ -d "$ZAPRET_BASE" ]       || die "zapret не найден в $ZAPRET_BASE"
    [ -x "/etc/init.d/zapret" ] || die "/etc/init.d/zapret не найден"
    for f in "$LUCI_CTRL/zapret.lua" \
             "$LUCI_CBI/zapret_main.lua" "$LUCI_CBI/zapret_nfqws.lua" \
             "$LUCI_CBI/zapret_tpws.lua" "$LUCI_CBI/zapret_lists.lua" \
             "$LUCI_CBI/zapret_strategies.lua"; do
        [ -f "$f" ] && cp "$f" "${f}.bak" && warn "Бэкап: $(basename $f).bak"
    done
    cp "$FILES/luci/controller/zapret.lua" "$LUCI_CTRL/zapret.lua"
    for f in zapret_main.lua zapret_nfqws.lua zapret_tpws.lua \
             zapret_lists.lua zapret_strategies.lua; do
        [ -f "$FILES/luci/cbi/$f" ] || die "Файл не найден: $FILES/luci/cbi/$f"
        cp "$FILES/luci/cbi/$f" "$LUCI_CBI/$f"
        info "  $f"
    done
    rm -f /tmp/luci-indexcache
    rm -rf /tmp/luci-modulecache/
    info "LuCI кеш сброшен"
}

install_fake() {
    title "Fake файлы"
    FAKE="$ZAPRET_BASE/files/fake"
    [ -d "$FAKE" ] || die "$FAKE не найден"
    for f in quic_initial_dbankcloud_ru.bin tls_clienthello_4pda_to.bin \
             tls_clienthello_max_ru.bin t2.bin; do
        [ -f "$FILES/fake/$f" ] || { warn "$f не найден — пропускаем"; continue; }
        if [ -f "$FAKE/$f" ]; then
            s1=$(wc -c < "$FILES/fake/$f"); s2=$(wc -c < "$FAKE/$f")
            [ "$s1" = "$s2" ] && { info "  $f (уже есть)"; continue; }
        fi
        cp "$FILES/fake/$f" "$FAKE/" && info "  $f"
    done
}

install_ipset() {
    title "Хостлисты"
    IPSET="$ZAPRET_BASE/ipset"
    [ -d "$IPSET" ] || die "$IPSET не найден"
    dst="$IPSET/zapret-hosts-google.txt"
    [ -f "$dst" ] && { info "  zapret-hosts-google.txt (уже есть)"; return; }
    cp "$FILES/ipset/zapret-hosts-google.txt" "$dst" && info "  zapret-hosts-google.txt"
}

install_hooks() {
    title "Хуки zapret"
    HOOKS="$ZAPRET_BASE/init.d/openwrt"
    cp "$FILES/hooks/firewall.zapret" "$HOOKS/firewall.zapret"
    info "  firewall.zapret"
    cp "$FILES/hooks/discord_rtc_hook.sh" "$HOOKS/discord_rtc_hook.sh"
    chmod +x "$HOOKS/discord_rtc_hook.sh"
    info "  discord_rtc_hook.sh"
    CFG="$ZAPRET_BASE/config"
    if grep -q "^#INIT_FW_POST_UP_HOOK" "$CFG" 2>/dev/null; then
        sed -i "s|^#INIT_FW_POST_UP_HOOK=.*|INIT_FW_POST_UP_HOOK=\"$HOOKS/discord_rtc_hook.sh\"|" "$CFG"
        info "  INIT_FW_POST_UP_HOOK активирован"
    elif ! grep -q "^INIT_FW_POST_UP_HOOK" "$CFG" 2>/dev/null; then
        echo "INIT_FW_POST_UP_HOOK=\"$HOOKS/discord_rtc_hook.sh\"" >> "$CFG"
        info "  INIT_FW_POST_UP_HOOK добавлен"
    else
        info "  INIT_FW_POST_UP_HOOK уже настроен"
    fi
}

patch_init() {
    title "Патч init.d/zapret"
    INIT="$ZAPRET_BASE/init.d/openwrt/zapret"
    if grep -q "openwrt_fw3_integration || start_fw" "$INIT" 2>/dev/null; then
        sed -i 's/openwrt_fw3_integration || start_fw/start_fw/' "$INIT"
        info "  start_fw патч применён"
    else
        info "  start_fw — уже патчен"
    fi
    if grep -q "openwrt_fw3_integration || stop_fw" "$INIT" 2>/dev/null; then
        sed -i 's/openwrt_fw3_integration || stop_fw/stop_fw/' "$INIT"
        info "  stop_fw патч применён"
    else
        info "  stop_fw — уже патчен"
    fi
}

install_cron() {
    [ "$OPENCLASH" = "1" ] || return 0
    title "Cron — Discord RTC"
    RULE="* * * * * iptables -t mangle -L openclash -n 2>/dev/null | grep -q '19294:19344,50000:50100' || iptables -t mangle -I openclash 1 -p udp -m multiport --dports 19294:19344,50000:50100 -j RETURN 2>/dev/null"
    if crontab -l 2>/dev/null | grep -q "19294:19344"; then
        info "  Cron правило уже есть"
    else
        (crontab -l 2>/dev/null; echo "$RULE") | crontab -
        /etc/init.d/cron restart 2>/dev/null || true
        info "  Cron правило добавлено"
    fi
}

do_remove() {
    title "Удаление"
    printf "${R}Будут удалены:${N}\n"
    printf "  - LuCI файлы zapret\n"
    printf "  - Cron правило Discord RTC\n"
    printf "  - Патч firewall.zapret (восстановлен оригинал)\n"
    printf "  - Патч init.d/openwrt/zapret (восстановлен оригинал)\n"
    printf "\n${R}НЕ будут удалены:${N}\n"
    printf "  - сам zapret (/opt/zapret) — удалите вручную если нужно\n"
    printf "  - конфиг zapret\n"
    printf "  - fake файлы\n"
    printf "\n${Y}[?]${N} Продолжить? [y/N]: "; read ans
    [ "$ans" = "y" ] || [ "$ans" = "Y" ] || { info "Отменено."; exit 0; }

    # LuCI файлы
    for f in "$LUCI_CTRL/zapret.lua" \
             "$LUCI_CBI/zapret_main.lua" "$LUCI_CBI/zapret_nfqws.lua" \
             "$LUCI_CBI/zapret_tpws.lua" "$LUCI_CBI/zapret_lists.lua" \
             "$LUCI_CBI/zapret_strategies.lua"; do
        rm -f "$f" && info "  удалён: $(basename $f)"
    done

    # Cron
    crontab -l 2>/dev/null | grep -v "19294:19344" | crontab - 2>/dev/null
    info "  Cron правило удалено"

    # Восстанавливаем оригинальный firewall.zapret
    HOOKS="$ZAPRET_BASE/init.d/openwrt"
    if [ -f "$HOOKS/firewall.zapret" ]; then
        cat > "$HOOKS/firewall.zapret" << 'FWEOF'
SCRIPT=$(readlink /etc/init.d/zapret)
if [ -n "$SCRIPT" ]; then
 EXEDIR=$(dirname "$SCRIPT")
 ZAPRET_BASE=$(readlink -f "$EXEDIR/../..")
else
 ZAPRET_BASE=/opt/zapret
fi

. "$ZAPRET_BASE/init.d/openwrt/functions"

zapret_apply_firewall
FWEOF
        info "  firewall.zapret восстановлен (оригинал)"
    fi

    # Восстанавливаем патч init.d/zapret
    INIT="$ZAPRET_BASE/init.d/openwrt/zapret"
    if [ -f "$INIT" ]; then
        sed -i 's/^\t\tstart_fw$/\t\topenwrt_fw3_integration || start_fw/' "$INIT" 2>/dev/null || true
        sed -i 's/^\t\tstop_fw$/\t\topenwrt_fw3_integration || stop_fw/' "$INIT" 2>/dev/null || true
        info "  init.d/zapret восстановлен"
    fi

    # INIT_FW_POST_UP_HOOK — комментируем обратно
    CFG="$ZAPRET_BASE/config"
    if [ -f "$CFG" ] && grep -q "^INIT_FW_POST_UP_HOOK" "$CFG" 2>/dev/null; then
        sed -i 's|^INIT_FW_POST_UP_HOOK=|#INIT_FW_POST_UP_HOOK=|' "$CFG"
        info "  INIT_FW_POST_UP_HOOK отключён"
    fi

    # Кеш LuCI
    rm -f /tmp/luci-indexcache
    rm -rf /tmp/luci-modulecache/

    printf "\n${G}Удаление завершено.${N}\n"
    printf "zapret остался в $ZAPRET_BASE — удалите вручную при необходимости:\n"
    printf "  /etc/init.d/zapret stop && opkg remove zapret\n"
    printf "  или: rm -rf $ZAPRET_BASE /etc/init.d/zapret /etc/firewall.zapret\n\n"
}

finalize() {
    title "Перезапуск"
    /etc/init.d/zapret restart && info "zapret перезапущен" || warn "zapret restart не удался"
    fw3 reload 2>/dev/null && info "fw3 перезагружен" || warn "fw3 reload не удался"

    printf "\n${G}══════════════════════════════════════${N}\n"
    printf "${G}  Готово!${N}\n"
    printf "${G}══════════════════════════════════════${N}\n\n"
    printf "  LuCI: Services → Zapret — обход DPI\n"
    printf "  56 стратегий: Flowseal(20) + StressOzz(11) + YouTube(25)\n"
    [ "$OPENCLASH" = "1" ] && \
        printf "  OpenClash: Discord RTC интеграция настроена\n"
    printf "\n  Рекомендуемая стратегия для старта: [Flowseal] ALT9\n\n"
}

menu() {
    printf "\n${C}╔══════════════════════════════════════╗${N}\n"
    printf "${C}║    zapret-luci-setup для QWRT        ║${N}\n"
    printf "${C}╚══════════════════════════════════════╝${N}\n\n"
    printf "  1) Установить Zapret + LuCI\n"
    printf "  2) Установить только LuCI (Zapret уже установлен)\n"
    printf "  9) Удалить (убрать все изменения скрипта)\n"
    printf "\n${Y}[?]${N} Выберите действие: "; read choice

    case "$choice" in
        1)
            check_common
            install_zapret
            install_luci
            install_fake
            install_ipset
            install_hooks
            patch_init
            install_cron
            finalize
            ;;
        2)
            check_common
            install_luci
            install_fake
            install_ipset
            install_hooks
            patch_init
            install_cron
            finalize
            ;;
        9)
            do_remove
            ;;
        *)
            die "Неверный выбор: $choice"
            ;;
    esac
}

menu
