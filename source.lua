--╾──────────────────────────────────────────────────────╼
--  ⭑ N O V A   C L I E N T  —  source.lua  (v1.1.0)
--  New: instance-based ESP (fast on low-end/mobile), bigger boxes
--  Menu keys: RightShift | Insert | End | tap the ⭑ orb
--  Paste this file WHOLE. Never edit fragments.
--╾──────────────────────────────────────────────────────╼

local Manifest = (typeof(NovaManifest) == "table" and NovaManifest) or {}
local VERSION  = Manifest.version or "1.1.0"

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local StarterGui   = game:GetService("StarterGui")
local Lighting     = game:GetService("Lighting")
local VirtualUser  = game:GetService("VirtualUser")
local Camera       = workspace.CurrentCamera
local LocalPlayer  = Players.LocalPlayer

local CoreGui = (gethui and gethui()) or game:GetService("CoreGui")

-- ═══════════ STATE ═══════════
local State = {
	ESP          = false,
	Names        = true,
	Tracers      = false,
	Aimbot       = false,
	AimSmooth    = 0.35,
	AimFOV       = 120,
	WallCheck    = true,
	Fly          = false,
	FlySpeed     = 60,
	Noclip       = false,
	SpeedBoost   = false,
	WalkSpeed    = 32,
	JumpBoost    = false,
	JumpPower    = 85,
	InfiniteJump = false,
	Fullbright   = false,
	AntiAFK      = false,
	MenuOpen     = false,
}

local ACCENT = Color3.fromRGB(126, 87, 255)

-- ═══════════ SMALL HELPERS ═══════════
local function getRoot(char)
	return char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
end

local function getHum(char)
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function getHead(char)
	return char and (char:FindFirstChild("Head") or char:FindFirstChild("UpperTorso"))
end

-- ═══════════ INSTANCE-BASED ESP (fast + compatible) ═══════════
-- Structure per player: Highlight (glow) + BoxHandleAdornment (big 3D box)
-- + BillboardGui (name/distance tag). Updated on slow ticks, not per frame.
local espObjs = {} -- [player] = {Box, Highlight, Tag, Dist, Char}

local espAdornmentParent
do
	espAdornmentParent = Instance.new("Folder")
	espAdornmentParent.Name = "NovaESP_Adornments"
	espAdornmentParent.Parent = workspace:WaitForChild("Terrain") or workspace
end

local BOX_SIZE = Vector3.new(4.5, 7, 2.5) -- generous box size around any rig

local function removeEsp(plr)
	local objs = espObjs[plr]
	if objs then
		pcall(function() objs.Box:Destroy() end)
		pcall(function() objs.Highlight:Destroy() end)
		pcall(function() objs.Tag:Destroy() end)
		espObjs[plr] = nil
	end
end

