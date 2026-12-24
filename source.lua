--╾──────────────────────────────────────────────────────╼
--  ⭑ N O V A   C L I E N T  —  source.lua  (v1.9.0)
--  AIMBOT: engine ported from Exunys/Aimbot-V3 (CC0, credit
--  Exunys) — sticky lock + mousemoverel native movement +
--  MouseDeltaSensitivity lock. Nova wall check retained.
--  Paste this file WHOLE. Never edit fragments.
--╾──────────────────────────────────────────────────────╼

local Manifest = (typeof(NovaManifest) == "table" and NovaManifest) or {}
local VERSION  = Manifest.version or "1.9.0"

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local StarterGui   = game:GetService("StarterGui")
local Lighting     = game:GetService("Lighting")
local VirtualUser  = game:GetService("VirtualUser")
local Camera       = workspace.CurrentCamera
local LocalPlayer  = Players.LocalPlayer
local Mouse        = LocalPlayer:GetMouse()

local CoreGui = (gethui and gethui()) or game:GetService("CoreGui")
local IS_TOUCH = UIS.TouchEnabled and not UIS.KeyboardEnabled

-- ═══════════ STATE ═══════════
local State = {
	ESP          = false,
	Tracers      = false,
	Aimbot       = false,
	TeamCheck    = false,
	AimSmooth    = 35,   -- 5 = laser lock, 95 = gentle glide
	AimFOV       = 120,
	WallFade     = true,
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
	FlyUp        = false,
	FlyDown      = false,
}

local Original = { WalkSpeed = nil, JumpPower = nil, Lighting = {} }
local LIGHT_PROPS = {"Brightness", "ClockTime", "FogEnd", "GlobalShadows", "Ambient"}

local function captureOriginals()
	local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if hum and not Original.WalkSpeed then
		Original.WalkSpeed = hum.WalkSpeed
		Original.JumpPower = hum.UseJumpPower and hum.JumpPower or 50
	end
	if not Original._lit then
		Original._lit = true
		for _, p in ipairs(LIGHT_PROPS) do
			Original.Lighting[p] = Lighting[p]
		end
	end
end

local ACCENT   = Color3.fromRGB(126, 87, 255)
local FRIENDLY = Color3.fromRGB(72, 220, 144)
local LOCKED_C = Color3.fromRGB(255, 150, 150)
local OCCLUDED = Color3.fromRGB(130, 130, 145)

-- ═══════════ HELPERS ═══════════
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

local function isFriendly(plr)
	return State.TeamCheck and plr.Team ~= nil and plr.Team == LocalPlayer.Team
end

-- ═══════════════════════════════════════════════════════
--  AIMBOT ENGINE — ported from Exunys/Aimbot-V3 (CC0 1.0)
--  https://github.com/Exunys/Aimbot-V3 — credit Exunys.
--  Adapted: Nova State/UI integration + Nova wall check.
-- ═══════════════════════════════════════════════════════
local mousemoverel = (typeof(mousemoverel) == "function" and mousemoverel)
	or (typeof(Input) == "table" and Input and Input.MouseMove)
	or nil

local Aim = {
	Locked           = nil,   -- sticky target (Player)
	RequiredDistance = 2000,
	ActiveTween      = nil,
	SensCaptured     = false,
}

local function cancelLock()
	Aim.Locked = nil
	if Aim.ActiveTween then
		Aim.ActiveTween:Cancel()
		Aim.ActiveTween = nil
	end
	pcall(function() UIS.MouseDeltaSensitivity = 1 end)
	Aim.SensCaptured = false
end

