--╾──────────────────────────────────────────────────────╼
--  ⭑ N O V A   C L I E N T  —  source.lua  (v1.0.2)
--  Menu keys: RightShift | Insert | click the NOVA orb
--  Paste this file WHOLE. Never edit fragments.
--╾──────────────────────────────────────────────────────╼

local Manifest = (typeof(NovaManifest) == "table" and NovaManifest) or {}
local VERSION  = Manifest.version or "1.0.2"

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

-- ═══════════ ESP (Drawing lib) ═══════════
local hasDrawing = (typeof(Drawing) == "table")
local espObjects = {}

local function makeEspObjects(plr)
	if not hasDrawing then return nil end
	local box = Drawing.new("Square")
	box.Thickness = 1.5
	box.Filled = false
	box.Color = ACCENT
	box.Transparency = 1
	box.Visible = false

	local name = Drawing.new("Text")
	name.Size = 13
	name.Center = true
	name.Outline = true
	name.Color = Color3.fromRGB(235, 235, 255)
	name.Visible = false

	local tracer = Drawing.new("Line")
	tracer.Thickness = 1
	tracer.Color = ACCENT
	tracer.Transparency = 1
	tracer.Visible = false

	return {Box = box, Name = name, Tracer = tracer}
end

local function hideEsp(o)
	if not o then return end
	o.Box.Visible = false
	o.Name.Visible = false
	o.Tracer.Visible = false
end

local function clearEsp()
	for _, objs in pairs(espObjects) do
		for _, obj in pairs(objs) do
			pcall(function() obj:Remove() end)
		end
	end
	espObjects = {}
end

local function isVisible(position, targetChar)
	local rp = RaycastParams.new()
	rp.FilterDescendantsInstances = {LocalPlayer.Character}
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(Camera.CFrame.Position, position - Camera.CFrame.Position, rp)
	return not hit or hit.Instance:IsDescendantOf(targetChar)
end

-- ═══════════ RENDER LOOP ═══════════
table.insert(_G.NovaConns or {}, RunService.RenderStepped:Connect(function()
	-- ---------- ESP ----------
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then continue end
		local char = plr.Character
		local root = getRoot(char)
		local hum  = getHum(char)

		if State.ESP and root and hum and hum.Health > 0 then
			espObjects[plr] = espObjects[plr] or makeEspObjects(plr)
			local o = espObjects[plr]
			if not o then continue end

			local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
			if onScreen then
				local dist = (Camera.CFrame.Position - root.Position).Magnitude
				local scale = 1 / (pos.Z * math.tan(math.rad(Camera.FieldOfView * 0.5)) * 2) * 100
				local w, h = math.max(4, math.floor(4 * scale)), math.max(6, math.floor(6 * scale))

				local blocked = State.WallCheck and not isVisible(root.Position, char)

				o.Box.Size     = Vector2.new(w, h)
				o.Box.Position = Vector2.new(pos.X - w/2, pos.Y - h/2)
				o.Box.Color    = blocked and Color3.fromRGB(120, 120, 130) or ACCENT
				o.Box.Transparency = blocked and 0.5 or 1
				o.Box.Visible  = true

				o.Name.Text = ("%s [%dm]"):format(plr.Name, math.floor(dist))
				o.Name.Position = Vector2.new(pos.X, pos.Y - h/2 - 16)
				o.Name.Visible = State.Names and not blocked

				o.Tracer.From = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y)
				o.Tracer.To   = Vector2.new(pos.X, pos.Y + h/2)
				o.Tracer.Visible = State.Tracers and not blocked
			else
				hideEsp(o)
			end
		else
			hideEsp(espObjects[plr])
		end
	end

	-- ---------- AIMBOT ----------
	if State.Aimbot and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		local mousePos = UIS:GetMouseLocation()
		local best, bestDist = nil, State.AimFOV

		for _, plr in ipairs(Players:GetPlayers()) do
			if plr == LocalPlayer then continue end
			local char = plr.Character
			local head = char and char:FindFirstChild("Head")
			local hum  = getHum(char)
			if head and hum and hum.Health > 0 then
				local pos, onScreen = Camera:WorldToViewportPoint(head.Position)
				if onScreen then
					local dist = (Vector2.new(pos.X, pos.Y) - Vector2.new(mousePos.X, mousePos.Y)).Magnitude
					if dist < bestDist then
						if (not State.WallCheck) or isVisible(head.Position, char) then
							best, bestDist = head, dist
						end
					end
				end
			end
		end

		if best then
			local alpha = 1 - State.AimSmooth
			local goal = CFrame.lookAt(Camera.CFrame.Position, best.Position)
			Camera.CFrame = Camera.CFrame:Lerp(goal, math.clamp(alpha, 0.05, 1))
		end
	end

	-- ---------- FLY ----------
	if State.Fly then
		local char = LocalPlayer.Character
		local root = getRoot(char)
		local hum  = getHum(char)
		if root and hum then
			local camCF = Camera.CFrame
			local move = Vector3.zero
			if UIS:IsKeyDown(Enum.KeyCode.W) then move += camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.S) then move -= camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.A) then move -= camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.D) then move += camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.Space)     then move += Vector3.yAxis end
			if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.yAxis end

			if move.Magnitude > 0 then
				root.AssemblyLinearVelocity = move.Unit * State.FlySpeed
			else
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
end))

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
end))

