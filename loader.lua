--╾──────────────────────────────────────────────────╼
--
--      ⭑  N O V A   C L I E N T
--      Loader v1  |  by probug1vr
--
--      Users never touch this past the first paste.
--      All updates flow through the repo below.
--
--╾──────────────────────────────────────────────────╼

local Players     = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local StarterGui  = game:GetService("StarterGui")
local player      = Players.LocalPlayer

-- ══════════ REPO PATHS (don't change unless migrating) ══════════
local MANIFESTS = {
	"https://raw.githubusercontent.com/probug1vr/NovaClient/main/manifest.json",
	-- add a pastebin mirror here later: "https://pastebin.com/raw/XXXXXX",
}
local DISCORD = "" -- put invite here for the kick message

local CACHE = ("?nova=%d%d"):format(os.time(), math.random(99, 9999))

-- ══════════ HELPERS ══════════
local function fetch(urls)
	for _, url in ipairs(urls) do
		local ok, res = pcall(game.HttpGet, game, url .. CACHE, true)
		if ok and res and #res > 10 then return res end
	end
end

local function novaKick(msg)
	player:Kick(("\n⭑  NOVA CLIENT\n\n%s\n%s"):format(msg, DISCORD ~= "" and ("\n" .. DISCORD) or ""))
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

-- ══════════ GET MANIFEST ══════════
print("[NOVA] Fetching manifest...")

local raw = fetch(MANIFESTS)
if not raw then
	return novaKick("Couldn't reach the update server.\nTry again in a minute.")
end

local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
if not ok or type(data) ~= "table" then
	return novaKick("Manifest is corrupted.\nPing the owner.")
end

-- Kill switch — flip "dead": true in manifest to disable everyone instantly
if data.dead then
	return novaKick("Temporarily offline.\n" .. (data.reason or "Maintenance."))
end

-- Optional: only run in certain games
-- In manifest add:  "games": { "2788229376": true }
if data.games and not data.games[tostring(game.PlaceId)] then
	return novaKick("This game isn't supported yet.")
end

-- Announcement popup (set "announcement" in manifest)
if data.announcement and #data.announcement > 0 then
	novaNotify("NOVA " .. (data.version or ""), data.announcement, 7)
end

-- ══════════ DOWNLOAD + RUN MAIN SCRIPT ══════════
local mainUrl = data.main
	or "https://raw.githubusercontent.com/probug1vr/NovaClient/main/source.lua"

print(("[NOVA] Downloading source (v%s)..."):format(data.version or "?"))

local source = fetch({ mainUrl })
if not source then
	return novaKick("Source download failed.\nRetry shortly.")
end

local fn, err = loadstring(source, "=NovaSource_" .. (data.version or "dev"))
if not fn then
	return novaKick("Compile error — report this:\n" .. tostring(err))
end

-- Hand the manifest to the main script
getfenv(fn).NovaManifest = data

local t0 = os.clock()
fn()
print(("[NOVA] Loaded v%s in %.2fs"):format(data.version or "?", os.clock() - t0))
