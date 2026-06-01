-- zapret_lists.lua — Host & IP List Management

local fs  = require "nixio.fs"
local sys = require "luci.sys"
local IPSET_DIR = "/opt/zapret/ipset"

local LISTS = {
    {id="hosts_user",    file=IPSET_DIR.."/zapret-hosts-user.txt",
     title=translate("Пользовательский список хостов"),
     desc=translate("Домены для обхода DPI. По одному на строку. Используется при MODE_FILTER=hostlist.")},
    {id="hosts_exclude", file=IPSET_DIR.."/zapret-hosts-user-exclude.txt",
     title=translate("Хосты исключения"),
     desc=translate("Домены/IP исключённые из обхода. Банки и т.п.")},
    {id="ipban",         file=IPSET_DIR.."/zapret-hosts-user-ipban.txt",
     title=translate("Список заблокированных IP"),
     desc=translate("IP/подсети для ipban ipset. По одному на строку.")},
}

if not fs.access("/opt/zapret") then
    f = SimpleForm("zapret_err", "Zapret")
    f.description = "/opt/zapret not found"
    return f
end

f = SimpleForm("zapret_lists",
    translate("Списки хостов и IP"),
    translate("Активные ipset: zapret, ipban, nozapret, china_ip_route"))

for _, lst in ipairs(LISTS) do
    local lfile = lst.file

    local cnt = f:field(DummyValue, "_cnt_"..lst.id, lst.title)
    cnt.description = lst.desc
    function cnt.cfgvalue(self, section)
        if not fs.access(lfile) then return "file not found" end
        local c = 0
        local fh = io.open(lfile,"r")
        if fh then
            for line in fh:lines() do
                if line:match("[^%s]") and not line:match("^#") then c=c+1 end
            end
            fh:close()
        end
        return c.." entries"
    end

    local txt = f:field(TextValue, "_txt_"..lst.id, translate("Содержимое"))
    txt.rows = 12
    txt.rmempty = true
    function txt.cfgvalue(self, section)
        if not fs.access(lfile) then return "" end
        return fs.readfile(lfile) or ""
    end
    function txt.write(self, section, value)
        local seen, lines = {}, {}
        for line in (value.."\n"):gmatch("([^\r\n]*)\r?\n") do
            line = line:match("^%s*(.-)%s*$") or ""
            if line~="" and not line:match("^#") and not seen[line] then
                seen[line]=true; lines[#lines+1]=line
            end
        end
        table.sort(lines)
        if not fs.access(IPSET_DIR) then fs.mkdir(IPSET_DIR) end
        fs.writefile(lfile, (#lines>0 and table.concat(lines,"\n").."\n" or ""))
    end
end

-- Updater
upd_btn = f:field(DummyValue, "_upd_ui", translate("Обновление списков"))
upd_btn.rawhtml = true
function upd_btn.cfgvalue(self, section)
    local script = nil
    for _, p in ipairs({IPSET_DIR.."/get_config.sh", IPSET_DIR.."/get_lists.sh"}) do
        if fs.access(p,"x") then script=p; break end
    end
    local script_info = script and ("<code>"..script.."</code>") or
        "<span style='color:red'>update script not found</span>"
    return string.format([[
<div style="margin:8px 0">Script: %s</div>
<button type="button" id="zp-upd-btn"
    style="padding:5px 14px;background:#e65100;color:#fff;border:none;border-radius:3px;cursor:pointer;font-weight:bold;"
    %s>Update Lists Now</button>
<div id="zp-upd-wrap" style="display:none;margin-top:10px;">
<pre id="zp-upd-log" style="background:#111;color:#eee;padding:8px;border-radius:3px;font-size:11px;max-height:200px;overflow-y:auto;white-space:pre-wrap;">(waiting...)</pre>
</div>
<script>
(function(){
var btn=document.getElementById('zp-upd-btn');
var wrap=document.getElementById('zp-upd-wrap');
var log=document.getElementById('zp-upd-log');
if(!btn)return;
var timer=null;
function rpcUrl(a){
    var p=window.location.pathname.replace(/\/[^\/]+$/,'/rpc');
    return p+'?action='+a+'&_='+Date.now();
}
function pollLog(){
    var r=new XMLHttpRequest();r.open('GET',rpcUrl('update_log'),true);r.timeout=5000;
    r.onreadystatechange=function(){if(r.readyState!==4||r.status!==200)return;
        try{var d=JSON.parse(r.responseText);if(d.log!==undefined){log.textContent=d.log||'...';log.scrollTop=log.scrollHeight;}}catch(e){}};
    r.send();
}
btn.addEventListener('click',function(){
    btn.disabled=true;wrap.style.display='block';log.textContent='starting...';
    var r=new XMLHttpRequest();r.open('GET',rpcUrl('update_start'),true);r.timeout=8000;
    r.onreadystatechange=function(){if(r.readyState!==4)return;
        if(r.status===200){timer=setInterval(pollLog,2000);setTimeout(function(){clearInterval(timer);btn.disabled=false;},60000);}
        else{log.textContent='HTTP error: '+r.status;btn.disabled=false;}};
    r.send();
});
})();
</script>]], script_info, not script and "disabled" or "")
end

last_log = f:field(DummyValue, "_last_log", translate("Лог последнего обновления"))
last_log.rawhtml = true
function last_log.cfgvalue(self, section)
    if not fs.access("/tmp/zapret_update.log") then
        return "<span style='color:#888;font-size:12px'>(no log yet)</span>"
    end
    local out = sys.exec("tail -10 /tmp/zapret_update.log 2>/dev/null") or ""
    if out=="" then return "<span style='color:#888;font-size:12px'>(empty)</span>" end
    out = out:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")
    return "<pre style='background:#111;color:#eee;padding:8px;border-radius:3px;font-size:11px;max-height:150px;overflow-y:auto;white-space:pre-wrap;'>"..out.."</pre>"
end

function f.handle(self, state, data)
    if state == FORM_VALID then
        for _, lst in ipairs(LISTS) do
            local k = "_txt_"..lst.id
            if data[k] ~= nil then
                local txt_field = nil
                -- find the field and call write
                for _, fld in ipairs(self.fields) do
                    if fld.option == k then txt_field = fld; break end
                end
                if txt_field then txt_field:write(nil, data[k]) end
            end
        end
    end
    return true
end

return f
