local fs  = require "nixio.fs"
local ZAPRET_CONFIG = "/opt/zapret/config"

local function cfg_get(key)
    if not fs.access(ZAPRET_CONFIG) then return "" end
    local fh = io.open(ZAPRET_CONFIG, "r")
    if not fh then return "" end
    local result = ""
    for line in fh:lines() do
        if not line:match("^%s*#") and not line:match("^%s*$") then
            local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
            if k == key and v then
                v = v:match('^"(.*)"$') or v:match("^'(.*)'$") or v
                result = v; break
            end
        end
    end
    fh:close()
    return result
end

local function cfg_set(key, val)
    if not fs.access(ZAPRET_CONFIG) then return false end
    local content = fs.readfile(ZAPRET_CONFIG) or ""
    local newline = key .. '="' .. tostring(val) .. '"'
    local found, out = false, {}
    for line in (content .. "\n"):gmatch("([^\n]*)\n") do
        if not line:match("^%s*#") and line:match("^%s*" .. key .. "%s*=") then
            out[#out+1] = newline; found = true
        else
            out[#out+1] = line
        end
    end
    if not found then out[#out+1] = newline end
    while out[#out] == "" do table.remove(out) end
    return fs.writefile(ZAPRET_CONFIG, table.concat(out, "\n") .. "\n")
end

if not fs.access("/opt/zapret") then
    f = SimpleForm("zapret_err", translate("Zapret — обход DPI"))
    f.description = translate("ERROR: /opt/zapret not found.")
    return f
end

f = SimpleForm("zapret_main",
    translate("Zapret — обход DPI"),
    translate("Конфигурация: /opt/zapret/config. После изменений перезапустите сервис."))

-- ── Статус и управление ──────────────────────────────────────────────────────

status_panel = f:field(DummyValue, "_status", translate("Статус службы"))
status_panel.rawhtml = true
function status_panel.cfgvalue(self, s)
    return [==[
<div id="zp-status-wrap" style="display:flex;align-items:center;gap:14px;flex-wrap:wrap;padding:6px 0">
  <span id="zp-led" style="display:inline-block;width:14px;height:14px;border-radius:50%;
        background:#aaa;box-shadow:0 0 4px #aaa;flex-shrink:0"></span>
  <span id="zp-status-text" style="font-size:14px;font-weight:bold;color:#aaa">Опрос...</span>
  <span id="zp-uptime" style="font-size:12px;color:#888"></span>
</div>
<div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:6px">
  <button type="button" id="zp-btn-start"
    style="padding:6px 16px;background:#388e3c;color:#fff;border:none;border-radius:4px;
           cursor:pointer;font-size:13px;font-weight:bold">▶ Запустить</button>
  <button type="button" id="zp-btn-stop"
    style="padding:6px 16px;background:#c62828;color:#fff;border:none;border-radius:4px;
           cursor:pointer;font-size:13px;font-weight:bold">■ Остановить</button>
  <button type="button" id="zp-btn-restart"
    style="padding:6px 16px;background:#1565c0;color:#fff;border:none;border-radius:4px;
           cursor:pointer;font-size:13px;font-weight:bold">↺ Перезапустить</button>
  <button type="button" id="zp-btn-enable"
    style="padding:6px 16px;background:#546e7a;color:#fff;border:none;border-radius:4px;
           cursor:pointer;font-size:13px;font-weight:bold">✓ Автозапуск: вкл</button>
  <button type="button" id="zp-btn-disable"
    style="padding:6px 16px;background:#546e7a;color:#fff;border:none;border-radius:4px;
           cursor:pointer;font-size:13px;font-weight:bold">✗ Автозапуск: выкл</button>
</div>
<div id="zp-action-msg" style="margin-top:6px;font-size:12px;color:#888;min-height:16px"></div>

<script>(function(){
var rpcBase = window.location.pathname.replace(/\/[^\/]+\/?$/, '/rpc');
var led     = document.getElementById('zp-led');
var stxt    = document.getElementById('zp-status-text');
var uptxt   = document.getElementById('zp-uptime');
var msg     = document.getElementById('zp-action-msg');

function fmtUptime(sec) {
    if (!sec || sec < 1) return '';
    var d = Math.floor(sec/86400), h = Math.floor((sec%86400)/3600),
        m = Math.floor((sec%3600)/60), s = sec%60;
    var parts = [];
    if (d > 0) parts.push(d+'д');
    if (h > 0) parts.push(h+'ч');
    if (m > 0) parts.push(m+'мин');
    if (d === 0) parts.push(s+'с');
    return 'Uptime: ' + parts.join(' ');
}

function updateStatus() {
    XHR.get(rpcBase, {action:'status'}, function(x, d) {
        if (!d) { led.style.background='#aaa'; stxt.style.color='#aaa'; stxt.textContent='Нет связи'; return; }
        if (d.running) {
            led.style.background='#4caf50'; led.style.boxShadow='0 0 8px #4caf50';
            stxt.style.color='#4caf50'; stxt.textContent='Запущен';
            uptxt.textContent = fmtUptime(d.uptime);
        } else {
            led.style.background='#e53935'; led.style.boxShadow='0 0 6px #e53935';
            stxt.style.color='#e53935'; stxt.textContent='Остановлен';
            uptxt.textContent = '';
        }
    });
}

function doAction(action, label) {
    msg.textContent = label + '...';
    ['start','stop','restart','enable','disable'].forEach(function(a){
        var b = document.getElementById('zp-btn-'+a);
        if (b) b.disabled = true;
    });
    XHR.get(rpcBase, {action: action}, function(x, d) {
        ['start','stop','restart','enable','disable'].forEach(function(a){
            var b = document.getElementById('zp-btn-'+a);
            if (b) b.disabled = false;
        });
        if (d && d.ok) {
            msg.style.color = '#4caf50';
            msg.textContent = label + ': выполнено';
        } else {
            msg.style.color = '#e53935';
            msg.textContent = label + ': ошибка';
        }
        setTimeout(updateStatus, 1500);
    });
}

document.getElementById('zp-btn-start')  .addEventListener('click', function(){ doAction('start',   'Запуск');       });
document.getElementById('zp-btn-stop')   .addEventListener('click', function(){ doAction('stop',    'Остановка');    });
document.getElementById('zp-btn-restart').addEventListener('click', function(){ doAction('restart', 'Перезапуск');   });
document.getElementById('zp-btn-enable') .addEventListener('click', function(){ doAction('enable',  'Автозапуск вкл'); });
document.getElementById('zp-btn-disable').addEventListener('click', function(){ doAction('disable', 'Автозапуск выкл'); });

updateStatus();
setInterval(updateStatus, 5000);
})();</script>
]==]
end

-- ── Параметры конфига ────────────────────────────────────────────────────────

nfqws_en = f:field(Flag, "NFQWS_ENABLE", translate("Включить NFQWS"),
    translate("Обход DPI на уровне пакетов через NFQUEUE. Рекомендуется."))
nfqws_en.enabled = "1"; nfqws_en.disabled = "0"
function nfqws_en.cfgvalue(self, s) return cfg_get("NFQWS_ENABLE") == "1" and "1" or "0" end

tpws_en = f:field(Flag, "TPWS_ENABLE", translate("Включить TPWS"),
    translate("Манипуляция TCP потоком. Альтернатива NFQWS."))
tpws_en.enabled = "1"; tpws_en.disabled = "0"
function tpws_en.cfgvalue(self, s) return cfg_get("TPWS_ENABLE") == "1" and "1" or "0" end

socks_en = f:field(Flag, "TPWS_SOCKS_ENABLE", translate("Включить SOCKS5 прокси"))
socks_en.enabled = "1"; socks_en.disabled = "0"
function socks_en.cfgvalue(self, s) return cfg_get("TPWS_SOCKS_ENABLE") == "1" and "1" or "0" end

tpport = f:field(Value, "TPPORT_SOCKS", translate("Порт SOCKS5"))
tpport.datatype = "port"
function tpport.cfgvalue(self, s) local v = cfg_get("TPPORT_SOCKS"); return v ~= "" and v or "987" end

mfilter = f:field(ListValue, "MODE_FILTER", translate("Режим фильтрации"))
mfilter:value("none",         translate("none — bypass all traffic"))
mfilter:value("ipset",        translate("ipset — by IP set"))
mfilter:value("hostlist",     translate("hostlist — by domain list"))
mfilter:value("autohostlist", translate("autohostlist — auto-learn"))
function mfilter.cfgvalue(self, s) local v = cfg_get("MODE_FILTER"); return v ~= "" and v or "none" end

ports_tcp = f:field(Value, "NFQWS_PORTS_TCP", translate("TCP порты NFQWS"))
function ports_tcp.cfgvalue(self, s) local v = cfg_get("NFQWS_PORTS_TCP"); return v ~= "" and v or "80,443" end

ports_udp = f:field(Value, "NFQWS_PORTS_UDP", translate("UDP порты NFQWS"),
    translate("443 = обход QUIC"))
function ports_udp.cfgvalue(self, s) local v = cfg_get("NFQWS_PORTS_UDP"); return v ~= "" and v or "443" end

flowoff = f:field(ListValue, "FLOWOFFLOAD", translate("Flow Offload"))
flowoff:value("donttouch", translate("donttouch (recommended for NSS/SFE)"))
flowoff:value("none",      translate("none — disable offload"))
flowoff:value("software",  translate("software offload"))
flowoff:value("hardware",  translate("hardware offload"))
function flowoff.cfgvalue(self, s) local v = cfg_get("FLOWOFFLOAD"); return v ~= "" and v or "donttouch" end

olanv = f:field(Value, "OPENWRT_LAN", translate("LAN интерфейс(ы)"),
    translate("Через пробел. По умолчанию: lan"))
function olanv.cfgvalue(self, s) local v = cfg_get("OPENWRT_LAN"); return v ~= "" and v or "lan" end

dis6 = f:field(Flag, "DISABLE_IPV6", translate("Отключить обработку IPv6"))
dis6.enabled = "1"; dis6.disabled = "0"
function dis6.cfgvalue(self, s) return cfg_get("DISABLE_IPV6") == "1" and "1" or "0" end

dmark = f:field(Value, "DESYNC_MARK", translate("Метка фаервола (DESYNC_MARK)"),
    translate("Hex метка nfqws. По умолчанию 0x40000000. OpenClash использует 0x162 — конфликтов нет."))
function dmark.cfgvalue(self, s) local v = cfg_get("DESYNC_MARK"); return v ~= "" and v or "0x40000000" end

dmarkp = f:field(Value, "DESYNC_MARK_POSTNAT", translate("Метка фаервола POSTNAT"))
function dmarkp.cfgvalue(self, s) local v = cfg_get("DESYNC_MARK_POSTNAT"); return v ~= "" and v or "0x20000000" end

wsuser = f:field(Value, "WS_USER", translate("Запускать демоны от пользователя"))
function wsuser.cfgvalue(self, s) local v = cfg_get("WS_USER"); return v ~= "" and v or "daemon" end

fwtype = f:field(ListValue, "FWTYPE", translate("Тип фаервола"),
    translate("Используется iptables/fw3. Не менять."))
fwtype:value("iptables", "iptables (current — fw3)")
fwtype:value("nftables", "nftables (fw4)")
function fwtype.cfgvalue(self, s) local v = cfg_get("FWTYPE"); return v ~= "" and v or "iptables" end

function f.handle(self, state, data)
    if state == FORM_VALID then
        for _, k in ipairs({"NFQWS_ENABLE","TPWS_ENABLE","TPWS_SOCKS_ENABLE",
                             "TPPORT_SOCKS","MODE_FILTER","NFQWS_PORTS_TCP",
                             "NFQWS_PORTS_UDP","FLOWOFFLOAD","OPENWRT_LAN",
                             "DISABLE_IPV6","DESYNC_MARK","DESYNC_MARK_POSTNAT",
                             "WS_USER","FWTYPE"}) do
            if data[k] ~= nil then cfg_set(k, data[k]) end
        end
    end
    return true
end

return f
