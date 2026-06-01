#!/bin/sh
# Хук: добавляет RETURN правило для Discord RTC UDP в цепочку openclash
# Вызывается через INIT_FW_POST_UP_HOOK после каждого fw3 reload / zapret start
# Без этого OpenClash перехватывает Discord UDP через TPROXY и голос не работает

DISCORD_PORTS="19294:19344,50000:50100"

# Ждём пока цепочка openclash появится (OpenClash стартует после fw3)
i=0
while [ $i -lt 10 ]; do
    iptables -t mangle -L openclash -n >/dev/null 2>&1 && break
    sleep 1
    i=$((i+1))
done

# Если цепочка появилась — добавляем правило (только если его ещё нет)
if iptables -t mangle -L openclash -n >/dev/null 2>&1; then
    if ! iptables -t mangle -L openclash -n | grep -q "$DISCORD_PORTS"; then
        iptables -t mangle -I openclash 1 \
            -p udp -m multiport --dports "$DISCORD_PORTS" -j RETURN
        logger -t zapret "Discord RTC UDP excluded from OpenClash TPROXY"
    fi
fi