local function createEsp(plr)
	if espObjs[plr] then return espObjs[plr] end
	local char = plr.Character
	local root = getRoot(char)
	if not root then return nil end

	-- 3D box
	local box = Instance.new("BoxHandleAdornment")
	box.Name = "NovaBox"
	box.Adornee = root
	box.Size = BOX_SIZE
	box.Color3 = ACCENT
	box.Transparency = 0.35
	box.AlwaysOnTop = true
	box.ZIndex = 5
	box.Parent = espAdornmentParent

	-- silhouette glow
	local hl = Instance.new("Highlight")
	hl.Name = "NovaHighlight"
	hl.FillTransparency = 1
	hl.OutlineColor = ACCENT
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = char
	hl.Parent = char

	-- name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "NovaTag"
	tag.Adornee = getHead(char) or root
	tag.Size = UDim2.fromOffset(180, 34)
	tag.StudsOffset = Vector3.new(0, 3.6, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 600
	tag.Parent = root

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.fromScale(1, 0.55)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = plr.DisplayName
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 15
	nameLabel.TextColor3 = Color3.fromRGB(235, 235, 255)
	nameLabel.TextStrokeTransparency = 0.4
	nameLabel.Parent = tag

	local distLabel = Instance.new("TextLabel")
	distLabel.Size = UDim2.new(1, 0, 0.45, 0)
	distLabel.Position = UDim2.fromScale(0, 0.55)
	distLabel.BackgroundTransparency = 1
	distLabel.Text = ""
	distLabel.Font = Enum.Font.Gotham
	distLabel.TextSize = 12
	distLabel.TextColor3 = Color3.fromRGB(196, 181, 255)
	distLabel.TextStrokeTransparency = 0.5
	distLabel.Parent = tag

	local objs = {Box = box, Highlight = hl, Tag = tag, Dist = distLabel, Char = char, Root = root}
	espObjs[plr] = objs
	return objs
end

local function applyEspVisibility()
	for _, plr in ipairs(Players:GetPlayers()) do
		local objs = espObjs[plr]
		if objs then
			local show = State.ESP
			objs.Box.Visible = show
			objs.Tag.Enabled = show and State.Names
			objs.Highlight.Enabled = show
		end
	end
end

local function clearAllEsp()
	for plr in pairs(espObjs) do
		removeEsp(plr)
	end
end

-- keep objects alive across respawns + fresh entries
local function maintainEsp()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local objs = espObjs[plr]
			local char, root = plr.Character, getRoot(plr.Character)
			if State.ESP and root then
				if not objs or objs.Char ~= char then
					removeEsp(plr)
					createEsp(plr)
					objs = espObjs[plr]
				end
				if objs then
					-- re-bind adornees if character refreshed
					if objs.Root.Adornee ~= root then
						objs.Root.Adornee = root
						objs.Box.Adornee = root
						objs.Tag.Adornee = getHead(char) or root
						objs.Highlight.Adornee = char
					end
					local hum = getHum(char)
					if hum and hum.Health <= 0 then
						objs.Box.Transparency = 0.85
						objs.Highlight.OutlineTransparency = 0.85
					else
						objs.Box.Transparency = 0.35
						objs.Highlight.OutlineTransparency = 0
					end
				end
			elseif objs then
				objs.Box.Visible = false
				objs.Tag.Enabled = false
				objs.Highlight.Enabled = false
			end
		end
	end
end

-- SLOW ESP TICK — 4x per second instead of 60. Kills the lag.
task.spawn(function()
	local wallAcc = 0
	while true do
		task.wait(0.25)
		if State.ESP then
			maintainEsp()
			applyEspVisibility()

			-- distance labels (cheap string updates)
			for plr, objs in pairs(espObjs) do
				local root = getRoot(plr.Character)
				if root then
					local d = math.floor((Camera.CFrame.Position - root.Position).Magnitude + 0.5)
					objs.Dist.Text = d .. "m"
				end
			end

			-- throttled wall check: gray out occluded players
			wallAcc += 1
			if State.WallCheck and wallAcc >= 2 then -- every 0.5s
				wallAcc = 0
				local rp = RaycastParams.new()
				rp.FilterDescendantsInstances = {LocalPlayer.Character}
				rp.FilterType = Enum.RaycastFilterType.Exclude
				for plr, objs in pairs(espObjs) do
					local root = getRoot(plr.Character)
					if root then
						local hit = workspace:Raycast(Camera.CFrame.Position, root.Position - Camera.CFrame.Position, rp)
						local blocked = hit ~= nil and not hit.Instance:IsDescendantOf(plr.Character)
						local col = blocked and Color3.fromRGB(130, 130, 145) or ACCENT
						objs.Box.Color3 = col
						objs.Highlight.OutlineColor = col
					end
				end
			end
		end
	end
end)

-- ═══════════ TRACERS (Drawing lib, optional) ═══════════
local hasDrawing = (typeof(Drawing) == "table")
local tracerLines = {}

local function hideTracers()
	for _, line in pairs(tracerLines) do
		line.Visible = false
	end
end

local function clearTracers()
	for _, line in pairs(tracerLines) do
		pcall(function() line:Remove() end)
	end
	tracerLines = {}
end

-- ═══════════ PER-FRAME LOOP (aimbot + fly + tracers only) ═══════════
RunService.RenderStepped:Connect(function()
	-- ---------- TRACERS ----------
	if State.ESP and State.Tracers and hasDrawing then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				local root = getRoot(plr.Character)
				if root then
					local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
					local line = tracerLines[plr]
					if not line then
						line = Drawing.new("Line")
						line.Thickness = 1.5
						line.Color = ACCENT
						line.Visible = false
						tracerLines[plr] = line
					end
					if onScreen then
						line.From = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
						line.To = Vector2.new(pos.X, pos.Y)
						line.Visible = true
					else
						line.Visible = false
					end
				end
			end
		end
	else
		hideTracers()
	end

	-- ---------- AIMBOT ----------
	if State.Aimbot and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		local mousePos = UIS:GetMouseLocation()
		local best, bestDist = nil, State.AimFOV

		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				local head = getHead(plr.Character)
				local hum = getHum(plr.Character)
				if head and hum and hum.Health > 0 then
					local pos, onScreen = Camera:WorldToViewportPoint(head.Position)
					if onScreen then
						local dist = (Vector2.new(pos.X, pos.Y) - Vector2.new(mousePos.X, mousePos.Y)).Magnitude
						if dist < bestDist then
							best, bestDist = head, dist
						end
					end
				end
			end
		end

		if best then
			local alpha = math.clamp(1 - State.AimSmooth, 0.05, 1)
			local goal = CFrame.lookAt(Camera.CFrame.Position, best.Position)
			Camera.CFrame = Camera.CFrame:Lerp(goal, alpha)
		end
	end

	-- ---------- FLY ----------
	if State.Fly then
		local char = LocalPlayer.Character
		local root = getRoot(char)
		if root then
			local camCF = Camera.CFrame
			local move = Vector3.zero
			if UIS:IsKeyDown(Enum.KeyCode.W) then move += camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.S) then move -= camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.A) then move -= camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.D) then move += camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
			if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.yAxis end

			if move.Magnitude > 0 then
				root.AssemblyLinearVelocity = move.Unit * State.FlySpeed
			else
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
end)