local function obscured(partPos)
	-- Nova wall check: raycast cam→part; anything not belonging to
	-- either character counts as blocking.
	local rp = RaycastParams.new()
	local bl = {}
	if LocalPlayer.Character then bl[#bl + 1] = LocalPlayer.Character end
	if Aim.Locked and Aim.Locked.Character then
		for _, d in ipairs(Aim.Locked.Character:GetDescendants()) do bl[#bl + 1] = d end
	end
	rp.FilterDescendantsInstances = bl
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(Camera.CFrame.Position, partPos - Camera.CFrame.Position, rp)
	if hit then
		local tgtChar = Aim.Locked and Aim.Locked.Character
		local ownChar = LocalPlayer.Character
		local inst = hit.Instance
		local isOwn = ownChar and inst:IsDescendantOf(ownChar)
		local isTgt = tgtChar and inst:IsDescendantOf(tgtChar)
		return not (isOwn or isTgt)
	end
	return false
end

-- Port of Exunys GetClosestPlayer, with sticky-lock behavior
local function getClosest(auxiliary)
	if not Aim.Locked or auxiliary then
		local best, bestDist = nil, State.AimFOV
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer then
				local char = plr.Character
				local head = getHead(char)
				local hum  = getHum(char)
				if head and hum and hum.Health > 0 and not isFriendly(plr) then
					local pos = Camera:WorldToViewportPoint(head.Position)
					if pos.Z > 0 then
						local dist = (UIS:GetMouseLocation() - Vector2.new(pos.X, pos.Y)).Magnitude
						if dist < bestDist then
							best, bestDist = plr, dist
						end
					end
				end
			end
		end

		if best and obscured(getHead(best.Character).Position) then
			best = nil
		end

		if not auxiliary and best then
			Aim.Locked = best
			Aim.RequiredDistance = bestDist
		end
		return best
	end

	-- sticky: drop the lock only when target escapes the FOV or dies
	local char = Aim.Locked.Character
	local head = getHead(char)
	local hum  = getHum(char)
	if not head or not hum or hum.Health <= 0 then
		cancelLock()
		return nil
	end
	local pos = Camera:WorldToViewportPoint(head.Position)
	local dist = (UIS:GetMouseLocation() - Vector2.new(pos.X, pos.Y)).Magnitude
	if dist > State.AimFOV then
		cancelLock()
		return nil
	end
	return Aim.Locked
end

-- Port of Exunys core lock step
local function aimbotStep()
	local locked = getClosest(false)
	if not locked then return end

	local char = locked.Character
	local head = getHead(char)
	if not head then cancelLock() return end
	if obscured(head.Position) then
		-- wall in the way: hold position (cam free) but keep the lock memory brief
		return
	end

	local targetV3 = head.Position
	local screen, onScreen = Camera:WorldToViewportPoint(targetV3)
	local mouse = UIS:GetMouseLocation()

	--平滑 mapping: AimSmooth 5..95 -> divisor 1..5 for mousemoverel, tween len 0..~1.4s for camera
	local t = (State.AimSmooth - 5) / 90 -- 0..1

	if mousemoverel then
		-- NATIVE MODE: moves real mouse input. The game engine does the rest —
		-- zero fighting with camera controllers. This is why Exunys feels clean.
		local sens2 = 1 + t * 4 -- 1 (laser) .. 5 (gentle)
		mousemoverel((screen.X - mouse.X) / sens2, (screen.Y - mouse.Y) / sens2)
	else
		-- CAMERA MODE: tween the camera, mute mouse influence during the tween
		local duration = 0.1 + t * 1.3
		if not Aim.SensCaptured then
			pcall(function() UIS.MouseDeltaSensitivity = 0 end)
			Aim.SensCaptured = true
		end
		if Aim.ActiveTween then
			Aim.ActiveTween:Cancel()
		end
		Aim.ActiveTween = TweenService:Create(
			Camera,
			TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ CFrame = CFrame.new(Camera.CFrame.Position, targetV3) }
		)
		Aim.ActiveTween:Play()
	end
end
-- ═══════════ END PORTED AIMBOT ENGINE ═══════════

-- ═══════════ TRUE-FIT BOX ═══════════
local CORNER_OFFSETS = {
	Vector3.new( 1,  1,  1), Vector3.new( 1,  1, -1),
	Vector3.new( 1, -1,  1), Vector3.new( 1, -1, -1),
	Vector3.new(-1,  1,  1), Vector3.new(-1,  1, -1),
	Vector3.new(-1, -1,  1), Vector3.new(-1, -1, -1),
}

local function computeBoxScreen(char)
	local cf, size
	local ok = pcall(function() cf, size = char:GetBoundingBox() end)
	if not ok or not cf then
		local root = getRoot(char)
		if not root then return nil end
		cf, size = root.CFrame, Vector3.new(3.5, 6, 1.5)
	end

	size = size / 2
	local minX, minY = math.huge, math.huge
	local maxX, maxY = -math.huge, -math.huge
	local sumX, sumY, count = 0, 0, 0

	for _, off in ipairs(CORNER_OFFSETS) do
		local sp = Camera:WorldToViewportPoint(cf * (size * off))
		if sp.Z > 0 then
			sumX += sp.X; sumY += sp.Y; count += 1
			if sp.X < minX then minX = sp.X end
			if sp.Y < minY then minY = sp.Y end
			if sp.X > maxX then maxX = sp.X end
			if sp.Y > maxY then maxY = sp.Y end
		end
	end

	if count == 0 then return nil end
	local cx, cy = sumX / count, sumY / count

	local vp = Camera.ViewportSize
	minX = math.clamp(minX, 0, vp.X); maxX = math.clamp(maxX, 0, vp.X)
	minY = math.clamp(minY, 0, vp.Y); maxY = math.clamp(maxY, 0, vp.Y)
	if (maxX - minX) < 2 then maxX = minX + 2 end
	if (maxY - minY) < 4 then maxY = minY + 4 end

	return minX, minY, maxX, maxY, cx, cy
end

-- ═══════════ ESP DRAWINGS ═══════════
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

local function hideRow(o)
	if not o then return end
	pcall(function() o.Box.Visible = false end)
	pcall(function() o.Name.Visible = false end)
	pcall(function() o.Dist.Visible = false end)
	pcall(function() o.Tracer.Visible = false end)
end

local function removeEsp(plr)
	local o = espDraw[plr]
	if o then
		hideRow(o)
		for _, d in pairs(o) do
			if typeof(d) == "table" and d.Remove then pcall(function() d:Remove() end) end
		end
		espDraw[plr] = nil
	end
end

local function hideAllEsp()
	for _, o in pairs(espDraw) do hideRow(o) end
end

local function getEsp(plr)
	local o = espDraw[plr]
	if o then return o end
	o = {
		Box      = newDrawing("Square", { Thickness = 2, Filled = false, Color = ACCENT, Transparency = 1 }),
		Name     = newDrawing("Text",   { Size = IS_TOUCH and 17 or 15, Center = true, Outline = true, Color = Color3.fromRGB(240, 240, 255), Font = 2 }),
		Dist     = newDrawing("Text",   { Size = IS_TOUCH and 14 or 12, Center = true, Outline = true, Color = ACCENT, Font = 2 }),
		Tracer   = newDrawing("Line",   { Thickness = 1.5, Color = ACCENT, Transparency = 1 }),
		Blocked  = false,
		Alive    = false,
		Bound    = nil,
		BoundAt  = 0,
	}
	espDraw[plr] = o
	return o
end

-- ═══════════ LIFECYCLE ═══════════
local function bindCharacter(plr, char)
	local o = getEsp(plr)
	o.Bound = char
	o.BoundAt = os.clock()
	o.Blocked = false

	local hum = char:WaitForChild("Humanoid", 8)
	if hum then
		o.Alive = hum.Health > 0
		hum.Died:Connect(function()
			o.Alive = false
			hideRow(o)
			if Aim.Locked == plr then cancelLock() end
		end)
		hum.HealthChanged:Connect(function(hp)
			if State.ESP and o.Alive and o.Box.Visible then
				o.Name.Text = ("%s · %d%%"):format(plr.DisplayName, math.floor(hp / math.max(hum.MaxHealth, 1) * 100 + 0.5))
			end
		end)
	else
		o.Alive = false
	end
end

for _, plr in ipairs(Players:GetPlayers()) do
	if plr ~= LocalPlayer then
		if plr.Character then task.spawn(bindCharacter, plr, plr.Character) end
		plr.CharacterAdded:Connect(function(char)
			task.wait(0.1)
			bindCharacter(plr, char)
		end)
	end
end

Players.PlayerAdded:Connect(function(plr)
	if plr == LocalPlayer then return end
	getEsp(plr)
	if plr.Character then task.spawn(bindCharacter, plr, plr.Character) end
	plr.CharacterAdded:Connect(function(char)
		task.wait(0.1)
		bindCharacter(plr, char)
	end)
end)

Players.PlayerRemoving:Connect(function(plr)
	if Aim.Locked == plr then cancelLock() end
	removeEsp(plr)
end)

LocalPlayer.CharacterAdded:Connect(function()
	task.wait(0.5)
	refreshRayFilter()
	Original.WalkSpeed = nil
	Original.JumpPower = nil
end)

-- ═══════════ WALL FADE LOOP ═══════════
task.spawn(function()
	while true do
		task.wait(0.4)
		if State.ESP and State.WallFade and hasDrawing then
			refreshRayFilter()
			for plr, o in pairs(espDraw) do
				if o.Alive and o.Bound and o.Bound:IsDescendantOf(workspace) then
					local root = getRoot(o.Bound)
					if root then
						o.Blocked = not isVisible(root.Position, o.Bound)
					end
				else
					o.Blocked = false
				end
			end
		else
			for _, o in pairs(espDraw) do o.Blocked = false end
		end
	end
end)

-- ═══════════ RENDER LOOP ═══════════
RunService.RenderStepped:Connect(function(deltaTime)
	local camPos = Camera.CFrame.Position
	local vpX, vpY = Camera.ViewportSize.X, Camera.ViewportSize.Y
	local wantEsp = State.ESP and hasDrawing

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local o = getEsp(plr)

			if o.Bound and not o.Bound:IsDescendantOf(workspace) then
				o.Alive = false
				hideRow(o)
			end

			if wantEsp and char and o.Alive and o.Bound == char then
				local root = getRoot(char)
				local hum = getHum(char)
				local aliveByHp
				if hum then
					aliveByHp = hum.Health > 0
				else
					aliveByHp = (os.clock() - o.BoundAt) < 3
				end

				if aliveByHp and root then
					local minX, minY, maxX, maxY, cx, cy = computeBoxScreen(char)

					if minX then
						local friendly = isFriendly(plr)
						local baseColor = friendly and FRIENDLY or ACCENT
						local isLocked = (Aim.Locked == plr)
						local boxColor = isLocked and LOCKED_C or baseColor

						o.Box.Size     = Vector2.new(maxX - minX, maxY - minY)
						o.Box.Position = Vector2.new(minX, minY)
						o.Box.Color    = o.Blocked and OCCLUDED or boxColor
						o.Box.Transparency = 1
						o.Box.Visible  = true

						o.Name.Text = plr.DisplayName .. (friendly and " ●" or "") .. (isLocked and " ⊙" or "")
						o.Name.Position = Vector2.new(cx, minY - 16)
						o.Name.Visible = true

						o.Dist.Text = math.floor((camPos - root.Position).Magnitude + 0.5) .. "m"
						o.Dist.Position = Vector2.new(cx, maxY + 4)
						o.Dist.Visible = true

						if State.Tracers then
							o.Tracer.From = Vector2.new(vpX / 2, vpY)
							o.Tracer.To   = Vector2.new(cx, maxY)
							o.Tracer.Color = boxColor
							o.Tracer.Transparency = 1
							o.Tracer.Visible = true
						else
							o.Tracer.Visible = false
						end
					else
						hideRow(o)
					end
				else
					hideRow(o)
				end
			else
				hideRow(o)
			end
		end
	end

	for plr in pairs(espDraw) do
		if not plr.Parent then removeEsp(plr) end
	end

	-- ---------- AIMBOT (ported Exunys engine) ----------
	if State.Aimbot and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		aimbotStep()
	else
		if Aim.Locked then cancelLock() end
	end

	-- ---------- FOV RING (red when locked, Exunys behavior) ----------
	if _G.__NovaFovRing then
		local mp = UIS:GetMouseLocation()
		_G.__NovaFovRing.Position = UDim2.fromOffset(mp.X, mp.Y)
		_G.__NovaFovRing.Visible = State.Aimbot
		pcall(function()
			_G.__NovaFovRing.UIStroke.Color = (Aim.Locked and LOCKED_C) or ACCENT
		end)
	end

	-- ---------- FLY ----------
	if State.Fly then
		local char = LocalPlayer.Character
		local root = getRoot(char)
		local hum = getHum(char)
		if root and hum then
			local camCF = Camera.CFrame
			local move = Vector3.zero
			if UIS:IsKeyDown(Enum.KeyCode.W) then move += camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.S) then move -= camCF.LookVector end
			if UIS:IsKeyDown(Enum.KeyCode.A) then move -= camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.D) then move += camCF.RightVector end
			if UIS:IsKeyDown(Enum.KeyCode.Space) or State.FlyUp then move += Vector3.yAxis end
			if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or State.FlyDown then move -= Vector3.yAxis end

			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero

			if move.Magnitude > 0 then
				root.CFrame = root.CFrame + (move.Unit * State.FlySpeed * deltaTime)
			end

			local rot = root.CFrame.Rotation
			local yaw = math.atan2(-rot.LookVector.X, -rot.LookVector.Z)
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
		end
	end