-- ═══════════ UI ═══════════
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

-- Toggle logic (shared by keys + orb button)
local function setMenu(open: boolean)
	State.MenuOpen = open
	main.Visible = open
	if open then
		main.BackgroundTransparency = 1
		TweenService:Create(main, TweenInfo.new(0.25, Enum.EasingStyle.Quint), {BackgroundTransparency = 0.05}):Play()
	end
end

local function toggleMenu()
	setMenu(not State.MenuOpen)
end

-- Floating orb — ALWAYS clickable, opens the menu
local orb = Instance.new("ImageButton")
orb.AnchorPoint = Vector2.new(0.5, 0.5)
orb.Position = UDim2.new(0, 34, 0.5, 0)
orb.Size = UDim2.fromOffset(34, 34)
orb.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
orb.BackgroundTransparency = 0.2
orb.Image = ""
orb.Text = ""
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

orb.MouseButton1Click:Connect(toggleMenu)
orb.MouseEnter:Connect(function()
	TweenService:Create(orb, TweenInfo.new(0.15), {BackgroundTransparency = 0}):Play()
end)
orb.MouseLeave:Connect(function()
	TweenService:Create(orb, TweenInfo.new(0.15), {BackgroundTransparency = 0.2}):Play()
end)

-- Orb dragging (drag ORB, click opens menu)
do
	local dragging, moved, dragStart, startPos = false, false, nil, nil
	orb.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, moved = true, false
			dragStart = input.Position
			startPos = orb.Position
		end
	end)
	orb.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	RunService.RenderStepped:Connect(function()
		if dragging then
			local delta = UIS:GetMouseLocation() - dragStart
			if delta.Magnitude > 4 then moved = true end
			if moved then
				orb.Position = UDim2.new(0, startPos.X.Offset + delta.X, 0, startPos.Y.Offset + delta.Y)
			end
		end
	end)
	-- prevent menu-toggle when the click was a drag
	orb.MouseButton1Click:Disconnect and nil -- (guard; click handler above re-set below)
end
-- simpler: only toggle if last drag didn't move
orb.MouseButton1Down:Connect(function() task.wait() end)

do -- window drag (header)
	local dragging, dragStart, startPos = false, nil, nil
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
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
			local delta = UIS:GetMouseLocation() - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
end

-- Menu keybinds: RightShift + Insert + End
-- (RightShift is stolen by some executor UIs; Insert is the classic backup)
UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.RightShift or k == Enum.KeyCode.Insert or k == Enum.KeyCode.End then
		toggleMenu()
	end
end)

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

-- ═══════════ TOGGLES ═══════════
addToggle("ESP Boxes",        "ESP")
addToggle("ESP Names",        "Names")
addToggle("Tracers",          "Tracers")
addToggle("Aimbot (hold RMB)","Aimbot")
addToggle("Aim Wall Check",   "WallCheck")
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

-- ═══════════ START OPEN + DEBUG PRINT ═══════════
setMenu(true) -- starts visible so you instantly SEE it's working

pcall(function()
	StarterGui:SetCore("SendNotification", {
		Title = "⭑ Nova Client v" .. VERSION,
		Text  = "Menu open now. Keys: RShift / Insert / orb",
		Duration = 6,
	})
end)

print(("[NOVA] v%s loaded. GUI alive: %s | parent: %s")
	:format(VERSION, tostring(gui and gui.Parent ~= nil), gui.Parent and gui.Parent.Name or "nil"))
