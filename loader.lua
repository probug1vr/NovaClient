--╾──────────────────────────────────────────────────╼
--
--      ⭑  N O V A   C L I E N T
--      Loader v1.1  |  by probug1vr
--
--      Users execute only this. All updates flow
--      through: github.com/probug1vr/NovaClient
--
--╾──────────────────────────────────────────────────╼

local Players     = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local StarterGui  = game:GetService("StarterGui")
local player      = Players.LocalPlayer

-- ═══════════ CONFIG ═══════════
local MANIFESTS = {
	"https://raw.githubusercontent.com/probug1vr/NovaClient/main/manifest.json",
	-- backup mirror (add later if you want):
	-- "https://pastebin.com/raw/YOURPASTEKEY",
}

-- Hardcoded rescue path — used if the manifest's "main" is ever broken
local FALLBACK_SOURCE =
	"https://raw.githubusercontent.com/probug1vr/NovaClient/main/source.lua"

local DISCORD = "" -- put your invite here, shows in kick messages

local CACHE = ("?nova=%d%d"):format(os.time(), math.random(99, 9999))

-- ═══════════ HELPERS ═══════════
local function fetch(urls)
	for _, url in ipairs(urls) do
		local ok, res = pcall(game.HttpGet, game, url .. CACHE, true)
		if ok and res and #res > 10 then return res, url end
	end
	return nil
end

local function novaKick(msg)
	player:Kick(("\n⭑  NOVA CLIENT\n\n%s%s"):format(
		msg,
		DISCORD ~= "" and ("\n\n" .. DISCORD) or ""
	))
end

local function novaNotify(title, body, dur)
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title    = "⭑ " .. title,
			Text     = body,
			Duration = dur or 5,
		})
	end)
end

-- Rejects GitHub's 404/HTML error pages so we never compile garbage
local function isValidLua(src)
	if not src or #src < 50 then return false end
	if src:find("^%s*404")            then return false end
	if src:find("Not Found")           then return false end
	if src:lower():find("<!doctype html") then return false end
	if src:lower():find("<html")       then return false end
	return true
end

-- ═══════════ STEP 1 — MANIFEST ═══════════
print("[NOVA] Fetching manifest...")

local raw = fetch(MANIFESTS)
if not raw then
	return novaKick("Couldn't reach the update server.\nTry again in a minute.")
end

local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
if not ok or type(data) ~= "table" then
	data = {} -- fall through; hardcoded fallback still works
	warn("[NOVA] Manifest unreadable — using fallback source.")
end

-- Kill switch: flip "dead": true in the manifest to disable everyone
if data.dead then
	return novaKick("Temporarily offline.\n" .. (data.reason or "Maintenance."))
end

-- Optional game gate: "games": { "2788229376": true } in manifest
if data.games and not data.games[tostring(game.PlaceId)] then
	return novaKick("This game isn't supported yet.")
end

-- Announcement popup
if data.announcement and #data.announcement > 0 then
	novaNotify("NOVA " .. (data.version or ""), data.announcement, 7)
end

-- ═══════════ STEP 2 — DOWNLOAD SOURCE ═══════════
print(("[NOVA] Downloading source (v%s)..."):format(data.version or "?"))

local candidates = {}
if data.main then table.insert(candidates, data.main) end
table.insert(candidates, FALLBACK_SOURCE)

local source, fromUrl
for _, url in ipairs(candidates) do
	local try = fetch({ url })
	if isValidLua(try) then
		source, fromUrl = try, url
		break
	else
		warn("[NOVA] Bad/inaccessible source at: " .. url)
	end
end

if not source then
	return novaKick("Source download failed or invalid.\nRetry in a minute.")
end

-- ═══════════ STEP 3 — COMPILE + RUN ═══════════
local fn, err = loadstring(source, "=NovaSource_" .. (data.version or "dev"))
if not fn then
	return novaKick("Compile error — report this:\n" .. tostring(err))
end

-- Hand the manifest + meta to the main script
getfenv(fn).NovaManifest = data

local t0 = os.clock()
fn()
print(("[NOVA] Loaded v%s in %.2fs (from %s)")
	:format(data.version or "?", os.clock() - t0, fromUrl))
