--╾──────────────────────────────────────────────────────╼
--  ⭑ N O V A   C L I E N T  —  source.lua  (v1.3.0)
--  NEW: sliders (FOV/Smoothing/FlySpeed/WalkSpeed) · Team Check
--  Menu keys: RightShift | Insert | End | tap the ⭑ orb
--  Paste this file WHOLE. Never edit fragments.
--╾──────────────────────────────────────────────────────╼

local Manifest = (typeof(NovaManifest) == "table" and NovaManifest) or {}
local VERSION  = Manifest.version or "1.3.0"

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
	Tracers      = false,
	Aimbot       = false,
	TeamCheck    = false,
	AimSmooth    = 0.35,   -- 0.1 = snappy, 0.9 = floaty (slider 10..90)
	AimFOV       = 120,    -- slider 30..400
	WallFade     = true,
	Fly          = false,
	FlySpeed     = 60,     -- slider 20..250
	Noclip       = false,
	SpeedBoost   = false,
	WalkSpeed    = 32,     -- slider 16..250
	JumpBoost    = false,
	JumpPower    = 85,
	InfiniteJump = false,
	Fullbright   = false,
	AntiAFK      = false,
	MenuOpen     = false,
}

local ACCENT   = Color3.fromRGB(126, 87, 255)
local FRIENDLY = Color3.fromRGB(72, 220, 144)
local OCCLUDED = Color3.fromRGB(130, 130, 145)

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

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function refreshRayFilter()
	rayParams.FilterDescendantsInstances = {LocalPlayer.Character}
end
refreshRayFilter()

local function isVisible(position, targetChar)
	local hit = workspace:Raycast(Camera.CFrame.Position, position - Camera.CFrame.Position, rayParams)
	return not hit or hit.Instance:IsDescendantOf(targetChar)
end

-- ═══════════ TEAM CHECK ═══════════
local function isFriendly(plr)
	if not State.TeamCheck then return false end
	if plr.Team == nil then return false end
	return plr.Team == LocalPlayer.Team
end

-- ═══════════ ESP (Drawing lib) ═══════════
local hasDrawing = (typeof(Drawing) == "table")
local espDraw = {}

local function newDrawing(kind, props)
	if not hasDrawing then return nil end
	local ok, obj = pcall(Drawing.new, kind)
	if not ok then return nil end
	for k, v in pairs(props) do
		pcall(function() obj[k] = v end)
	end
	obj.Visible = false
	return obj
end

local function removeEsp(plr)
	local o = espDraw[plr]
	if o then
		for _, d in pairs(o) do
			if typeof(d) == "table" and d.Remove then pcall(function() d:Remove() end) end
		end
		espDraw[plr] = nil
	end
end

local function getEsp(plr)
	local o = espDraw[plr]
	if o then return o end
	o = {
		Box     = newDrawing("Square", { Thickness = 2, Filled = false, Color = ACCENT, Transparency = 1 }),
		Name    = newDrawing("Text",   { Size = 15, Center = true, Outline = true, Color = Color3.fromRGB(240, 240, 255), Font = 2 }),
		Dist    = newDrawing("Text",   { Size = 12, Center = true, Outline = true, Color = ACCENT, Font = 2 }),
		Tracer  = newDrawing("Line",   { Thickness = 1.5, Color = ACCENT, Transparency = 1 }),
		Blocked = false,
	}
	espDraw[plr] = o
	return o
end

-- ═══════════ FRAME DATA CACHE ═══════════
local frameData = {}

local function computeFrameData()
	frameData = {}
	local camPos = Camera.CFrame.Position
	local tanFov = math.tan(math.rad(Camera.FieldOfView * 0.5))
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local root = getRoot(char)
			if root then
				local pos, on = Camera:WorldToViewportPoint(root.Position)
				if pos.Z > 0 then
					local scale = 1 / (pos.Z * tanFov * 2) * 100
					local hum = getHum(char)
					frameData[plr] = {
						on    = on,
						x     = pos.X,
						y     = pos.Y,
						w     = math.max(5, math.floor(4.2 * scale)),
						h     = math.max(8, math.floor(6.4 * scale)),
						dist  = math.floor((camPos - root.Position).Magnitude + 0.5),
						char  = char,
						root  = root,
						head  = getHead(char),
						friendly = isFriendly(plr),
						alive = hum ~= nil and hum.Health > 0,
					}
				end
			end
		end
	end
end