-- ═══════════ NOCLIP ═══════════
RunService.Stepped:Connect(function()
	if State.Noclip then
		local char = LocalPlayer.Character
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") and part.CanCollide then
					part.CanCollide = false
				end
			end
		end
	end
end)

-- ═══════════ SPEED / JUMP ENFORCER ═══════════
task.spawn(function()
	while true do
		task.wait(0.5)
		local hum = getHum(LocalPlayer.Character)
		if hum then
			if State.SpeedBoost then hum.WalkSpeed = State.WalkSpeed end
			if State.JumpBoost then
				hum.UseJumpPower = true
				hum.JumpPower = State.JumpPower
			end
		end
	end
end)

-- ═══════════ INFINITE JUMP ═══════════
UIS.JumpRequest:Connect(function()
	if State.InfiniteJump then
		local hum = getHum(LocalPlayer.Character)
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)

-- ═══════════ ANTI-AFK ═══════════
LocalPlayer.Idled:Connect(function()
	if State.AntiAFK then
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end
end)

-- ═══════════ CLICK TELEPORT (Ctrl + T) ═══════════
UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == Enum.KeyCode.T and UIS:IsKeyDown(Enum.KeyCode.LeftControl) then
		local mouse = UIS:GetMouseLocation()
		local ray = Camera:ViewportPointToRay(mouse.X, mouse.Y)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = {LocalPlayer.Character}
		params.FilterType = Enum.RaycastFilterType.Exclude
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
		local root = getRoot(LocalPlayer.Character)
		if hit and root then
			root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 4, 0))
		end
	end
end)

-- ═══════════ UI: WINDOW ═══════════
local gui = Instance.new("ScreenGui")
gui.Name = "Nova_" .. VERSION
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
gui.Parent = CoreGui

local main = Instance.new("Frame")
main.AnchorPoint = Vector2.new(0, 0.5)
main.Position = UDim2.new(0, 20, 0.5, 0)
main.Size = UDim2.fromOffset(240, 430)
main.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
main.BackgroundTransparency = 0.05
main.Active = true
main.Visible = false
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke")
stroke.Color = ACCENT
stroke.Thickness = 1
stroke.Transparency = 0.4
stroke.Parent = main

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundTransparency = 1
header.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.fromScale(1, 1)
title.BackgroundTransparency = 1
title.Text = "⭑ NOVA CLIENT  v" .. VERSION
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextColor3 = Color3.fromRGB(196, 181, 255)
title.Parent = header

local function setMenu(open)
	State.MenuOpen = open
	main.Visible = open
	if open then
		main.BackgroundTransparency = 1
		TweenService:Create(main, TweenInfo.new(0.25, Enum.EasingStyle.Quint), { BackgroundTransparency = 0.05 }):Play()
	end
end

local function toggleMenu()
	setMenu(not State.MenuOpen)
end

-- ═══════════ UI: FLOATING ORB ═══════════
local orb = Instance.new("ImageButton")
orb.AnchorPoint = Vector2.new(0.5, 0.5)
orb.Position = UDim2.new(0, 34, 0.5, 0)
orb.Size = UDim2.fromOffset(34, 34)
orb.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
orb.BackgroundTransparency = 0.2
orb.AutoButtonColor = false
orb.Parent = gui
Instance.new("UICorner", orb).CornerRadius = UDim.new(1, 0)
local orbStroke = Instance.new("UIStroke")
orbStroke.Color = ACCENT
orbStroke.Thickness = 1.5
orbStroke.Parent = orb

local orbLabel = Instance.new("TextLabel")
orbLabel.Size = UDim2.fromScale(1, 1)
orbLabel.BackgroundTransparency = 1
orbLabel.Text = "⭑"
orbLabel.Font = Enum.Font.GothamBold
orbLabel.TextSize = 16
orbLabel.TextColor3 = Color3.fromRGB(196, 181, 255)
orbLabel.Parent = orb