end)

-- ═══════════ ENFORCE / RESTORE ═══════════
RunService.Stepped:Connect(function()
	local char = LocalPlayer.Character
	local hum = getHum(char)
	if not hum then return end

	if State.Noclip and char then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
			end
		end
	end

	if State.SpeedBoost then
		if not Original.WalkSpeed and hum.WalkSpeed ~= State.WalkSpeed then
			Original.WalkSpeed = hum.WalkSpeed
		end
		hum.WalkSpeed = State.WalkSpeed
	end

	if State.JumpBoost then
		if not Original.JumpPower then
			Original.JumpPower = hum.UseJumpPower and hum.JumpPower or 50
		end
		hum.UseJumpPower = true
		hum.JumpPower = State.JumpPower
	end
end)

local function restoreDefaults()
	local hum = getHum(LocalPlayer.Character)
	if hum then
		hum.WalkSpeed = Original.WalkSpeed or 16
		if Original.JumpPower then
			hum.UseJumpPower = true
			hum.JumpPower = Original.JumpPower
		end
	end
	Original.WalkSpeed = nil
	Original.JumpPower = nil
end

for _, prop in ipairs(LIGHT_PROPS) do
	pcall(function() Original.Lighting[prop] = Original.Lighting[prop] or Lighting[prop] end)