-- ═══════════ RENDER LOOP ═══════════
RunService.RenderStepped:Connect(function()
	computeFrameData()

	local vpX, vpY = Camera.ViewportSize.X, Camera.ViewportSize.Y
	local wantEsp = State.ESP and hasDrawing

	for plr, fd in pairs(frameData) do
		local o = getEsp(plr)

		-- ---------- ESP ----------
		if wantEsp and fd.on then
			local baseColor = fd.friendly and FRIENDLY or ACCENT
			local deadCol   = Color3.fromRGB(90, 90, 100)

			o.Box.Size     = Vector2.new(fd.w, fd.h)
			o.Box.Position = Vector2.new(fd.x - fd.w / 2, fd.y - fd.h / 2)
			o.Box.Color    = (fd.alive and (o.Blocked and OCCLUDED or baseColor)) or deadCol
			o.Box.Transparency = 1
			o.Box.Visible  = true

			o.Name.Text = plr.DisplayName .. (fd.friendly and " ●" or "")
			o.Name.Position = Vector2.new(fd.x, fd.y - fd.h / 2 - 20)
			o.Name.Visible = fd.alive

			o.Dist.Text = fd.dist .. "m"
			o.Dist.Position = Vector2.new(fd.x, fd.y - fd.h / 2 - 36)
			o.Dist.Visible = fd.alive

			if State.Tracers then
				o.Tracer.From = Vector2.new(vpX / 2, vpY)
				o.Tracer.To   = Vector2.new(fd.x, fd.y + fd.h / 2)
				o.Tracer.Color = baseColor
				o.Tracer.Transparency = 1
				o.Tracer.Visible = fd.alive
			else
				o.Tracer.Visible = false
			end
		else
			o.Box.Visible = false
			o.Name.Visible = false
			o.Dist.Visible = false
			o.Tracer.Visible = false
		end
	end

	for plr, o in pairs(espDraw) do
		if not frameData[plr] then
			o.Box.Visible = false
			o.Name.Visible = false
			o.Dist.Visible = false
			o.Tracer.Visible = false
		end
	end

	-- ---------- AIMBOT (wall check + team check built-in) ----------
	if State.Aimbot and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		local mousePos = UIS:GetMouseLocation()
		local best, bestDist = nil, State.AimFOV

		for plr, fd in pairs(frameData) do
			if fd.alive and fd.head and not fd.friendly then
				local hp = Camera:WorldToViewportPoint(fd.head.Position)
				if hp.Z > 0 then
					local d = (Vector2.new(hp.X, hp.Y) - Vector2.new(mousePos.X, mousePos.Y)).Magnitude
					if d < bestDist then
						best, bestDist = fd.head, d
					end
				end
			end
		end

		if best and not isVisible(best.Position, best.Parent) then
			best = nil -- target behind a wall: don't yank the camera
		end

		if best then
			local alpha = math.clamp(1 - (State.AimSmooth / 100), 0.05, 1)
			local goal = CFrame.lookAt(Camera.CFrame.Position, best.Position)
			Camera.CFrame = Camera.CFrame:Lerp(goal, alpha)
		end
	end

	-- ---------- FOV CIRCLE ----------
	-- drawn via tiny ScreenGui ring (works everywhere, no Drawing.Circle quirks)
	if _G.__NovaFovRing then
		_G.__NovaFovRing.Position = UDim2.fromOffset(mousePos.X, mousePos.Y)
		_G.__NovaFovRing.Visible = State.Aimbot
	end

	-- ---------- FLY ----------
	if State.Fly then
		local root = getRoot(LocalPlayer.Character)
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

-- ═══════════ FOV RING (ScreenGui-based, executor-proof) ═══════════
task.spawn(function()
	local ringGui = Instance.new("ScreenGui")
	ringGui.Name = "Nova_FOV"
	ringGui.ResetOnSpawn = false
	ringGui.IgnoreGuiInset = true
	pcall(function() ringGui.Parent = CoreGui end)
	if not ringGui.Parent then ringGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Size = UDim2.fromOffset(240, 240)
	ring.BackgroundTransparency = 1
	ring.Visible = false
	ring.Parent = ringGui
	Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)
	local rs = Instance.new("UIStroke")
	rs.Color = ACCENT
	rs.Thickness = 1.5
	rs.Transparency = 0.4
	rs.Parent = ring
	_G.__NovaFovRing = ring

	-- keep radius synced to the slider
	task.spawn(function()
		while ringGui.Parent do
			ring.Size = UDim2.fromOffset(State.AimFOV * 2, State.AimFOV * 2)
			task.wait(0.2)
		end
	end)
end)

-- ═══════════ SLOW LOOPS ═══════════
task.spawn(function() -- wall fade, throttled
	while true do
		task.wait(0.4)
		if State.ESP and State.WallFade and hasDrawing then
			refreshRayFilter()
			for plr, fd in pairs(frameData) do
				local o = espDraw[plr]
				if o and fd.root and fd.alive then
					o.Blocked = not isVisible(fd.root.Position, fd.char)
				end
			end
		else
			for _, o in pairs(espDraw) do o.Blocked = false end
		end
	end
end)