orb.MouseEnter:Connect(function()
	TweenService:Create(orb, TweenInfo.new(0.15), { BackgroundTransparency = 0 }):Play()
end)
orb.MouseLeave:Connect(function()
	TweenService:Create(orb, TweenInfo.new(0.15), { BackgroundTransparency = 0.2 }):Play()
end)

do
	local dragging, moved, startPt, startPos = false, false, nil, nil
	orb.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, moved = true, false
			startPt = input.Position
			startPos = orb.Position
		end
	end)
	orb.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if dragging and not moved then toggleMenu() end
			dragging = false
		end
	end)
	RunService.RenderStepped:Connect(function()
		if dragging then
			local delta = UIS:GetMouseLocation() - startPt
			if delta.Magnitude > 4 then moved = true end
			if moved then
				orb.Position = UDim2.new(0, startPos.X.Offset + delta.X, 0, startPos.Y.Offset + delta.Y)
			end
		end
	end)
end

-- ═══════════ UI: WINDOW DRAG ═══════════
do
	local dragging, startPt, startPos = false, nil, nil
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			startPt = input.Position
			startPos = main.Position
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	RunService.RenderStepped:Connect(function()
		if dragging then
			local delta = UIS:GetMouseLocation() - startPt
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
end

-- ═══════════ MENU KEYBINDS ═══════════
UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.RightShift or k == Enum.KeyCode.Insert or k == Enum.KeyCode.End then
		toggleMenu()
	end
end)

-- ═══════════ UI: TOGGLES ═══════════
local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(10, 42)
scroll.Size = UDim2.new(1, -20, 1, -54)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 3
scroll.ScrollBarImageColor3 = ACCENT
scroll.CanvasSize = UDim2.new()
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = main
local layout = Instance.new("UIListLayout", scroll)
layout.Padding = UDim.new(0, 6)

local function addToggle(label, key, callback)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -6, 0, 30)
	btn.BackgroundColor3 = Color3.fromRGB(26, 26, 38)
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = scroll
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(1, -16, 0.5, 0)
	dot.Size = UDim2.fromOffset(8, 8)
	dot.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
	dot.BorderSizePixel = 0
	dot.Parent = btn
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -40, 1, 0)
	txt.Position = UDim2.fromOffset(12, 0)
	txt.BackgroundTransparency = 1
	txt.Text = label
	txt.Font = Enum.Font.GothamMedium
	txt.TextSize = 12
	txt.TextColor3 = Color3.fromRGB(220, 220, 235)
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.Parent = btn

	local function refresh()
		TweenService:Create(dot, TweenInfo.new(0.18), {
			BackgroundColor3 = State[key] and ACCENT or Color3.fromRGB(60, 60, 80),
			Size = UDim2.fromOffset(State[key] and 10 or 8, State[key] and 10 or 8),
		}):Play()
	end
	refresh()

	btn.MouseButton1Click:Connect(function()
		State[key] = not State[key]
		refresh()
		if callback then pcall(callback, State[key]) end
	end)
end

addToggle("ESP (glow + box)", "ESP")
addToggle("ESP Names",        "Names")
addToggle("Tracers",          "Tracers")
addToggle("ESP Wall Fade",    "WallCheck")
addToggle("Aimbot (hold RMB)","Aimbot")
addToggle("Fly [WASD+Space/Ctrl]", "Fly")
addToggle("Noclip",           "Noclip")
addToggle("Walk Speed",       "SpeedBoost")
addToggle("Jump Boost",       "JumpBoost")
addToggle("Infinite Jump",    "InfiniteJump")
addToggle("Anti-AFK",         "AntiAFK")
addToggle("Fullbright",       "Fullbright", function(on)
	if on then
		Lighting.Brightness = 2.2
		Lighting.ClockTime = 14
		Lighting.FogEnd = 1e6
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(140, 140, 140)
	else
		Lighting.Brightness = 1
		Lighting.GlobalShadows = true
		Lighting.Ambient = Color3.fromRGB(70, 70, 70)
	end
end)

-- ═══════════ PLAYER LIFECYCLE ═══════════
Players.PlayerRemoving:Connect(function(plr)
	removeEsp(plr)
	local line = tracerLines[plr]
	if line then pcall(function() line:Remove() end) tracerLines[plr] = nil end
end)

game:GetService("Workspace").CurrentCamera:GetPropertyChangedSignal("CFrame"):Connect(nil)

-- ═══════════ BOOT ═══════════
setMenu(true)

pcall(function()
	StarterGui:SetCore("SendNotification", {
		Title = "⭑ Nova Client v" .. VERSION,
		Text  = "Fast ESP live. Keys: RShift/Insert/orb",
		Duration = 6,
	})
end)

print("[NOVA] v" .. VERSION .. " fully initialized.")