end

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
		local mouseLoc = UIS:GetMouseLocation()
		local ray = Camera:ViewportPointToRay(mouseLoc.X, mouseLoc.Y)
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, rayParams)
		local root = getRoot(LocalPlayer.Character)
		if hit and root then
			root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 4, 0))
		end
	end
end)

-- ═══════════ MOBILE FLY BUTTONS ═══════════
task.spawn(function()
	if not IS_TOUCH then return end
	local flyGui = Instance.new("ScreenGui")
	flyGui.Name = "Nova_MobileFly"
	flyGui.ResetOnSpawn = false
	flyGui.IgnoreGuiInset = true
	pcall(function() flyGui.Parent = CoreGui end)
	if not flyGui.Parent then flyGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Position = UDim2.new(1, -14, 1, -110)
	holder.Size = UDim2.fromOffset(76, 130)
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.Parent = flyGui

	local function makeBtn(txt, yPos)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(64, 56)
		b.Position = UDim2.new(0, 6, 0, yPos)
		b.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
		b.BackgroundTransparency = 0.25
		b.Text = txt
		b.Font = Enum.Font.GothamBold
		b.TextSize = 22
		b.TextColor3 = Color3.fromRGB(196, 181, 255)
		b.AutoButtonColor = false
		b.Parent = holder
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 12)
		local bs = Instance.new("UIStroke")
		bs.Color = ACCENT; bs.Thickness = 1.2; bs.Transparency = 0.4; bs.Parent = b
		return b
	end

	local btnUp   = makeBtn("▲", 0)
	local btnDown = makeBtn("▼", 74)
	btnUp.MouseButton1Down:Connect(function()   State.FlyUp = true   end)
	btnUp.MouseButton1Up:Connect(function()     State.FlyUp = false  end)
	btnUp.MouseLeave:Connect(function()         State.FlyUp = false  end)
	btnDown.MouseButton1Down:Connect(function() State.FlyDown = true end)
	btnDown.MouseButton1Up:Connect(function()   State.FlyDown = false end)
	btnDown.MouseLeave:Connect(function()       State.FlyDown = false end)

	_G.__NovaFlyHolder = holder