RunService.Stepped:Connect(function() -- noclip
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

task.spawn(function() -- walkspeed/jump enforcer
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

UIS.JumpRequest:Connect(function()
	if State.InfiniteJump then
		local hum = getHum(LocalPlayer.Character)
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)

LocalPlayer.Idled:Connect(function()
	if State.AntiAFK then
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end
end)

UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == Enum.KeyCode.T and UIS:IsKeyDown(Enum.KeyCode.LeftControl) then
		local mouse = UIS:GetMouseLocation()
		local ray = Camera:ViewportPointToRay(mouse.X, mouse.Y)
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, rayParams)
		local root = getRoot(LocalPlayer.Character)
		if hit and root then
			root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 4, 0))
		end
	end
end)

LocalPlayer.CharacterAdded:Connect(function()
	task.wait(0.5)
	refreshRayFilter()
end)

Players.PlayerRemoving:Connect(function(plr)
	removeEsp(plr)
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
main.Size = UDim2.fromOffset(250, 480)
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
local function toggleMenu() setMenu(not State.MenuOpen) end

-- ═══════════ UI: ORB ═══════════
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

UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.RightShift or k == Enum.KeyCode.Insert or k == Enum.KeyCode.End then
		toggleMenu()
	end
end)

-- ═══════════ UI: ROWS ═══════════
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

-- Draggable slider row: label + live value + click/drag track
local function addSlider(label, key, minV, maxV, callback)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -6, 0, 40)
	row.BackgroundColor3 = Color3.fromRGB(26, 26, 38)
	row.BorderSizePixel = 0
	row.Parent = scroll
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -24, 0, 18)
	txt.Position = UDim2.fromOffset(12, 3)
	txt.BackgroundTransparency = 1
	txt.Text = label
	txt.Font = Enum.Font.GothamMedium
	txt.TextSize = 11
	txt.TextColor3 = Color3.fromRGB(220, 220, 235)
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.Parent = row

	local val = Instance.new("TextLabel")
	val.Size = UDim2.new(0, 60, 0, 18)
	val.Position = UDim2.new(1, -70, 0, 3)
	val.BackgroundTransparency = 1
	val.Text = tostring(State[key])
	val.Font = Enum.Font.GothamBold
	val.TextSize = 11
	val.TextColor3 = ACCENT
	val.TextXAlignment = Enum.TextXAlignment.Right
	val.Parent = row

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -24, 0, 4)
	track.Position = UDim2.fromOffset(12, 27)
	track.BackgroundColor3 = Color3.fromRGB(52, 52, 68)
	track.BorderSizePixel = 0
	track.Parent = row
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(math.clamp((State[key] - minV) / (maxV - minV), 0, 1), 0, 1, 0)
	fill.BackgroundColor3 = ACCENT
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(fill.Size.X.Scale, 0, 0.5, 0)
	knob.Size = UDim2.fromOffset(10, 10)
	knob.BackgroundColor3 = Color3.fromRGB(235, 235, 255)
	knob.BorderSizePixel = 0
	knob.Parent = track
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local function setFromX(px)
		local rel = math.clamp((px - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		local v = math.floor(minV + rel * (maxV - minV) + 0.5)
		if v ~= State[key] then
			State[key] = v
			val.Text = tostring(v)
			fill.Size = UDim2.new(rel, 0, 1, 0)
			knob.Position = UDim2.new(rel, 0, 0.5, 0)
			if callback then pcall(callback, v) end
		end
	end

	local sliding = false
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			setFromX(input.Position.X)
		end
	end)
	track.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = false
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
end

-- ═══════════ TOGGLES ═══════════
addToggle("ESP (boxes + names)", "ESP")
addToggle("Tracers",             "Tracers")
addToggle("Team Check (green allies)", "TeamCheck")
addToggle("ESP Wall Fade",       "WallFade")
addToggle("Aimbot + Wall Check (hold RMB)", "Aimbot")
addToggle("Fly",                 "Fly")
addToggle("Noclip",              "Noclip")
addToggle("Walk Speed",          "SpeedBoost")
addToggle("Jump Boost",          "JumpBoost")
addToggle("Infinite Jump",       "InfiniteJump")
addToggle("Anti-AFK",            "AntiAFK")
addToggle("Fullbright",          "Fullbright", function(on)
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

-- ═══════════ SLIDERS ═══════════
addSlider("Aimbot FOV",        "AimFOV",    30, 400)
addSlider("Aimbot Smoothing",  "AimSmooth", 5, 95)
addSlider("Fly Speed",         "FlySpeed",  20, 250)
addSlider("Walk Speed Value",  "WalkSpeed", 16, 250)

-- ═══════════ BOOT ═══════════
setMenu(true)

pcall(function()
	StarterGui:SetCore("SendNotification", {
		Title = "⭑ Nova Client v" .. VERSION,
		Text  = "Sliders + Team Check live",
		Duration = 6,
	})
end)

print("[NOVA] v" .. VERSION .. " fully initialized. Drawing lib: " .. tostring(hasDrawing))
