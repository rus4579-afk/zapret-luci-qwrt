-- zapret_strategies.lua — полный набор стратегий
-- Источники:
--   Flowseal/zapret-discord-youtube: general, general(ALT)-(ALT12),
--     SIMPLE FAKE, SIMPLE FAKE ALT/ALT2, FAKE TLS AUTO, FAKE TLS AUTO ALT/ALT2/ALT3
--   StressOzz/Zapret-Manager: v1-v9, Discord, Games
--   StressOzz/Zapret-Manager Strategies_For_Youtube.md: Yv01-Yv25
-- Конвертация из Windows BAT:
--   %BIN%file.bin → /opt/zapret/files/fake/file.bin
--   %LISTS%list-general.txt → /opt/zapret/ipset/zapret-hosts-user.txt
--   %LISTS%list-exclude.txt → /opt/zapret/ipset/zapret-hosts-user-exclude.txt
--   %LISTS%list-google.txt  → /opt/zapret/ipset/zapret-hosts-google.txt
--   --ipset-exclude убран (управляется через ipset nozapret в init.d)
--   --wf-tcp/udp → NFQWS_PORTS_TCP/UDP

local fs  = require "nixio.fs"
local sys = require "luci.sys"
local CFG  = "/opt/zapret/config"
local F    = "/opt/zapret/files/fake"
local I    = "/opt/zapret/ipset"
-- Хостлисты
local HL   = I.."/zapret-hosts-user.txt"       -- общий пользовательский список
local HLE  = I.."/zapret-hosts-user-exclude.txt" -- список исключений
local HLG  = I.."/zapret-hosts-google.txt"     -- Google/YouTube