end)

-- ═══════════ UI: WINDOW ═══════════
local SCALE = IS_TOUCH and 1.25 or 1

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
main.Size = UDim2.fromOffset(250 * SCALE, 500 * SCALE)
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
header.Size = UDim2.new(1, 0, 0, 38 * SCALE)
header.BackgroundTransparency = 1
header.Parent = main

local title = Instance.new("TextLabel")
title.Size = UDim2.fromScale(1, 1)
title.BackgroundTransparency = 1
title.Text = "⭑ NOVA CLIENT  v" .. VERSION
title.Font = Enum.Font.GothamBold
title.TextSize = math.floor(14 * SCALE)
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

local ORB_SIZE = IS_TOUCH and 48 or 34
local orb = Instance.new("ImageButton")
orb.AnchorPoint = Vector2.new(0.5, 0.5)
orb.Position = UDim2.new(0, ORB_SIZE, 0.5, 0)
orb.Size = UDim2.fromOffset(ORB_SIZE, ORB_SIZE)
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
orbLabel.TextSize = math.floor(ORB_SIZE * 0.5)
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
			if delta.Magnitude > 6 then moved = true end
			if moved then
				orb.Position = UDim2.new(0, startPos.X.Offset + delta.X, 0, startPos.Y.Offset + delta.Y)
			end
		end
	end)
