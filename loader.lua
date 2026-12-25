--╾──────────────────────────────────────────────────╼
--
--      ⭑  N O V A   C L I E N T  —  Loader v2.1 (FINAL)
--      by probug1vr  ·  github.com/probug1vr/NovaClient
--      Keep this file PLAINTEXT. Only source.lua gets obfuscated.
--
--╾──────────────────────────────────────────────────╼

local Players     = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local player      = Players.LocalPlayer

local MANIFEST_URLS = {
	"https://raw.githubusercontent.com/probug1vr/NovaClient/main/manifest.json",
	-- future mirror: "https://pastebin.com/raw/XXXXXXX",
}
local FALLBACK_SOURCES = {
	"https://raw.githubusercontent.com/probug1vr/NovaClient/main/source.lua",
	"https://cdn.jsdelivr.net/gh/probug1vr/NovaClient@main/source.lua",
}
local DISCORD = ""

local function httpGet(url)
	local ok, res = pcall(game.HttpGet, game, url, true)
	if ok and type(res) == "string" and #res > 10 then return res end
	ok, res = pcall(game.HttpGet, game, url)
	if ok and type(res) == "string" and #res > 10 then return res end
	ok, res = pcall(game.HttpGetAsync, game, url)
	if ok and type(res) == "string" and #res > 10 then return res end
	local req = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
	if req then
		ok, res = pcall(req, { Url = url, Method = "GET" })
		if ok and type(res) == "table" and type(res.Body) == "string" then
			return res.Body
		end
	end
	return nil
end

local function isValidLua(src)
	if not src or #src < 50 then return false end
	if src:find("^%s*404") then return false end
	if src:find("Not Found") then return false end
	local lower = src:lower()
	if lower:find("<!doctype html") or lower:find("<html") then return false end
	return true
end

local function novaKick(msg)
	player:Kick(("\n⭑  NOVA CLIENT\n\n%s%s"):format(msg, DISCORD ~= "" and ("\n\n" .. DISCORD) or ""))
end

print("[NOVA] Executor: " .. (identifyexecutor and identifyexecutor() or "unknown"))
print("[NOVA] Fetching manifest...")

local raw = httpGet(MANIFEST_URLS[1])
local data = {}
if raw then
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if ok and type(decoded) == "table" then data = decoded end
end

if data.dead then
	return novaKick("Temporarily offline.\n" .. (data.reason or "Maintenance."))
end

if data.games and not data.games[tostring(game.PlaceId)] then
	return novaKick("This game isn't supported yet.")
end

print("[NOVA] Loading v" .. (data.version or "latest") .. "...")

-- Gather source candidates: manifest main + our own fallbacks
local candidates = {}
if data.main then table.insert(candidates, data.main) end
for _, u in ipairs(FALLBACK_SOURCES) do
	table.insert(candidates, u)
end

local source = nil
for _, url in ipairs(candidates) do
	local try = httpGet(url)
	if isValidLua(try) then
		source = try
		print("[NOVA] Source OK: " .. url)
		break
	end
	warn("[NOVA] Bad source at: " .. url)
end

if not source then
	return novaKick("Download failed.\nRetry in a minute.")
end

-- Compile + run. NOTE: no getfenv injection here on purpose --
-- obfuscated sources may not tolerate env manipulation. Nova's
-- source reads the version from its own default instead.
local fn, err = loadstring(source)
if not fn then
	return novaKick("Compile error — report this:\n" .. tostring(err))
end

local t0 = os.clock()
local okRun, runErr = pcall(fn)
if okRun then
	print(("[NOVA] v%s loaded in %.2fs — welcome."):format(data.version or "?", os.clock() - t0))
else
	warn("[NOVA] Runtime error: " .. tostring(runErr))
end
