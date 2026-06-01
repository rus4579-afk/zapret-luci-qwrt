-- zapret_nfqws.lua — Стратегии NFQWS

local fs = require "nixio.fs"
local ZAPRET_CONFIG = "/opt/zapret/config"

local function cfg_get_ml(key)
    if not fs.access(ZAPRET_CONFIG) then return "" end
    local content = fs.readfile(ZAPRET_CONFIG) or ""
    local in_block, lines = false, {}
    for line in (content.."\n"):gmatch("([^\n]*)\n") do
        if not in_block then
            local v = line:match('^'..key..'="([^"]*)"$')
            if v then return v end
            if line:match('^'..key..'="') then
                in_block = true
                local after = line:match('^'..key..'="(.*)')
                if after and after ~= "" then lines[#lines+1] = after end
            end
        else
            if line == '"' then break end
            lines[#lines+1] = line
        end
    end
    while lines[1] == "" do table.remove(lines,1) end
    while #lines>0 and lines[#lines]=="" do table.remove(lines) end
    return table.concat(lines, "\n")
end

local function cfg_set_ml(key, val)
    if not fs.access(ZAPRET_CONFIG) then return false end
    local content = fs.readfile(ZAPRET_CONFIG) or ""
    local result, in_block = {}, false
    for line in (content.."\n"):gmatch("([^\n]*)\n") do
        if not in_block then
            if line:match('^'..key..'=') then
                in_block = true
                if line:match('^'..key..'="[^"]*"$') then in_block = false end
            else
                result[#result+1] = line
            end
        else
            if line == '"' then in_block = false end
        end
    end
    result[#result+1] = key..'="'
    for ln in (val.."\n"):gmatch("([^\n]*)\n") do result[#result+1] = ln end
    result[#result+1] = '"'
    while result[#result]=="" do table.remove(result) end
    return fs.writefile(ZAPRET_CONFIG, table.concat(result,"\n").."\n")
end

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
                result = v; break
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

if not fs.access(ZAPRET_CONFIG) then
    f = SimpleForm("zapret_err", "Zapret")
    f.description = "Config not found: "..ZAPRET_CONFIG
    return f
end

f = SimpleForm("zapret_nfqws",
    translate("Стратегии NFQWS"),
    translate("Редактирование NFQWS_OPT. Используйте <HOSTLIST>. Разделяйте стратегии через --new."))

-- NFQWS_OPT textarea
nfqws_opt = f:field(TextValue, "NFQWS_OPT", translate("NFQWS_OPT"))
nfqws_opt.rows = 10
nfqws_opt.rmempty = false
function nfqws_opt.cfgvalue(self, s) return cfg_get_ml("NFQWS_OPT") end

-- DESYNC_MARK
dmark = f:field(Value, "DESYNC_MARK", translate("DESYNC_MARK"),
    translate("Hex метка nfqws. По умолчанию: 0x40000000"))
function dmark.cfgvalue(self, s) local v=cfg_get("DESYNC_MARK"); return v~="" and v or "0x40000000" end

-- AUTOHOSTLIST params
ahl_retrans = f:field(Value, "AUTOHOSTLIST_RETRANS_THRESHOLD",
    translate("Порог повторных передач"))
ahl_retrans.datatype = "range(1,10)"
function ahl_retrans.cfgvalue(self, s) local v=cfg_get("AUTOHOSTLIST_RETRANS_THRESHOLD"); return v~="" and v or "3" end

ahl_fail = f:field(Value, "AUTOHOSTLIST_FAIL_THRESHOLD",
    translate("Порог отказов автохостлиста"))
ahl_fail.datatype = "range(1,10)"
function ahl_fail.cfgvalue(self, s) local v=cfg_get("AUTOHOSTLIST_FAIL_THRESHOLD"); return v~="" and v or "3" end

ahl_time = f:field(Value, "AUTOHOSTLIST_FAIL_TIME",
    translate("Окно отказов автохостлиста (сек.)"))
ahl_time.datatype = "range(10,300)"
function ahl_time.cfgvalue(self, s) local v=cfg_get("AUTOHOSTLIST_FAIL_TIME"); return v~="" and v or "60" end

ahl_dbg = f:field(Flag, "AUTOHOSTLIST_DEBUGLOG", translate("Лог отладки автохостлиста"))
ahl_dbg.enabled="1"; ahl_dbg.disabled="0"
function ahl_dbg.cfgvalue(self, s) return cfg_get("AUTOHOSTLIST_DEBUGLOG")=="1" and "1" or "0" end

function f.handle(self, state, data)
    if state == FORM_VALID then
        if data.NFQWS_OPT ~= nil then
            local v = data.NFQWS_OPT:gsub("\r\n","\n"):gsub("\r","\n")
            v = v:match("^%s*(.-)%s*$") or v
            cfg_set_ml("NFQWS_OPT", v)
        end
        for _, k in ipairs({"DESYNC_MARK","AUTOHOSTLIST_RETRANS_THRESHOLD",
                             "AUTOHOSTLIST_FAIL_THRESHOLD","AUTOHOSTLIST_FAIL_TIME",
                             "AUTOHOSTLIST_DEBUGLOG"}) do
            if data[k] ~= nil then cfg_set(k, data[k]) end
        end
    end
    return true
end

return f