end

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
scroll.Position = UDim2.fromOffset(10, 42 * SCALE)
scroll.Size = UDim2.new(1, -20, 1, -54 * SCALE)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.ScrollBarImageColor3 = ACCENT
scroll.CanvasSize = UDim2.new()
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = main
local layout = Instance.new("UIListLayout", scroll)
layout.Padding = UDim.new(0, 6)

local ROW_H = math.floor(30 * SCALE)

local function addToggle(label, key, callback)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -6, 0, ROW_H)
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
	txt.TextSize = math.floor(12 * SCALE)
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
		if callback then pcall(callback, State[key], State) end
	end)
end

local function addSlider(label, key, minV, maxV, callback)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -6, 0, 40 * SCALE)
	row.BackgroundColor3 = Color3.fromRGB(26, 26, 38)
	row.BorderSizePixel = 0
	row.Parent = scroll
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -24, 0, 18 * SCALE)
	txt.Position = UDim2.fromOffset(12, 3)
	txt.BackgroundTransparency = 1
	txt.Text = label
	txt.Font = Enum.Font.GothamMedium
	txt.TextSize = math.floor(11 * SCALE)
	txt.TextColor3 = Color3.fromRGB(220, 220, 235)
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.Parent = row

	local val = Instance.new("TextLabel")
	val.Size = UDim2.new(0, 60, 0, 18 * SCALE)
	val.Position = UDim2.new(1, -70, 0, 3)
	val.BackgroundTransparency = 1
	val.Text = tostring(State[key])
	val.Font = Enum.Font.GothamBold
	val.TextSize = math.floor(11 * SCALE)
	val.TextColor3 = ACCENT
	val.TextXAlignment = Enum.TextXAlignment.Right
	val.Parent = row

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -24, 0, IS_TOUCH and 10 or 4)
	track.Position = UDim2.fromOffset(12, 27 * SCALE)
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
	knob.Size = UDim2.fromOffset(IS_TOUCH and 16 or 10, IS_TOUCH and 16 or 10)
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
addToggle("ESP (boxes + names)", "ESP", function(on)
	if not on then hideAllEsp() end
end)
addToggle("Tracers", "Tracers", function(on)
	if not on then hideAllEsp() end
end)
addToggle("Team Check (green allies)", "TeamCheck")
addToggle("ESP Wall Fade", "WallFade", function(on)
	if not on then
		for _, o in pairs(espDraw) do o.Blocked = false end
	end
end)
addToggle("Aimbot (hold RMB)", "Aimbot", function(on)
	if not on then cancelLock() end
end)
addToggle("Fly", "Fly", function(on)
	if not on and _G.__NovaFlyHolder then
		_G.__NovaFlyHolder.Visible = false
		State.FlyUp, State.FlyDown = false, false
		local root = getRoot(LocalPlayer.Character)
		if root then root.AssemblyLinearVelocity = Vector3.zero end
	end
end)
addToggle("Noclip", "Noclip", function(on)
	if not on then
		local char = LocalPlayer.Character
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					part.CanCollide = part.Name ~= "HumanoidRootPart"
				end
			end
		end
	end
end)
addToggle("Walk Speed", "SpeedBoost", function(on)
	if on then captureOriginals() else restoreDefaults() end
end)
addToggle("Jump Boost", "JumpBoost", function(on)
	if on then captureOriginals()
	else
		local hum = getHum(LocalPlayer.Character)
		if hum and Original.JumpPower then
			hum.UseJumpPower = true
			hum.JumpPower = Original.JumpPower
		end
	end
end)
addToggle("Infinite Jump", "InfiniteJump")
addToggle("Anti-AFK", "AntiAFK")
addToggle("Fullbright", "Fullbright", function(on)
	if on then
		captureOriginals()
		Lighting.Brightness = 2.2
		Lighting.ClockTime = 14
		Lighting.FogEnd = 1e6
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(140, 140, 140)
	else
		for _, p in ipairs(LIGHT_PROPS) do
			if Original.Lighting[p] ~= nil then
				pcall(function() Lighting[p] = Original.Lighting[p] end)
			end
		end
	end
end)

