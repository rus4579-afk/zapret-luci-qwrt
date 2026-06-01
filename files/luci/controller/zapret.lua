module("luci.controller.zapret", package.seeall)

function index()
    local fs = require "nixio.fs"

    if not fs.access("/opt/zapret") then
        return
    end

    entry(
        {"admin", "services", "zapret"},
        alias("admin", "services", "zapret", "main"),
        _("Zapret — обход DPI"),
        60
    ).dependent = false

    entry({"admin", "services", "zapret", "main"},
        cbi("zapret_main"), _("Обзор"), 10)
    entry({"admin", "services", "zapret", "strategies"},
        cbi("zapret_strategies"), _("Пресеты стратегий"), 15)
    entry({"admin", "services", "zapret", "nfqws"},
        cbi("zapret_nfqws"), _("NFQWS — ручная настройка"), 20)
    entry({"admin", "services", "zapret", "tpws"},
        cbi("zapret_tpws"), _("Настройки TPWS"), 30)
    entry({"admin", "services", "zapret", "lists"},
        cbi("zapret_lists"), _("Списки хостов и IP"), 40)
    local rpc_entry = entry({"admin", "services", "zapret", "rpc"},
        call("action_rpc"), nil)
    rpc_entry.leaf = true
    rpc_entry.sysauth = "root"
    rpc_entry.sysauth_authenticator = "htmlauth"
end

function action_rpc()
    local http = require "luci.http"
    local sys  = require "luci.sys"
    local fs   = require "nixio.fs"

    local action = http.formvalue("action") or ""
    http.prepare_content("application/json")

    if action == "status" then
        local nfqws_run = (sys.call("pgrep -f '/opt/zapret/nfq/nfqws' >/dev/null 2>&1") == 0)
        local tpws_run  = (sys.call("pgrep -f '/opt/zapret/tpws/tpws' >/dev/null 2>&1") == 0)
        local enabled   = (sys.call("ls /etc/rc.d/S*zapret >/dev/null 2>&1") == 0)
        local uptime_sec = 0
        local pid = sys.exec(
            "pgrep -f '/opt/zapret/nfq/nfqws' 2>/dev/null | head -1 | tr -d '\\n'"
        ) or ""
        pid = pid:match("^%s*(%d+)%s*$") or ""
        if pid ~= "" and fs.access("/proc/" .. pid .. "/stat") then
            local btime = tonumber(
                sys.exec("awk '/^btime/{print $2}' /proc/stat 2>/dev/null | tr -d '\\n'") or "0"
            ) or 0
            local pstat = sys.exec(
                "awk '{print $22}' /proc/" .. pid .. "/stat 2>/dev/null | tr -d '\\n'"
            ) or ""
            local starttime = tonumber(pstat) or 0
            if btime > 0 and starttime > 0 then
                uptime_sec = math.max(0, os.time() - (btime + math.floor(starttime / 100)))
            end
        end
        http.write(string.format(
            '{"running":%s,"tpws_running":%s,"enabled":%s,"uptime":%d}',
            nfqws_run and "true" or "false",
            tpws_run  and "true" or "false",
            enabled   and "true" or "false",
            uptime_sec))

    elseif action == "start"   or action == "stop" or
           action == "restart" or action == "enable" or
           action == "disable" then
        if not fs.access("/etc/init.d/zapret") then
            http.write('{"ok":false,"error":"init script not found"}')
            return
        end
        local ret = sys.call(
            "/etc/init.d/zapret " .. action .. " >/dev/null 2>&1"
        )
        http.write(string.format('{"ok":%s,"action":"%s","code":%d}',
            ret == 0 and "true" or "false", action, ret))

    elseif action == "update_start" then
        local script = nil
        for _, p in ipairs({
            "/opt/zapret/ipset/get_config.sh",
            "/opt/zapret/ipset/get_lists.sh"
        }) do
            if fs.access(p, "x") then script = p; break end
        end
        if not script then
            http.write('{"ok":false,"error":"update script not found"}')
            return
        end
        sys.call("printf '' > /tmp/zapret_update.log")
        sys.call(script .. " > /tmp/zapret_update.log 2>&1 &")
        http.write('{"ok":true}')

    elseif action == "update_log" then
        local log = sys.exec(
            "tail -20 /tmp/zapret_update.log 2>/dev/null"
        ) or ""
        log = log:gsub('\\','\\\\'):gsub('"','\\"')
                 :gsub('\n','\\n'):gsub('\r',''):gsub('\t','\\t')
        http.write('{"log":"' .. log .. '"}')

    elseif action == "check_site" then
        -- Тест доступности домена через curl (механизм StressOzz)
        local domain = http.formvalue("domain") or ""
        -- Санитизация: только безопасные символы домена
        domain = domain:match("^([a-zA-Z0-9%.%-]+)$") or ""
        if domain == "" then
            http.write('{"ok":false,"error":"invalid domain"}')
            return
        end
        -- curl с таймаутом 8 сек, только HTTP код
        local cmd = string.format(
            "curl -s -o /dev/null -w '%%{http_code}' " ..
            "--max-time 8 --connect-timeout 4 " ..
            "-L 'https://%s' 2>/dev/null | tr -d '\\n'",
            domain
        )
        local code = sys.exec(cmd) or ""
        code = code:match("^%s*(%d+)%s*$") or ""
        if code ~= "" and tonumber(code) and tonumber(code) >= 200 and tonumber(code) < 400 then
            http.write(string.format('{"ok":true,"code":%s}', code))
        elseif code ~= "" then
            http.write(string.format('{"ok":false,"code":%s,"error":"HTTP %s"}', code, code))
        else
            http.write('{"ok":false,"error":"no response (blocked or timeout)"}')
        end

    else
        http.status(400, "Bad Request")
        http.write('{"error":"unknown action"}')
    end
end
