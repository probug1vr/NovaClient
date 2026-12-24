--╾──────────────────────────────────────────────────────╼
--  ⭑ N O V A   C L I E N T  —  source.lua
--  Loaded remotely by loader. This file = every update.
--  Works: universal (character-based games)
--╾──────────────────────────────────────────────────────╼

local Manifest = (typeof(NovaManifest) == "table" and NovaManifest) or {}
local VERSION  = Manifest.version or "1.0.0"

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local StarterGui   = game:GetService("StarterGui")
local Lighting     = game:GetService("Lighting")
local Camera       = workspace.CurrentCamera
local LocalPlayer  = Players.LocalPlayer

local CoreGui = (gethui and gethui()) or game:GetService("CoreGui")

-- ═══════════ STATE ═══════════
local State = {
	ESP          = false,
	Names        = true,
	Tracers      = false,
	Aimbot       = false,
	AimSmooth    = 0.25,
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
}

local connections = {}

-- ═══════════ DRAWING HELPERS (Drawing lib w/ Instance fallback) ═══════════
local hasDrawing = (typeof(Drawing) == "table")
local espObjects = {} -- [player] = {box, name, tracer, highlight}

local function makeEspObjects(plr)
	if not hasDrawing then return {} end
	local box = Drawing.new("Square")
	box.Thickness = 1.5
	box.Filled = false
	box.Color = Color3.fromRGB(126, 87, 255)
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
	tracer.Color = Color3.fromRGB(126, 87, 255)
	tracer.Transparency = 1
	tracer.Visible = false

	return {Box = box, Name = name, Tracer = tracer}
end

local function clearEsp()
	for plr, objs in pairs(espObjects) do
		for _, obj in pairs(objs) do
			pcall(function() obj:Remove() end)
		end
	end
	espObjects = {}
end

local function getRoot(char)
	return char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
end

local function getHum(char)
	return char and char:FindFirstChildOfClass("Humanoid")
end

-- ═══════════ RENDER LOOP ═══════════
table.insert(connections, RunService.RenderStepped:Connect(function()
	-- ---------- ESP ----------
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then continue end
		local char = plr.Character
		local root = getRoot(char)
		local hum  = getHum(char)

		if State.ESP and root and hum and hum.Health > 0 then
			espObjects[plr] = espObjects[plr] or makeEspObjects(plr)
			local o = espObjects[plr]

			local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
			if onScreen then
				local dist = (Camera.CFrame.Position - root.Position).Magnitude
				local scale = 1 / (pos.Z * math.tan(math.rad(Camera.FieldOfView * 0.5)) * 2) * 100
				local w, h = math.floor(4 * scale), math.floor(6 * scale)

				-- wall check
				local rayParams = RaycastParams.new()
				rayParams.FilterDescendantsInstances = {LocalPlayer.Character}
				rayParams.FilterType = Enum.RaycastFilterType.Exclude
				local blocked = false
				if State.WallCheck then
					local hit = workspace:Raycast(Camera.CFrame.Position, root.Position - Camera.CFrame.Position, rayParams)
					blocked = hit and not hit.Instance:IsDescendantOf(char)
				end

				o.Box.Size   = Vector2.new(w, h)
				o.Box.Position = Vector2.new(pos.X - w/2, pos.Y - h/2)
				o.Box.Color  = blocked and Color3.fromRGB(120, 120, 130) or Color3.fromRGB(126, 87, 255)
				o.Box.Transparency = blocked and 0.5 or 1
				o.Box.Visible = true

				o.Name.Text = ("%s [%dm]"):format(plr.Name, math.floor(dist))
				o.Name.Position = Vector2.new(pos.X, pos.Y - h/2 - 16)
				o.Name.Visible = State.Names and not blocked

				o.Tracer.From = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y)
				o.Tracer.To   = Vector2.new(pos.X, pos.Y + h/2)
				o.Tracer.Visible = State.Tracers and not blocked
			else
				o.Box.Visible = false
				o.Name.Visible = false
				o.Tracer.Visible = false
			end
		elseif espObjects[plr] then
			local o = espObjects[plr]
			o.Box.Visible = false
			o.Name.Visible = false
			o.Tracer.Visible = false
		end
	end

	-- ---------- AIMBOT ----------
	if State.Aimbot and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		local best, bestDist = nil, State.AimFOV
		local mousePos = UIS:GetMouseLocation()
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr == LocalPlayer then continue end
			local char = plr.Character
			local head = char and char:FindFirstChild("Head")
			local hum  = getHum(char)
			if head and hum and hum.Health > 0 then
				local pos, onScreen = Camera:WorldToViewportPoint(head.Position)
				if onScreen then
					local screenPos = Vector2.new(pos.X, pos.Y)
					local dist = (screenPos - Vector2.new(mousePos.X, mousePos.Y)).Magnitude
					if dist < bestDist then
						if State.WallCheck then
							local rp = RaycastParams.new()
							rp.FilterDescendantsInstances = {LocalPlayer.Character}
							rp.FilterType = Enum.RaycastFilterType.Exclude
							local hit = workspace:Raycast(Camera.CFrame.Position, head.Position - Camera.CFrame.Position, rp)
							if hit and not hit.Instance:IsDescendantOf(char) then continue end
						end
						best, bestDist = head, dist
					end
				end
			end
		end
		if best then
			local target = Camera:WorldToViewportPoint(best.Position)
			local mouse   = UIS:GetMouseLocation()
			local dx = (target.X - mouse.X) * State.AimSmooth
			local dy = (target.Y - mouse.Y) * State.AimSmooth
			mousemoverscroll and mousemoverscroll(dx, dy) -- silent, doesn't fight user cam hard
		end
	end

	-- ---------- FLY ----------
	local char = LocalPlayer.Character
	local root = getRoot(char)
	if State.Fly and root then
		local hum = getHum(char)
		if hum then
			local camCF = Camera.CFrame
			local move = Vector3.zero
			if UIS:IsKeyDown(Enum.KeyCode.W) then move += camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.S) then move -= camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.A) then move -= camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.D) then move += camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
			if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.yAxis end
			root.AssemblyLinearVelocity = move.Unit * State.FlySpeed * (move.Magnitude > 0 and 1 or 0) + Vector3.new(0, 2, 0)
		end
	end