-- ═══════════ SLIDERS ═══════════
addSlider("Aimbot FOV",       "AimFOV",    30, 400)
addSlider("Aimbot Smoothing", "AimSmooth", 5, 95)
addSlider("Fly Speed",        "FlySpeed",  20, 250)
addSlider("Walk Speed Value", "WalkSpeed", 16, 250)

-- ═══════════ FLY SYNC + FOV RING ═══════════
task.spawn(function()
	while true do
		task.wait(0.3)
		if _G.__NovaFlyHolder then
			_G.__NovaFlyHolder.Visible = State.Fly
		end
	end
end)

task.spawn(function()
	local ringGui = Instance.new("ScreenGui")
	ringGui.Name = "Nova_FOV"
	ringGui.ResetOnSpawn = false
	ringGui.IgnoreGuiInset = true
	pcall(function() ringGui.Parent = CoreGui end)
	if not ringGui.Parent then ringGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Size = UDim2.fromOffset(State.AimFOV * 2, State.AimFOV * 2)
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

	task.spawn(function()
		while ringGui.Parent do
			ring.Size = UDim2.fromOffset(State.AimFOV * 2, State.AimFOV * 2)
			task.wait(0.2)
		end
	end)
end)

-- ═══════════ BOOT ═══════════
captureOriginals()
setMenu(true)

pcall(function()
	StarterGui:SetCore("SendNotification", {
		Title = "⭑ Nova Client v" .. VERSION,
		Text  = "Exunys-grade aimbot engine installed",
		Duration = 6,
	})
end)

print("[NOVA] v" .. VERSION .. " loaded. mousemoverel=" .. tostring(mousemoverel ~= nil) .. " drawing=" .. tostring(hasDrawing))
