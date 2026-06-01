-- zapret_tpws.lua — Настройки TPWS

local fs = require "nixio.fs"
local ZAPRET_CONFIG = "/opt/zapret/config"

local function cfg_get(key)
    if not fs.access(ZAPRET_CONFIG) then return "" end
    local f = io.open(ZAPRET_CONFIG,"r")
    if not f then return "" end
    local result = ""
    for line in f:lines() do
        if not line:match("^%s*#") and not line:match("^%s*$") then
            local k,v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
            if k==key and v then
                v = v:match('^"(.*)"$') or v:match("^'(.*)'$") or v
                result=v; break
            end
        end
    end
    f:close()
    return result
end

local function cfg_set(key, val)
    if not fs.access(ZAPRET_CONFIG) then return false end
    local content = fs.readfile(ZAPRET_CONFIG) or ""
    local newline = key..'="'..tostring(val)..'"'
    local found, out = false, {}
    for line in (content.."\n"):gmatch("([^\n]*)\n") do
        if not line:match("^%s*#") and line:match("^%s*"..key.."%s*=") then
            out[#out+1]=newline; found=true
        else out[#out+1]=line end
    end
    if not found then out[#out+1]=newline end
    while out[#out]=="" do table.remove(out) end
    return fs.writefile(ZAPRET_CONFIG, table.concat(out,"\n").."\n")
end

local function cfg_get_ml(key)
    if not fs.access(ZAPRET_CONFIG) then return "" end
    local content = fs.readfile(ZAPRET_CONFIG) or ""
    local in_block, lines = false, {}
    for line in (content.."\n"):gmatch("([^\n]*)\n") do
        if not in_block then
            local v = line:match('^'..key..'="([^"]*)"$')
            if v then return v end
            if line:match('^'..key..'="') then
                in_block=true
                local after=line:match('^'..key..'="(.*)')
                if after and after~="" then lines[#lines+1]=after end
            end
        else
            if line=='"' then break end
            lines[#lines+1]=line
        end
    end
    while lines[1]=="" do table.remove(lines,1) end
    while #lines>0 and lines[#lines]=="" do table.remove(lines) end
    return table.concat(lines,"\n")
end

local function cfg_set_ml(key, val)
    if not fs.access(ZAPRET_CONFIG) then return false end
    local content = fs.readfile(ZAPRET_CONFIG) or ""
    local result, in_block = {}, false
    for line in (content.."\n"):gmatch("([^\n]*)\n") do
        if not in_block then
            if line:match('^'..key..'=') then
                in_block=true
                if line:match('^'..key..'="[^"]*"$') then in_block=false end
            else result[#result+1]=line end
        else
            if line=='"' then in_block=false end
        end
    end
    result[#result+1]=key..'="'
    for ln in (val.."\n"):gmatch("([^\n]*)\n") do result[#result+1]=ln end
    result[#result+1]='"'
    while result[#result]=="" do table.remove(result) end
    return fs.writefile(ZAPRET_CONFIG, table.concat(result,"\n").."\n")
end

if not fs.access(ZAPRET_CONFIG) then
    f = SimpleForm("zapret_err", "Zapret")
    f.description = "Config not found"
    return f
end

f = SimpleForm("zapret_tpws",
    translate("Настройки TPWS"),
    translate("Манипуляция TCP потоком. Активна при TPWS_ENABLE=1 или включённом SOCKS5 прокси."))

tpws_en = f:field(Flag, "TPWS_ENABLE", translate("Включить TPWS"))
tpws_en.enabled="1"; tpws_en.disabled="0"
function tpws_en.cfgvalue(self,s) return cfg_get("TPWS_ENABLE")=="1" and "1" or "0" end

tpws_ports = f:field(Value, "TPWS_PORTS", translate("Порты TPWS"))
function tpws_ports.cfgvalue(self,s) local v=cfg_get("TPWS_PORTS"); return v~="" and v or "80,443" end

tpws_opt = f:field(TextValue, "TPWS_OPT", translate("TPWS_OPT"),
    translate("Параметры прозрачного прокси. Используйте <HOSTLIST>. Разделяйте цепочки через --new."))
tpws_opt.rows=7
function tpws_opt.cfgvalue(self,s) return cfg_get_ml("TPWS_OPT") end

socks_en = f:field(Flag, "TPWS_SOCKS_ENABLE",
    translate("Включить SOCKS5 прокси"),
    translate("Запускать tpws как SOCKS5 прокси на localhost и LAN. Порт по умолчанию: 987."))
socks_en.enabled="1"; socks_en.disabled="0"
function socks_en.cfgvalue(self,s) return cfg_get("TPWS_SOCKS_ENABLE")=="1" and "1" or "0" end

socks_port = f:field(Value, "TPPORT_SOCKS", translate("Порт SOCKS5"))
socks_port.datatype="port"
function socks_port.cfgvalue(self,s) local v=cfg_get("TPPORT_SOCKS"); return v~="" and v or "987" end

socks_opt = f:field(TextValue, "TPWS_SOCKS_OPT", translate("TPWS_SOCKS_OPT"),
    translate("Параметры SOCKS5 прокси. Синтаксис как у TPWS_OPT."))
socks_opt.rows=7
function socks_opt.cfgvalue(self,s) return cfg_get_ml("TPWS_SOCKS_OPT") end

function f.handle(self, state, data)
    if state == FORM_VALID then
        for _, k in ipairs({"TPWS_ENABLE","TPWS_PORTS","TPWS_SOCKS_ENABLE","TPPORT_SOCKS"}) do
            if data[k]~=nil then cfg_set(k, data[k]) end
        end
        for _, k in ipairs({"TPWS_OPT","TPWS_SOCKS_OPT"}) do
            if data[k]~=nil then
                local v = data[k]:gsub("\r\n","\n"):gsub("\r","\n")
                cfg_set_ml(k, v:match("^%s*(.-)%s*$") or v)
            end
        end
    end
    return true
end

return f