end))

-- ═══════════ SERVER-SIDE STYLE LOOPS ═══════════
table.insert(connections, RunService.Stepped:Connect(function()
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
end))

-- Speed/Jump enforcement
task.spawn(function()
	while true do
		task.wait(0.5)
		local char = LocalPlayer.Character
		local hum = getHum(char)
		if hum then
			if State.SpeedBoost then hum.WalkSpeed = State.WalkSpeed end
			if State.JumpBoost  then hum.UseJumpPower = true; hum.JumpPower = State.JumpPower end
		end
	end
end)

-- Infinite Jump
table.insert(connections, UIS.JumpRequest:Connect(function()
	if State.InfiniteJump then
		local char = LocalPlayer.Character
		local hum = getHum(char)
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end))

-- Anti-AFK
if State.AntiAFK then
	local vu = game:GetService("VirtualUser")
	LocalPlayer.Idled:Connect(function()
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end)
end

-- ═══════════ FOV CIRCLE ═══════════
local fovCircle = hasDrawing and Drawing.new("Circle") or nil
if fovCircle then
	fovCircle.Thickness = 1.5
	fovCircle.NumSides = 60
	fovCircle.Radius = State.AimFOV
	fovCircle.Filled = false
	fovCircle.Transparency = 0.6
	fovCircle.Color = Color3.fromRGB(126, 87, 255)
	fovCircle.Visible = false
end
table.insert(connections, RunService.RenderStepped:Connect(function()
	if fovCircle then
		fovCircle.Radius = State.AimFOV
		fovCircle.Position = UIS:GetMouseLocation()
		fovCircle.Visible = State.Aimbot
	end
end))

-- ═══════════ UI (compact Nova menu) ═══════════
local gui = Instance.new("ScreenGui")
gui.Name = "Nova_" .. VERSION
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
gui.Parent = CoreGui

local main = Instance.new("Frame")
main.AnchorPoint = Vector2.new(0, 0.5)
main.Position = UDim2.new(0, 20, 0.5, 0)
main.Size = UDim2.fromOffset(240, 420)
main.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
main.BackgroundTransparency = 0.05
main.Active = true
main.Draggable = true
main.Visible = false
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(126, 87, 255); stroke.Thickness = 1; stroke.Transparency = 0.4; stroke.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 38)
title.BackgroundTransparency = 1
title.Text = "⭑ NOVA CLIENT  v" .. VERSION
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextColor3 = Color3.fromRGB(196, 181, 255)
title.Parent = main

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(10, 42)
scroll.Size = UDim2.new(1, -20, 1, -54)
scroll.BackgroundTransparency = 1
scroll.ScrollBarThickness = 3
scroll.ScrollBarImageColor3 = Color3.fromRGB(126, 87, 255)
scroll.CanvasSize = UDim2.new()
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = main
local layout = Instance.new("UIListLayout", scroll)
layout.Padding = UDim.new(0, 6)

local function addToggle(label, key, callback)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -6, 0, 30)
	btn.BackgroundColor3 = Color3.fromRGB(26, 26, 38)
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = scroll
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(1, -16, 0.5, 0)
	dot.Size = UDim2.fromOffset(8, 8)
	dot.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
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
			BackgroundColor3 = State[key] and Color3.fromRGB(126, 87, 255) or Color3.fromRGB(60, 60, 80),
			Size = UDim2.fromOffset(State[key] and 10 or 8, State[key] and 10 or 8),
		}):Play()
	end
	refresh()

	btn.MouseButton1Click:Connect(function()
		State[key] = not State[key]
		refresh()
		pcall(function() if callback then callback(State[key]) end end)
	end)
end

-- === register all toggles ===
addToggle("ESP Boxes",       "ESP")
addToggle("ESP Names + HP",  "Names")
addToggle("Tracers",         "Tracers")
addToggle("Aimbot (hold RMB)","Aimbot")
addToggle("Aim Wall Check",  "WallCheck")
addToggle("Fly [WASD+Crtl]", "Fly")
addToggle("Noclip",          "Noclip")
addToggle("Walk Speed",      "SpeedBoost")
addToggle("Jump Boost",      "JumpBoost")
addToggle("Infinite Jump",   "InfiniteJump")
addToggle("Anti-AFK",        "AntiAFK")
addToggle("Fullbright",      "Fullbright", function(on)
	if on then
		Lighting.Brightness = 2.2; Lighting.ClockTime = 14; Lighting.FogEnd = 1e6
		Lighting.GlobalShadows = false; Lighting.Ambient = Color3.fromRGB(140,140,140)
	else
		Lighting.Brightness = 1; Lighting.GlobalShadows = true
		Lighting.Ambient = Color3.fromRGB(70,70,70)
	end
end)

-- Click TP (T key)
table.insert(connections, UIS.InputBegan:Connect(function(input, gpe)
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

-- UI toggle key: RightShift
UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
		main.Visible = not main.Visible
	end
end)

-- Welcome notification
task.spawn(function()
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "⭑ Nova Client v" .. VERSION,
			Text  = "Loaded! Press RightShift for menu.",
			Duration = 6,
		})
	end)
end)

print("[NOVA] v" .. VERSION .. " fully initialized.")
