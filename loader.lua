-- nova loader, keep this one un-obfed
-- obf broke it last time so its staying readable, deal with it
-- only source.lua gets scrambled

local ps = game:GetService("Players")
local hs = game:GetService("HttpService")
local me = ps.LocalPlayer

-- where the manifest lives. jsdelivr mirror is backup for when
-- raw.githubusercontent starts rate limiting ppl
local MANIFOLD = "https://raw.githubusercontent.com/probug1vr/NovaClient/main/manifest.json"

-- tried just trusting the manifest "main" url before but it bit me
-- when the json got messed up (404 page got compiled as lua lmao)
-- so now we always try these in order no matter what
local SRC_FALLBACK = {
	"https://raw.githubusercontent.com/probug1vr/NovaClient/main/source.lua",
	"https://cdn.jsdelivr.net/gh/probug1vr/NovaClient@main/source.lua",
}

local DISC = "" -- drop invite here sometime

local function grab(url)
	-- executors are weird about which http fn exists so try em all
	local ok, r = pcall(game.HttpGet, game, url, true)
	if ok and type(r)=="string" and #r>10 then return r end
	ok, r = pcall(game.HttpGet, game, url)
	if ok and type(r)=="string" and #r>10 then return r end
	ok, r = pcall(game.HttpGetAsync, game, url)
	if ok and type(r)=="string" and #r>10 then return r end
	-- last resort, the request() thing
	local rq = (typeof(request)=="function" and request)
		or (typeof(http_request)=="function" and http_request)
	if rq then
		ok, r = pcall(rq, {Url=url, Method="GET"})
		if ok and type(r)=="table" and type(r.Body)=="string" then return r.Body end
	end
end

-- check its actually lua and not github saying 404 at us
local function looksReal(s)
	if not s or #s < 50 then return false end
	if s:find("^%s*404") then return false end
	if s:find("Not Found") then return false end
	local lo = s:lower()
	if lo:find("<!doctype html") or lo:find("<html") then return false end
	return true
end

local function die(msg)
	me:Kick("\n* NOVA CLIENT\n\n"..msg..(DISC ~= "" and ("\n\n"..DISC) or ""))
end

print("[nova] exc: "..(identifyexecutor and identifyexecutor() or "?"))

-- 1) manifest
local raw = grab(MANIFOLD)
local info = {}
if raw then
	local ok, dec = pcall(hs.JSONDecode, hs, raw)
	if ok and type(dec)=="table" then info = dec end
end

-- kill switch, flip dead:true when a detection wave happens or smth
if info.dead then
	die("offline rn\n"..(info.reason or "maint"))
end

if info.games and not info.games[tostring(game.PlaceId)] then
	die("game not supported yet")
end

print("[nova] v"..(info.version or "?").."...")

-- 2) get the source, manifest url first then fallbacks
local urls = {}
if info.main then urls[#urls+1] = info.main end
for _,u in ipairs(SRC_FALLBACK) do urls[#urls+1] = u end

local src
for _,u in ipairs(urls) do
	local t = grab(u)
	if looksReal(t) then
		src = t
		break
	else
		warn("[nova] bad src @ "..u)
	end
end

if not src then
	die("download failed\nretry in a min")
end

-- 3) run it
-- no getfenv injection here anymore, obf'd chunks hate it.
-- nova source carries its own version fallback so thats fine
local fn, err = loadstring(src)
if not fn then
	die("compile error, send this to owner:\n"..tostring(err))
end

local t0 = os.clock()
local okR, runErr = pcall(fn)
if okR then
	print(("[nova] done in %.2fs"):format(os.clock()-t0))
else
	warn("[nova] runtime err: "..tostring(runErr))
end