local function apply(opt, tcp, udp)
    if not fs.access(CFG) then return false end
    fs.writefile(CFG..".bak.strategy", fs.readfile(CFG) or "")
    local c = fs.readfile(CFG) or ""
    -- Удаляем старый NFQWS_OPT блок
    local r, ib = {}, false
    for line in (c.."\n"):gmatch("([^\n]*)\n") do
        if not ib then
            if line:match("^NFQWS_OPT=") then
                ib = true
                if line:match('^NFQWS_OPT="[^"]*"$') then ib = false end
            else r[#r+1] = line end
        else
            if line == '"' then ib = false end
        end
    end
    r[#r+1] = 'NFQWS_OPT="'
    for ln in (opt.."\n"):gmatch("([^\n]*)\n") do r[#r+1] = ln end
    r[#r+1] = '"'
    while r[#r] == "" do table.remove(r) end
    fs.writefile(CFG, table.concat(r,"\n").."\n")
    -- Обновляем порты
    local function sk(k, v)
        local c2 = fs.readfile(CFG) or ""
        local nl = k.."="..v
        local fd, o = false, {}
        for line in (c2.."\n"):gmatch("([^\n]*)\n") do
            if not line:match("^%s*#") and line:match("^%s*"..k.."%s*=") then
                o[#o+1] = nl; fd = true
            else o[#o+1] = line end
        end
        if not fd then o[#o+1] = nl end
        while o[#o] == "" do table.remove(o) end
        fs.writefile(CFG, table.concat(o,"\n").."\n")
    end
    sk("NFQWS_PORTS_TCP", tcp)
    sk("NFQWS_PORTS_UDP", udp)
    return true
end

-- Общие блоки для Flowseal стратегий (повторяются во всех ALT)
-- UDP 443 QUIC блок
local F_UDP443 = "--filter-udp=443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"
local F_UDP443_11 = "--filter-udp=443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=11 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"
-- Discord RTC UDP блок (с dbankcloud)
local F_DISC = "--filter-udp=19294-19344,50000-50100 --filter-l7=discord,stun --dpi-desync=fake --dpi-desync-fake-discord="..F.."/quic_initial_dbankcloud_ru.bin --dpi-desync-fake-stun="..F.."/quic_initial_dbankcloud_ru.bin --dpi-desync-repeats=6"
-- Общие порты для Flowseal
local F_TCP = "80,443,2053,2083,2087,2096,8443"
local F_UDP = "443,19294-19344,50000-50100"

local S = {

-- ============================================================
-- FLOWSEAL general (базовая)
-- ============================================================
{id="fs_general", name="[Flowseal] general — multisplit seqovl 681",
desc="Базовая стратегия. Discord TCP через multisplit seqovl, YouTube через hostlist-google, общий трафик через hostlist.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=multisplit --dpi-desync-split-seqovl=568 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_4pda_to.bin"},

-- ============================================================
-- FLOWSEAL general (ALT) — fakedsplit + ts
-- ============================================================
{id="fs_alt", name="[Flowseal] ALT — fakedsplit + ts fooling",
desc="Discord/YouTube через fakedsplit с ts fooling. Общий трафик через fakedsplit + stun/max_ru fake.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,fakedsplit --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fakedsplit-pattern=0x00 --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,fakedsplit --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fakedsplit-pattern=0x00 --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,fakedsplit --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fakedsplit-pattern=0x00 --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL general ALT2 — multisplit seqovl 652
-- ============================================================
{id="fs_alt2", name="[Flowseal] ALT2 — multisplit seqovl 652",
desc="Discord/YouTube/общий трафик через multisplit seqovl=652, split-pos=2.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=multisplit --dpi-desync-split-seqovl=652 --dpi-desync-split-pos=2 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=multisplit --dpi-desync-split-seqovl=652 --dpi-desync-split-pos=2 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=multisplit --dpi-desync-split-seqovl=652 --dpi-desync-split-pos=2 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin"},

-- ============================================================
-- FLOWSEAL general ALT3 — fake+hostfakesplit, TLS auto SNI
-- ============================================================
{id="fs_alt3", name="[Flowseal] ALT3 — fake+hostfakesplit, SNI auto",
desc="Discord/YouTube через fake+hostfakesplit с автоподстановкой SNI google. Общий через ya.ru SNI.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,hostfakesplit --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-hostfakesplit-mod=host=www.google.com,altorder=1 --dpi-desync-fooling=ts --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,hostfakesplit --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-hostfakesplit-mod=host=www.google.com,altorder=1 --dpi-desync-fooling=ts --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,hostfakesplit --dpi-desync-fake-tls-mod=rnd,dupsid,sni=ya.ru --dpi-desync-hostfakesplit-mod=host=ya.ru,altorder=1 --dpi-desync-fooling=ts --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL general ALT4 — fake+multisplit + badseq
-- ============================================================
{id="fs_alt4", name="[Flowseal] ALT4 — fake+multisplit, badseq increment=1000",
desc="Мощная стратегия: fake TLS google + multisplit с badseq=1000. Для всех портов.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,multisplit --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=1000 --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,multisplit --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=1000 --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,multisplit --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=1000 --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL general ALT6 — multisplit seqovl 681 (как ALT9 но без hostfakesplit)
-- ============================================================
{id="fs_alt6", name="[Flowseal] ALT6 — multisplit seqovl 681, все порты",
desc="Простой multisplit с seqovl=681 для всех портов. Без fake TLS.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin"},

-- ============================================================
-- FLOWSEAL general ALT7 — multisplit sniext+1 seqovl 679
-- ============================================================
{id="fs_alt7", name="[Flowseal] ALT7 — multisplit sniext+1, seqovl 679",
desc="Разбивка по SNI extension+1 с seqovl=679. Discord/YouTube/общий унифицированы.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=multisplit --dpi-desync-split-pos=2,sniext+1 --dpi-desync-split-seqovl=679 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=multisplit --dpi-desync-split-pos=2,sniext+1 --dpi-desync-split-seqovl=679 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=multisplit --dpi-desync-split-pos=2,sniext+1 --dpi-desync-split-seqovl=679 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin"},

-- ============================================================
-- FLOWSEAL general ALT8 — fake + badseq increment=2
-- ============================================================
{id="fs_alt8", name="[Flowseal] ALT8 — fake, badseq increment=2, fake-tls-mod=none",
desc="Простой fake без TLS модификации + badseq=2. Минималистичная стратегия.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake --dpi-desync-fake-tls-mod=none --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake --dpi-desync-fake-tls-mod=none --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-fake-tls-mod=none --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL general ALT9 — hostfakesplit + ts (ТЕКУЩАЯ РАБОЧАЯ)
-- ============================================================
{id="fs_alt9", name="[Flowseal] ALT9 — hostfakesplit + ts ★",
desc="TCP discord.media через hostfakesplit+ts. YouTube через hostlist-google.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
"--filter-udp=19294-19344,50000-50100 --filter-l7=discord,stun --dpi-desync=fake --dpi-desync-fake-discord="..F.."/quic_initial_dbankcloud_ru.bin --dpi-desync-fake-stun="..F.."/quic_initial_dbankcloud_ru.bin --dpi-desync-repeats=6 --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=hostfakesplit --dpi-desync-repeats=4 --dpi-desync-fooling=ts --dpi-desync-hostfakesplit-mod=host=www.google.com --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=hostfakesplit --dpi-desync-repeats=4 --dpi-desync-fooling=ts --dpi-desync-hostfakesplit-mod=host=www.google.com --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=hostfakesplit --dpi-desync-repeats=4 --dpi-desync-fooling=ts,md5sig --dpi-desync-hostfakesplit-mod=host=ozon.ru"},

-- ============================================================
-- FLOWSEAL general ALT10 — fake + ts, fake-tls=stun+4pda+max
-- ============================================================
{id="fs_alt10", name="[Flowseal] ALT10 — fake + ts, 3x fake-tls",
desc="Fake с тройным TLS (stun+4pda+max_ru) для HTTP, ts fooling для Discord/YouTube.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=none --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_4pda_to.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL general ALT11 — fake+multisplit seqovl 681, ts, repeats=8
-- ============================================================
{id="fs_alt11", name="[Flowseal] ALT11 — fake+multisplit seqovl 681, ts, repeats=8",
desc="Мощная стратегия: multisplit+fake с seqovl=681, repeats=8, ts fooling. UDP 443 с repeats=11.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443_11.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=664 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_max_ru.bin --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_max_ru.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL general ALT12 — ALT11 + hostfakesplit для YouTube
-- ============================================================
{id="fs_alt12", name="[Flowseal] ALT12 — ALT11 + hostfakesplit для YouTube",
desc="Как ALT11 но YouTube через hostfakesplit вместо multisplit. Discord через multisplit seqovl.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443_11.." --new\n"..
"--filter-udp=19294-19344,50000-50100 --filter-l7=discord,stun --dpi-desync=fake --dpi-desync-fake-discord="..F.."/stun.bin --dpi-desync-fake-discord="..F.."/quic_initial_dbankcloud_ru.bin --dpi-desync-fake-stun="..F.."/quic_initial_dbankcloud_ru.bin --dpi-desync-repeats=3 --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=hostfakesplit --dpi-desync-fooling=ts --dpi-desync-hostfakesplit-mod=host=www.google.com --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=664 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_max_ru.bin --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_max_ru.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL SIMPLE FAKE — ts + fake TLS google
-- ============================================================
{id="fs_simple_fake", name="[Flowseal] SIMPLE FAKE — fake + ts",
desc="Простая стратегия: fake TLS с ts fooling. Без сложных разбивок.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL SIMPLE FAKE ALT — fake + badseq
-- ============================================================
{id="fs_simple_fake_alt", name="[Flowseal] SIMPLE FAKE ALT — fake + badseq increment=2",
desc="Простой fake с badseq=2. Вариант для провайдеров где ts не работает.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL SIMPLE FAKE ALT2 — fake + ts + stun+max_ru
-- ============================================================
{id="fs_simple_fake_alt2", name="[Flowseal] SIMPLE FAKE ALT2 — fake + ts + stun+max_ru",
desc="Fake с ts + stun/max_ru fake для HTTP. Вариация SIMPLE FAKE.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_max_ru.bin --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL FAKE TLS AUTO — multidisorder + fake TLS auto SNI
-- ============================================================
{id="fs_fake_tls_auto", name="[Flowseal] FAKE TLS AUTO — multidisorder + auto SNI",
desc="Автоматическая подстановка SNI google + multidisorder. Сильная для продвинутого DPI.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443_11.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,multidisorder --dpi-desync-split-pos=1,midsld --dpi-desync-repeats=11 --dpi-desync-fooling=badseq --dpi-desync-fake-tls=0x00000000 --dpi-desync-fake-tls=! --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,multidisorder --dpi-desync-split-pos=1,midsld --dpi-desync-repeats=11 --dpi-desync-fooling=badseq --dpi-desync-fake-tls=0x00000000 --dpi-desync-fake-tls=! --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,multidisorder --dpi-desync-split-pos=1,midsld --dpi-desync-repeats=11 --dpi-desync-fooling=badseq --dpi-desync-fake-tls=0x00000000 --dpi-desync-fake-tls=! --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL FAKE TLS AUTO ALT — fakedsplit + auto SNI
-- ============================================================
{id="fs_fake_tls_auto_alt", name="[Flowseal] FAKE TLS AUTO ALT — fakedsplit + auto SNI",
desc="fakedsplit split-pos=1 с auto SNI google + badseq=2, repeats=8.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443_11.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,fakedsplit --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync-repeats=8 --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,fakedsplit --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync-repeats=8 --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,fakedsplit --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync-repeats=8 --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL FAKE TLS AUTO ALT2 — multisplit seqovl 681 + auto SNI + badseq 10M
-- ============================================================
{id="fs_fake_tls_auto_alt2", name="[Flowseal] FAKE TLS AUTO ALT2 — multisplit + auto SNI + badseq=10M",
desc="Multisplit seqovl=681 с автоматическим SNI и badseq=10000000. Экстремальный вариант.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443_11.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=10000000 --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=10000000 --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=10000000 --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- FLOWSEAL FAKE TLS AUTO ALT3 — multisplit + auto SNI + ts
-- ============================================================
{id="fs_fake_tls_auto_alt3", name="[Flowseal] FAKE TLS AUTO ALT3 — multisplit + auto SNI + ts",
desc="Как ALT2 но с ts fooling вместо badseq. Работает на роутерах где ts включён.",
tcp=F_TCP, udp=F_UDP,
opt=F_UDP443_11.." --new\n"..
F_DISC.." --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new\n"..
"--filter-tcp=80,443 --hostlist="..HL.." --hostlist-exclude="..HLE.." --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-fake-http="..F.."/tls_clienthello_max_ru.bin"},

-- ============================================================
-- STRESSOZZ v1
-- ============================================================
{id="sz_v1", name="[StressOzz] v1 — split2 seqovl 681 + stun",
desc="Простая стратегия: split2 + seqovl=681 с stun.bin паттерном. Только TCP 443.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=split2 --dpi-desync-split-seqovl=681 --dpi-desync-split-seqovl-pattern="..F.."/stun.bin --new\n"..
"--filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=4 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"},

-- ============================================================
-- STRESSOZZ v2
-- ============================================================
{id="sz_v2", name="[StressOzz] v2 — fake+fakeddisorder, TLS google fonts",
desc="Fake TLS google+fonts + fakeddisorder. seqovl=336 с TLS gosuslugi паттерном. badseq+badsum.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=fake,fakeddisorder --dpi-desync-split-pos=10,midsld --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=fonts.google.com --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls-mod=none --dpi-desync-fakedsplit-pattern="..F.."/tls_clienthello_vk_com.bin --dpi-desync-split-seqovl=336 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_gosuslugi_ru.bin --dpi-desync-fooling=badseq,badsum --dpi-desync-badseq-increment=0 --new\n"..
"--filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=4 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"},

-- ============================================================
-- STRESSOZZ v3
-- ============================================================
{id="sz_v3", name="[StressOzz] v3 — fake+fakeddisorder, TLS ok.ru (t2)",
desc="Как v2 но TLS ok.ru в fake пакете (t2.bin = sberbank TLS). Альтернатива для других провайдеров.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=fake,fakeddisorder --dpi-desync-split-pos=10,midsld --dpi-desync-fake-tls="..F.."/t2.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=m.ok.ru --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls-mod=none --dpi-desync-fakedsplit-pattern="..F.."/tls_clienthello_vk_com.bin --dpi-desync-split-seqovl=336 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_gosuslugi_ru.bin --dpi-desync-fooling=badseq,badsum --dpi-desync-badseq-increment=0 --new\n"..
"--filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=4 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"},

-- ============================================================
-- STRESSOZZ v4
-- ============================================================
{id="sz_v4", name="[StressOzz] v4 — YouTube+общий, fake+multisplit seqovl 2108/582",
desc="Двойная: YouTube через Google hostlist (seqovl=2108), остальные через exclude (seqovl=582+stun).",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multisplit --dpi-desync-split-pos=2,sld --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=google.com --dpi-desync-split-seqovl=2108 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badseq --new\n"..
"--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=multisplit --dpi-desync-split-seqovl=582 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/stun.bin --new\n"..
"--filter-udp=443 --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=4 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"},

-- ============================================================
-- STRESSOZZ v5
-- ============================================================
{id="sz_v5", name="[StressOzz] v5 — fake+fakeddisorder, TLS stun fake",
desc="fake с stun.bin в TLS + fakeddisorder. badseq+badsum. Для провайдеров где v2/v3 не работают.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=fake,fakeddisorder --dpi-desync-split-pos=1 --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls-mod=none --dpi-desync-fakedsplit-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badseq,badsum --dpi-desync-badseq-increment=0 --new\n"..
"--filter-udp=443 --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"},

-- ============================================================
-- STRESSOZZ v6
-- ============================================================
{id="sz_v6", name="[StressOzz] v6 — YouTube multisplit sniext + hostfakesplit 2gis",
desc="YouTube через multisplit sniext+1. Остальные через hostfakesplit с хостом i2.photo.2gis.com.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multisplit --dpi-desync-split-pos=1,sniext+1 --dpi-desync-split-seqovl=1 --new\n"..
"--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=hostfakesplit --dpi-desync-hostfakesplit-mod=host=i2.photo.2gis.com --dpi-desync-hostfakesplit-midhost=host-2 --dpi-desync-split-seqovl=726 --dpi-desync-fooling=badsum,badseq --dpi-desync-badseq-increment=0"},

-- ============================================================
-- STRESSOZZ v7
-- ============================================================
{id="sz_v7", name="[StressOzz] v7 — YouTube+общий, fake+multisplit, repeats=6",
desc="YouTube через Google hostlist (seqovl=620, ggpht SNI). Остальные через fake+multisplit+stun (seqovl=654).",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multisplit --dpi-desync-split-pos=2,sld --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=ggpht.com --dpi-desync-repeats=6 --dpi-desync-split-seqovl=620 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badsum,badseq --new\n"..
"--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=654 --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq,badsum --dpi-desync-repeats=6 --dpi-desync-split-seqovl-pattern="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-badseq-increment=0"},

-- ============================================================
-- STRESSOZZ v8
-- ============================================================
{id="sz_v8", name="[StressOzz] v8 — YouTube+общий, ggpht + fake ts + 4pda.bin",
desc="YouTube через ggpht SNI. Остальные через fake+ts+4pda.bin. Использует 4pda.bin файл.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multisplit --dpi-desync-split-pos=2,sld --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=ggpht.com --dpi-desync-split-seqovl=620 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badsum,badseq --new\n"..
"--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-fooling=ts --dpi-desync-fake-tls="..F.."/tls_clienthello_4pda_to.bin --dpi-desync-fake-tls-mod=none"},

-- ============================================================
-- STRESSOZZ v9
-- ============================================================
{id="sz_v9", name="[StressOzz] v9 — hostfakesplit + badseq, хост mapgl.2gis.com",
desc="Простая стратегия: hostfakesplit с хостом mapgl.2gis.com + badseq+badsum.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist-exclude="..HLE.." --dpi-desync=hostfakesplit --dpi-desync-fooling=badseq,badsum --dpi-desync-hostfakesplit-mod=host=mapgl.2gis.com --dpi-desync-badseq-increment=0"},

-- ============================================================
-- STRESSOZZ Discord
-- ============================================================
{id="sz_discord", name="[StressOzz] Discord — UDP RTC + TCP discord.media",
desc="Специализированная стратегия для Discord. UDP 19294-50100 (RTC), TCP 2096/8443 (voice через HTTPS). Добавлять к существующей стратегии.",
tcp="80,443,2053,2083,2087,2096,8443", udp="443,19294-19344,50000-50100",
opt="--filter-udp=19294-19344,50000-50100 --filter-l7=discord,stun --dpi-desync=fake --dpi-desync-repeats=6 --new\n"..
"--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media --dpi-desync=multisplit --dpi-desync-split-seqovl=652 --dpi-desync-split-pos=2 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --dpi-desync=fake,multisplit --dpi-desync-split-pos=method+2 --dpi-desync-fooling=md5sig --hostlist="..HL.." --hostlist-exclude="..HLE},

-- ============================================================
-- STRESSOZZ Games
-- ============================================================
{id="sz_games", name="[StressOzz] Games — UDP 1024-65535 fake cutoff=d2",
desc="Стратегия для игр: UDP 1024-65535 с fake + dpi-desync-cutoff=d2 + any-protocol. Добавить к текущей стратегии.",
tcp="80,443", udp="443,1024-65535",
opt="--filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin --hostlist="..HL.." --hostlist-exclude="..HLE.." --new\n"..
"--filter-udp=1024-65535 --dpi-desync=fake --dpi-desync-cutoff=d2 --dpi-desync-any-protocol=1 --dpi-desync-fake-unknown-udp="..F.."/quic_initial_www_google_com.bin --new\n"..
"--filter-tcp=80,443 --dpi-desync=fake,multisplit --dpi-desync-split-pos=method+2 --dpi-desync-fooling=md5sig --hostlist="..HL.." --hostlist-exclude="..HLE},

-- ============================================================
-- YOUTUBE Yv01-Yv25
-- ============================================================
{id="yt_yv01", name="[YouTube] Yv01 — multisplit seqovl 681, ip-id=zero",
desc="ip-id=zero + multisplit seqovl=681. Только TCP 443, только google hostlist.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin"},

{id="yt_yv02", name="[YouTube] Yv02 — multisplit sniext+1, seqovl=1",
desc="Разбивка по SNI extension+1. Очень простая.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multisplit --dpi-desync-split-pos=1,sniext+1 --dpi-desync-split-seqovl=1"},

{id="yt_yv03", name="[YouTube] Yv03 — fake+multisplit, TLS ggpht, seqovl=620",
desc="fake TLS с ggpht SNI + multisplit seqovl=620. badsum+badseq fooling.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multisplit --dpi-desync-split-pos=2,sld --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=ggpht.com --dpi-desync-split-seqovl=620 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badsum,badseq"},

{id="yt_yv04", name="[YouTube] Yv04 — split2 seqovl=681",
desc="split2 с seqovl=681 и TLS google паттерном.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=split2 --dpi-desync-split-seqovl=681 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin"},

{id="yt_yv05", name="[YouTube] Yv05 — fake+fakeddisorder, TLS google fonts",
desc="fake TLS google fonts + fakeddisorder. seqovl=336 с TLS gosuslugi паттерном.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,fakeddisorder --dpi-desync-split-pos=10,midsld --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=fonts.google.com --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls-mod=none --dpi-desync-fakedsplit-pattern="..F.."/tls_clienthello_vk_com.bin --dpi-desync-split-seqovl=336 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_gosuslugi_ru.bin --dpi-desync-fooling=badseq,badsum --dpi-desync-badseq-increment=0"},

{id="yt_yv06", name="[YouTube] Yv06 — multidisorder, 7,sld+1, autottl",
desc="multidisorder split-pos=7,sld+1 + autottl 2:2-12. TLS google fake.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multidisorder --dpi-desync-split-pos=7,sld+1 --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-fooling=badseq --dpi-desync-autottl 2:2-12"},

{id="yt_yv07", name="[YouTube] Yv07 — multidisorder, 1,midsld,endhost-1, md5sig",
desc="multidisorder с тройной позицией split. repeats=2, md5sig fooling.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multidisorder --dpi-desync-split-pos=1,midsld,endhost-1 --dpi-desync-repeats=2 --dpi-desync-fooling=md5sig --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com"},

{id="yt_yv08", name="[YouTube] Yv08 — fake+multisplit, fake-tls=0+auto, midsld",
desc="Нулевой TLS fake + автоматический TLS + multisplit midsld. repeats=2, badseq.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multisplit --dpi-desync-fake-tls=0x00000000 --dpi-desync-fake-tls=! --dpi-desync-split-pos=1,midsld --dpi-desync-repeats=2 --dpi-desync-fooling=badseq --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com"},

{id="yt_yv09", name="[YouTube] Yv09 — multidisorder, badseq increment=2, repeats=6",
desc="multidisorder split-pos=1,midsld + badseq=2, repeats=6. Без fake TLS файлов.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync-repeats=6 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=2 --dpi-desync=multidisorder --dpi-desync-split-pos=1,midsld --dpi-desync-fake-quic="..F.."/quic_initial_www_google_com.bin"},

{id="yt_yv10", name="[YouTube] Yv10 — multisplit 1,2 seqovl=4",
desc="multisplit с двумя позициями (1,2) и очень маленьким seqovl=4.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multisplit --dpi-desync-split-pos=1,2 --dpi-desync-split-seqovl=4 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com"},

{id="yt_yv11", name="[YouTube] Yv11 — multidisorder, 5 позиций",
desc="multidisorder с множественными позициями: 2,5,105,host+5,sld-1,endsld-5,endsld.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multidisorder --dpi-desync-split-pos=2,5,105,host+5,sld-1,endsld-5,endsld"},

{id="yt_yv12", name="[YouTube] Yv12 — multidisorder, 1,midsld, repeats=2",
desc="Простой multidisorder, позиции 1+midsld, 2 повтора.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multidisorder --dpi-desync-split-pos=1,midsld --dpi-desync-repeats=2"},

{id="yt_yv13", name="[YouTube] Yv13 — fake+multidisorder, seqovl=681, badseq=10M",
desc="fake+multidisorder с seqovl=681 и badseq=10000000. TLS google fonts fake.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multidisorder --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq --dpi-desync-badseq-increment=10000000 --dpi-desync-repeats=2 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=fonts.google.com"},

{id="yt_yv14", name="[YouTube] Yv14 — fake+multidisorder, 10,midsld, тройной fake-tls",
desc="multidisorder split-pos=10,midsld с тройным TLS (0x0+0xF+google) + seqovl=336.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multidisorder --dpi-desync-split-pos=10,midsld --dpi-desync-fake-tls=0x00000000 --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=fonts.google.com --dpi-desync-split-seqovl=336 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badseq"},

{id="yt_yv15", name="[YouTube] Yv15 — fake+multisplit, ggpht SNI, seqovl=2108",
desc="fake+multisplit split-pos=2,sld с seqovl=2108. ggpht SNI, badsum+badseq.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multisplit --dpi-desync-split-pos=2,sld --dpi-desync-fake-tls=0x0F0F0F0F --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls-mod=rnd,dupsid,sni=ggpht.com --dpi-desync-split-seqovl=2108 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badsum,badseq"},

{id="yt_yv16", name="[YouTube] Yv16 — multisplit sniext+1, seqovl=1, badsum+badseq",
desc="multisplit sniext+1 с seqovl=1 и badsum+badseq. Разновидность Yv02.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=multisplit --dpi-desync-split-pos=1,sniext+1 --dpi-desync-split-seqovl=1 --dpi-desync-fooling=badsum,badseq --dpi-desync-badseq-increment=0"},

{id="yt_yv17", name="[YouTube] Yv17 — fakeddisorder + dup, md5sig",
desc="fakeddisorder с dup=1, dup-cutoff=n2, md5sig. Нестандартная техника дублирования.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fakeddisorder --dpi-desync-fooling=md5sig --dup=1 --dup-cutoff=n2 --dup-fooling=md5sig --dpi-desync-split-pos=method+2"},

{id="yt_yv18", name="[YouTube] Yv18 — fake+hostfakesplit, ip-id=zero, auto SNI, ts",
desc="fake+hostfakesplit с ip-id=zero и auto SNI google. altorder=1, ts fooling.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,hostfakesplit --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --dpi-desync-hostfakesplit-mod=host=www.google.com,altorder=1 --dpi-desync-fooling=ts"},

{id="yt_yv19", name="[YouTube] Yv19 — hostfakesplit, хост google.com, ts",
desc="Простой hostfakesplit с google.com хостом и ts fooling.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=hostfakesplit --dpi-desync-hostfakesplit-mod=host=google.com --dpi-desync-fooling=ts"},

{id="yt_yv20", name="[YouTube] Yv20 — fake+fakedsplit, ip-id=zero, ts, repeats=6",
desc="fake+fakedsplit с ip-id=zero, ts fooling, fakedsplit-pattern=0x00, repeats=6.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,fakedsplit --dpi-desync-repeats=6 --dpi-desync-fooling=ts --dpi-desync-fakedsplit-pattern=0x00 --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin"},

{id="yt_yv21", name="[YouTube] Yv21 — fake+multisplit, ip-id=zero, ts, seqovl=681, repeats=8",
desc="fake+multisplit seqovl=681 с ip-id=zero и ts fooling, repeats=8.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --ip-id=zero --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=681 --dpi-desync-split-pos=1 --dpi-desync-fooling=ts --dpi-desync-repeats=8 --dpi-desync-split-seqovl-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fake-tls="..F.."/tls_clienthello_www_google_com.bin"},

{id="yt_yv22", name="[YouTube] Yv22 — split2, split-pos=1, seqovl=681, stun",
desc="split2 с явным split-pos=1 и stun паттерном.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=split2 --dpi-desync-split-pos=1 --dpi-desync-split-seqovl=681 --dpi-desync-split-seqovl-pattern="..F.."/stun.bin"},

{id="yt_yv23", name="[YouTube] Yv23 — fake+fakeddisorder, stun fake, seqovl=0",
desc="fake со stun.bin TLS + fakeddisorder с TLS google паттерном. badseq+badsum.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,fakeddisorder --dpi-desync-split-pos=1 --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-fake-tls-mod=none --dpi-desync-fakedsplit-pattern="..F.."/tls_clienthello_www_google_com.bin --dpi-desync-fooling=badseq,badsum --dpi-desync-badseq-increment=0"},

{id="yt_yv24", name="[YouTube] Yv24 — fake+multisplit, stun fake, seqovl=654",
desc="fake+multisplit со stun.bin TLS, seqovl=654. badseq+badsum.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=fake,multisplit --dpi-desync-split-seqovl=654 --dpi-desync-split-pos=1 --dpi-desync-fooling=badseq,badsum --dpi-desync-split-seqovl-pattern="..F.."/stun.bin --dpi-desync-fake-tls="..F.."/stun.bin --dpi-desync-badseq-increment=0"},

{id="msk_formula", name="[Custom] MSK Formula — fake TTL9, orig-ttl=1",
desc="Найдена через blockcheck.sh для rutracker.org. fake с TTL=9, orig-ttl=1, orig-mod s1-d1. Работает у MSK провайдеров.",
tcp="80,443", udp="443",
opt="--filter-tcp=80,443 --hostlist-exclude="..HLE.." --dpi-desync=fake --dpi-desync-ttl=9 --orig-ttl=1 --orig-mod-start=s1 --orig-mod-cutoff=d1"},

{id="yt_yv25", name="[YouTube] Yv25 — hostfakesplit + badseq, хост mapgl.2gis.com",
desc="hostfakesplit с mapgl.2gis.com + badseq+badsum. Аналог StressOzz v9 для YouTube.",
tcp="80,443", udp="443",
opt="--filter-tcp=443 --hostlist="..HLG.." --dpi-desync=hostfakesplit --dpi-desync-fooling=badseq,badsum --dpi-desync-hostfakesplit-mod=host=mapgl.2gis.com --dpi-desync-badseq-increment=0"},

}

-- ---------------------------------------------------------------------------

if not fs.access(CFG) then
    f = SimpleForm("zapret_str_err", translate("Zapret Strategies"))
    f.description = "ERROR: "..CFG.." not found."
    return f
end

f = SimpleForm("zapret_strategies",
    translate("Пресеты стратегий"),
    translate("Выберите стратегию и нажмите Сохранить. Zapret перезапустится автоматически.\n"..
              "Источники: Flowseal/zapret-discord-youtube (20 стратегий), StressOzz/Zapret-Manager (v1-v9+Discord+Games), YouTube (Yv01-Yv25).\n"..
              "\226\152\133 = проверено и работает на этом роутере."))

cur = f:field(DummyValue, "_cur", translate("Текущий NFQWS_OPT (первая строка)"))
cur.rawhtml = true
function cur.cfgvalue(self, s)
    if not fs.access(CFG) then return "—" end
    local c = fs.readfile(CFG) or ""
    local ib = false
    for line in (c.."\n"):gmatch("([^\n]*)\n") do
        if not ib then
            if line:match("^NFQWS_OPT=") then ib = true end
        else
            if line == '"' then break end
            if line ~= "" then
                return "<code style='font-size:11px;word-break:break-all;color:#333'>"..
                    line:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;").."…</code>"
            end
        end
    end
    return "—"
end

sl = f:field(ListValue, "strategy", translate("Стратегия"))
for _, s in ipairs(S) do sl:value(s.id, s.name) end
sl.rmempty = true
function sl.cfgvalue()
    local fs2 = require "nixio.fs"
    local c = fs2.readfile("/opt/zapret/config.bak.strategy.id") or ""
    c = c:match("^%s*(.-)%s*$") or ""
    if c ~= "" then return c end
    return "fs_alt9"
end

sdesc = f:field(DummyValue, "_sdesc", translate("Описание"))
sdesc.rawhtml = true
function sdesc.cfgvalue(self, s)
    local items = {}
    for _, st in ipairs(S) do
        items[#items+1] = string.format('"%s":"%s"', st.id,
            st.desc:gsub('"','\\"'):gsub('\n','\\n'))
    end
    return string.format([[<span id="zpsd" style="font-size:13px;color:#555">%s</span>
<script>(function(){var d={%s},sel=document.querySelector('select[name$=".strategy"]'),sp=document.getElementById('zpsd');
if(!sel||!sp)return;function u(){sp.textContent=d[sel.value]||'';}sel.addEventListener('change',u);u();})();</script>]],
    S[1].desc, table.concat(items,","))
end

cdom = f:field(Value, "check_domain", translate("Проверить домен"),
    translate("Проверка доступности по HTTPS. Например: discord.com, youtube.com"))
cdom.placeholder = "youtube.com"
function cdom.cfgvalue(self, s) return "" end
function cdom.write(self, s, v) end

cres = f:field(DummyValue, "_cres", translate("Результат проверки"))
cres.rawhtml = true
function cres.cfgvalue(self, s)
    return [[<span id="zpcr" style="font-size:13px"></span>
<button type="button" id="zpcb" style="padding:5px 14px;background:#546e7a;color:#fff;border:none;border-radius:3px;cursor:pointer;font-weight:bold;margin-left:8px;">&#9654; Test</button>
<script>(function(){
var btn=document.getElementById('zpcb'),res=document.getElementById('zpcr');
if(!btn||!res)return;
btn.addEventListener('click',function(){
    var di=document.querySelector('input[name$=".check_domain"]');
    var dom=di?di.value.trim():'';
    if(!dom){res.textContent='Enter a domain';return;}
    btn.disabled=true;res.textContent='Testing...';
    var rpcUrl=window.location.pathname.replace(/\/[^\/]+\/?$/,'/rpc');
    XHR.get(rpcUrl,{action:'check_site',domain:dom},function(x,d){
        btn.disabled=false;
        if(!d){res.textContent='No response';return;}
        res.innerHTML=d.ok?
            '<span style="color:#28a745">&#10003; Reachable (HTTP '+d.code+')</span>':
            '<span style="color:#dc3545">&#10007; Not reachable: '+d.error+'</span>';
    });
});})();</script>]]
end

function f.handle(self, state, data)
    if state == FORM_VALID then
        local id = sl:formvalue("1") or data.strategy or ""
        local chosen = nil
        for _, s in ipairs(S) do if s.id == id then chosen = s; break end end
        if not chosen then return true end
        local opt = chosen.opt:match("^%s*(.-)%s*$") or chosen.opt
        if apply(opt, chosen.tcp, chosen.udp) then
            local fs3 = require "nixio.fs"
            fs3.writefile("/opt/zapret/config.bak.strategy.id", id)
            sys.call("/etc/init.d/zapret restart >/dev/null 2>&1")
            sys.call("fw3 reload >/dev/null 2>&1 &")
        end
    end
    return true
end

return f
