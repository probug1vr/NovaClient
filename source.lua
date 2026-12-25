-- nova client, v2.0
-- by probug1vr. rewritten by hand, dont repost
-- credits: Exunys aimbot-v3 (cc0) for the lock engine

local M = (typeof(nova_manifest)=="table" and nova_manifest) or {}
local VER = M.version or "2.0"

-- services
local plrs = game:GetService("Players")
local runsvc = game:GetService("RunService")
local uis = game:GetService("UserInputService")
local ts = game:GetService("TweenService")
local sg = game:GetService("StarterGui")
local light = game:GetService("Lighting")
local vu = game:GetService("VirtualUser")
local cam = workspace.CurrentCamera
local lp = plrs.LocalPlayer
local mouse = lp:GetMouse()

local cg = gethui and gethui() or game:GetService("CoreGui")
local touch = uis.TouchEnabled and not uis.KeyboardEnabled

-- my colors
local NC = Color3.fromRGB(126,87,255)      -- main purple
local TC = Color3.fromRGB(72,220,144)      -- teammate green
local LC = Color3.fromRGB(255,150,150)     -- locked on (pink-ish)
local WC = Color3.fromRGB(130,130,145)     -- thru-wall gray
local DC = Color3.fromRGB(90,90,100)       -- dead

local cfg = {
	esp=false, tracers=false,
	aim=false, teamchk=false, smooth=35, fov=120,
	wallfade=true,
	fly=false, flyspd=60,
	noclip=false,
	spd=false, spdval=32,
	jmp=false, jmpval=85,
	infjump=false,
	fb=false,
	afk=false,
	menu=false,
	updown=false, downdown=false,
}

local orig_ws, orig_jp, orig_light = nil, nil, {}
local LIGHTPROPS = {"Brightness","ClockTime","FogEnd","GlobalShadows","Ambient"}
do
	for _,p in ipairs(LIGHTPROPS) do orig_light[p] = light[p] end
end

local function caps()
	local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
	if h and not orig_ws then
		orig_ws = h.WalkSpeed
		orig_jp = h.UseJumpPower and h.JumpPower or 50
	end
end

-- little helpers (ugly names but faster to type lol)
local function rt(ch) return ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart) end
local function hu(ch) return ch and ch:FindFirstChildOfClass("Humanoid") end
local function hd(ch) return ch and (ch:FindFirstChild("Head") or ch:FindFirstChild("UpperTorso")) end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local function refilter()
	rp.FilterDescendantsInstances = {lp.Character}
end
refilter()

-- raycam check. TODO: maybe average 2 rays later for corners peeking
local function canSee(pos, tgt)
	local hit = workspace:Raycast(cam.CFrame.Position, pos - cam.CFrame.Position, rp)
	return not hit or hit.Instance:IsDescendantOf(tgt)
end

local function matey(p)
	return cfg.teamchk and p.Team ~= nil and p.Team == lp.Team
end

------------------------------------------------------------
-- aimbot
-- lock engine is a port of Exunys/Aimbot-V3 (cc0). thanks king
-- my changes: nova wallcheck wiring + ui hooks + smoothed divisor
------------------------------------------------------------

local mmrel = (typeof(mousemoverel)=="function" and mousemoverel)
	or (typeof(Input)=="table" and Input and Input.MouseMove)
	or nil

local lock = {
	t=nil,        -- locked player. kept till they dip out of fov
	reqdist=2000,
	tw=nil,       -- active camera tween
	sens=false,
}

local function unlock()
	lock.t = nil
	if lock.tw then lock.tw:Cancel() lock.tw=nil end
	pcall(function() uis.MouseDeltaSensitivity = 1 end)
	lock.sens = false
end

-- nova wallcheck for the aim: ray from cam, ignore mine + target's parts
local function aimBlocked(partpos)
	local blk = {}
	if lp.Character then blk[#blk+1] = lp.Character end
	if lock.t and lock.t.Character then
		for _,d in ipairs(lock.t.Character:GetDescendants()) do blk[#blk+1]=d end
	end
	local q = RaycastParams.new()
	q.FilterDescendantsInstances = blk
	q.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(cam.CFrame.Position, partpos - cam.CFrame.Position, q)
	if hit then
		local tc = lock.t and lock.t.Character
		local mc = lp.Character
		local i = hit.Instance
		local ok = (mc and i:IsDescendantOf(mc)) or (tc and i:IsDescendantOf(tc))
		return not ok
	end
	return false
end

-- find target. sticky: once locked we keep them til they die or outrun the fov ring
local function pick(aux)
	if not lock.t or aux then
		local bd, bp = cfg.fov, nil
		for _,p in ipairs(plrs:GetPlayers()) do
			if p ~= lp then
				local ch = p.Character
				local h = hd(ch)
				local hm = hu(ch)
				if h and hm and hm.Health > 0 and not matey(p) then
					local sp = cam:WorldToViewportPoint(h.Position)
					if sp.Z > 0 then
						local d = (uis:GetMouseLocation() - Vector2.new(sp.X,sp.Y)).Magnitude
						if d < bd then bd,bp = d,p end
					end
				end
			end
		end
		if bp and aimBlocked(hd(bp.Character).Position) then bp = nil end
		if not aux and bp then
			lock.t = bp
			lock.reqdist = bd
		end
		return bp
	end
	-- have a lock already, validate it
	local ch = lock.t.Character
	local h = hd(ch)
	local hm = hu(ch)
	if not h or not hm or hm.Health <= 0 then unlock() return nil end
	local sp = cam:WorldToViewportPoint(h.Position)
	local d = (uis:GetMouseLocation() - Vector2.new(sp.X,sp.Y)).Magnitude
	if d > cfg.fov then unlock() return nil end
	return lock.t
end

local function doaim()
	local p = pick(false)
	if not p then return end
	local ch = p.Character
	local h = hd(ch)
	if not h then unlock() return end
	if aimBlocked(h.Position) then return end -- wall in the way, chill

	local tv = h.Position
	local sp = cam:WorldToViewportPoint(tv)
	local m = uis:GetMouseLocation()

	-- smooth slider 5..95 mapped to:
	--   mouse: divide by 1..5   camera: tween 0.1..1.4s
	local t = (cfg.smooth - 5)/90

	if mmrel then
		local sd = 1 + t*4
		mmrel((sp.X - m.X)/sd, (sp.Y - m.Y)/sd)
	else
		-- no mousemoverel (phones + weak excs): tween camera and silence mouse so they dont fight
		local dur = 0.1 + t*1.3
		if not lock.sens then
			pcall(function() uis.MouseDeltaSensitivity = 0 end)
			lock.sens = true
		end
		if lock.tw then lock.tw:Cancel() end
		lock.tw = ts:Create(cam, TweenInfo.new(dur,Enum.EasingStyle.Sine,Enum.EasingDirection.Out),
			{CFrame = CFrame.new(cam.CFrame.Position, tv)})
		lock.tw:Play()
	end
end

------------------------------------------------------------
-- esp, drawing lib based (fits potassiium fine)
------------------------------------------------------------

local hasdrw = (typeof(Drawing)=="table")
local rows = {}

local function mk(kind,props)
	if not hasdrw then return nil end
	local ok,o = pcall(Drawing.new,kind)
	if not ok then return nil end
	for k,v in pairs(props) do pcall(function() o[k]=v end) end
	o.Visible = false
	return o
end

local function hide(o)
	if not o then return end
	pcall(function() o.box.Visible=false end)
	pcall(function() o.nm.Visible=false end)
	pcall(function() o.ds.Visible=false end)
	pcall(function() o.tr.Visible=false end)
end

local function drop(p)
	local o = rows[p]
	if o then
		hide(o)
		for _,d in pairs(o) do
			if typeof(d)=="table" and d.Remove then pcall(function() d:Remove() end) end
		end
		rows[p] = nil
	end
end

local function hideall()
	for _,o in pairs(rows) do hide(o) end
end

local function getrow(p)
	local o = rows[p]
	if o then return o end
	local TSZ = touch and 17 or 15
	o = {
		box = mk("Square",{Thickness=2,Filled=false,Color=NC,Transparency=1}),
		nm  = mk("Text",{Size=TSZ,Center=true,Outline=true,Color=Color3.fromRGB(240,240,255),Font=2}),
		ds  = mk("Text",{Size=touch and 14 or 12,Center=true,Outline=true,Color=NC,Font=2}),
		tr  = mk("Line",{Thickness=1.5,Color=NC,Transparency=1}),
		block=false, alive=false, bind=nil, bindat=0,
	}
	rows[p] = o
	return o
end

-- hook a characters humanoid so dies/respawn happen same frame
local function wire(p,ch)
	local o = getrow(p)
	o.bind = ch
	o.bindat = os.clock()
	o.block = false
	local hm = ch:WaitForChild("Humanoid",8)
	if hm then
		o.alive = hm.Health > 0
		hm.Died:Connect(function()
			o.alive=false
			hide(o)
			if lock.t==p then unlock() end
		end)
		hm.HealthChanged:Connect(function(hp)
			if cfg.esp and o.alive and o.box.Visible then
				o.nm.Text = string.format("%s · %d%%",p.DisplayName,
					math.floor(hp/math.max(hm.MaxHealth,1)*100+.5))
			end
		end)
	else
		o.alive = false
	end
end

for _,p in ipairs(plrs:GetPlayers()) do
	if p ~= lp then
		if p.Character then task.spawn(wire,p,p.Character) end
		p.CharacterAdded:Connect(function(ch) task.wait(0.1) wire(p,ch) end)
	end
end

plrs.PlayerAdded:Connect(function(p)
	if p==lp then return end
	getrow(p)
	if p.Character then task.spawn(wire,p,p.Character) end
	p.CharacterAdded:Connect(function(ch) task.wait(0.1) wire(p,ch) end)
end)

plrs.PlayerRemoving:Connect(function(p)
	if lock.t==p then unlock() end
	drop(p)
end)

lp.CharacterAdded:Connect(function()
	task.wait(0.5)
	refilter()
	orig_ws, orig_jp = nil, nil
end)

-- thru wall tint, every 0.4s (doing it perframe lagged like hell b4)
task.spawn(function()
	while true do
		task.wait(0.4)
		if cfg.esp and cfg.wallfade and hasdrw then
			refilter()
			for p,o in pairs(rows) do
				if o.alive and o.bind and o.bind:IsDescendantOf(workspace) then
					local r = rt(o.bind)
					if r then o.block = not canSee(r.Position,o.bind) end
				else
					o.block = false
				end
			end
		else
			for _,o in pairs(rows) do o.block=false end
		end
	end
end)

-- real bbox from corners of the actual model. fixes ops1 boxes floating empty
local C8 = {
	Vector3.new(1,1,1), Vector3.new(1,1,-1),
	Vector3.new(1,-1,1), Vector3.new(1,-1,-1),
	Vector3.new(-1,1,1), Vector3.new(-1,1,-1),
	Vector3.new(-1,-1,1), Vector3.new(-1,-1,-1),
}

local function fitscreen(ch)
	local cf,sz
	local ok = pcall(function() cf,sz = ch:GetBoundingBox() end)
	if not ok or not cf then
		local r = rt(ch)
		if not r then return nil end
		cf,sz = r.CFrame, Vector3.new(3.5,6,1.5)
	end
	sz = sz/2
	local x1,y1 = math.huge, math.huge
	local x2,y2 = -math.huge,-math.huge
	local sx,sy,n = 0,0,0
	for _,off in ipairs(C8) do
		local sp = cam:WorldToViewportPoint(cf*(sz*off))
		if sp.Z>0 then
			sx=sx+sp.X sy=sy+sp.Y n=n+1
			if sp.X<x1 then x1=sp.X end
			if sp.Y<y1 then y1=sp.Y end
			if sp.X>x2 then x2=sp.X end
			if sp.Y>y2 then y2=sp.Y end
		end
	end
	if n==0 then return nil end
	local cx,cy = sx/n, sy/n
	local vp = cam.ViewportSize
	x1=math.clamp(x1,0,vp.X) x2=math.clamp(x2,0,vp.X)
	y1=math.clamp(y1,0,vp.Y) y2=math.clamp(y2,0,vp.Y)
	if (x2-x1)<2 then x2=x1+2 end
	if (y2-y1)<4 then y2=y1+4 end
	return x1,y1,x2,y2,cx,cy
end

------------------------------------------------------------
-- main loop
------------------------------------------------------------

runsvc.RenderStepped:Connect(function(dt)
	local cp = cam.CFrame.Position
	local vx,vy = cam.ViewportSize.X, cam.ViewportSize.Y
	local want = cfg.esp and hasdrw

	for _,p in ipairs(plrs:GetPlayers()) do
		if p ~= lp then
			local ch = p.Character
			local o = getrow(p)

			-- person left but game left the corpse? kill the ghost box
			if o.bind and not o.bind:IsDescendantOf(workspace) then
				o.alive=false hide(o)
			end

			if want and ch and o.alive and o.bind==ch then
				local r = rt(ch)
				local hm = hu(ch)
				local oklife
				if hm then oklife = hm.Health>0 else oklife = (os.clock()-o.bindat)<3 end

				if oklife and r then
					local x1,y1,x2,y2,cx = fitscreen(ch)
					if x1 then
						local fr = matey(p)
						local bc = fr and TC or NC
						if lock.t==p then bc = LC end

						o.box.Size = Vector2.new(x2-x1,y2-y1)
						o.box.Position = Vector2.new(x1,y1)
						o.box.Color = o.block and WC or bc
						o.box.Transparency = 1
						o.box.Visible = true

						o.nm.Text = p.DisplayName .. (fr and " ●" or "") .. ((lock.t==p) and " ⊙" or "")
						o.nm.Position = Vector2.new(cx, y1-16)
						o.nm.Visible = true

						o.ds.Text = math.floor((cp-r.Position).Magnitude+.5).."m"
						o.ds.Position = Vector2.new(cx, y2+4)
						o.ds.Visible = true

						if cfg.tracers then
							o.tr.From = Vector2.new(vx/2, vy)
							o.tr.To = Vector2.new(cx,y2)
							o.tr.Color = bc
							o.tr.Transparency = 1
							o.tr.Visible = true
						else
							o.tr.Visible = false
						end
					else hide(o) end
				else hide(o) end
			else hide(o) end
		end
	end

	for p in pairs(rows) do
		if not p.Parent then drop(p) end
	end

	-- aim
	if cfg.aim and uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		doaim()
	else
		if lock.t then unlock() end
	end

	-- fov ring
	if fovring then
		local m = uis:GetMouseLocation()
		fovring.Position = UDim2.fromOffset(m.X,m.Y)
		fovring.Visible = cfg.aim
		pcall(function()
			fovring:FindFirstChildOfClass("UIStroke").Color =
				(lock.t and LC) or NC
		end)
	end

	-- fly, cframe method bc velocity kept fighting the game
	if cfg.fly then
		local ch = lp.Character
		local r = rt(ch)
		local hm = hu(ch)
		if r and hm then
			local cc = cam.CFrame
			local mv = Vector3.zero
			if uis:IsKeyDown(Enum.KeyCode.W) then mv = mv + cc.LookVector end
			if uis:IsKeyDown(Enum.KeyCode.S) then mv = mv - cc.LookVector end
			if uis:IsKeyDown(Enum.KeyCode.A) then mv = mv - cc.RightVector end
			if uis:IsKeyDown(Enum.KeyCode.D) then mv = mv + cc.RightVector end
			if uis:IsKeyDown(Enum.KeyCode.Space) or cfg.updown then mv = mv + Vector3.yAxis end
			if uis:IsKeyDown(Enum.KeyCode.LeftControl) or cfg.downdown then mv = mv - Vector3.yAxis end

			r.AssemblyLinearVelocity = Vector3.zero
			r.AssemblyAngularVelocity = Vector3.zero

			if mv.Magnitude > 0 then
				r.CFrame = r.CFrame + (mv.Unit * cfg.flyspd * dt)
			end

			-- stay upright
			local rv = r.CFrame.Rotation.LookVector
			local yaw = math.atan2(-rv.X,-rv.Z)
			r.CFrame = CFrame.new(r.Position) * CFrame.Angles(0,yaw,0)
		end
	end
end)

-- combat games reset ws like crazy so enforce EVERY frame
runsvc.Stepped:Connect(function()
	local ch = lp.Character
	local hm = hu(ch)
	if not hm then return end

	if cfg.noclip and ch then
		for _,pt in ipairs(ch:GetDescendants()) do
			if pt:IsA("BasePart") and pt.CanCollide then pt.CanCollide=false end
		end
	end

	if cfg.spd then
		if not orig_ws and hm.WalkSpeed ~= cfg.spdval then
			orig_ws = hm.WalkSpeed
		end
		hm.WalkSpeed = cfg.spdval
	end

	if cfg.jmp then
		if not orig_jp then orig_jp = hm.UseJumpPower and hm.JumpPower or 50 end
		hm.UseJumpPower = true
		hm.JumpPower = cfg.jmpval
	end
end)

local function unmod()
	local hm = hu(lp.Character)
	if hm then
		hm.WalkSpeed = orig_ws or 16
		if orig_jp then hm.UseJumpPower=true hm.JumpPower=orig_jp end
	end
	orig_ws, orig_jp = nil,nil
end

uis.JumpRequest:Connect(function()
	if cfg.infjump then
		local hm = hu(lp.Character)
		if hm then hm:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)

lp.Idled:Connect(function()
	if cfg.afk then
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end
end)

-- ctrl+t tp
uis.InputBegan:Connect(function(i,gpe)
	if gpe then return end
	if i.KeyCode==Enum.KeyCode.T and uis:IsKeyDown(Enum.KeyCode.LeftControl) then
		local m = uis:GetMouseLocation()
		local ray = cam:ViewportPointToRay(m.X,m.Y)
		local hit = workspace:Raycast(ray.Origin, ray.Direction*1000, rp)
		local r = rt(lp.Character)
		if hit and r then r.CFrame = CFrame.new(hit.Position + Vector3.new(0,4,0)) end
	end
end)

-- mobile fly buttons
task.spawn(function()
	if not touch then return end
	local fg = Instance.new("ScreenGui")
	fg.Name="nova_flybtns" fg.ResetOnSpawn=false fg.IgnoreGuiInset=true
	pcall(function() fg.Parent=cg end)
	if not fg.Parent then fg.Parent = lp:WaitForChild("PlayerGui") end

	local h = Instance.new("Frame")
	h.AnchorPoint=Vector2.new(1,1) h.Position=UDim2.new(1,-14,1,-110)
	h.Size=UDim2.fromOffset(76,130) h.BackgroundTransparency=1 h.Visible=false
	h.Parent=fg

	local function bb(t,y)
		local b = Instance.new("TextButton")
		b.Size=UDim2.fromOffset(64,56) b.Position=UDim2.new(0,6,0,y)
		b.BackgroundColor3=Color3.fromRGB(15,15,22) b.BackgroundTransparency=.25
		b.Text=t b.Font=Enum.Font.GothamBold b.TextSize=22
		b.TextColor3=Color3.fromRGB(196,181,255) b.AutoButtonColor=false
		b.Parent=h
		Instance.new("UICorner",b).CornerRadius=UDim.new(0,12)
		local s=Instance.new("UIStroke") s.Color=NC s.Thickness=1.2 s.Transparency=.4 s.Parent=b
		return b
	end
	local bu, bd = bb("▲",0), bb("▼",74)
	bu.MouseButton1Down:Connect(function() cfg.updown=true end)
	bu.MouseButton1Up:Connect(function() cfg.updown=false end)
	bu.MouseLeave:Connect(function() cfg.updown=false end)
	bd.MouseButton1Down:Connect(function() cfg.downdown=true end)
	bd.MouseButton1Up:Connect(function() cfg.downdown=false end)
	bd.MouseLeave:Connect(function() cfg.downdown=false end)
	flyholder = h
end)

------------------------------------------------------------
-- ui
------------------------------------------------------------

local SC = touch and 1.25 or 1

local gui = Instance.new("ScreenGui")
gui.Name="nova_"..VER gui.ResetOnSpawn=false gui.IgnoreGuiInset=true gui.DisplayOrder=999
pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
gui.Parent = cg

local win = Instance.new("Frame")
win.AnchorPoint=Vector2.new(0,.5) win.Position=UDim2.new(0,20,.5,0)
win.Size=UDim2.fromOffset(250*SC,500*SC)
win.BackgroundColor3=Color3.fromRGB(15,15,22) win.BackgroundTransparency=.05
win.Active=true win.Visible=false win.Parent=gui
Instance.new("UICorner",win).CornerRadius=UDim.new(0,10)
local stro = Instance.new("UIStroke")
stro.Color=NC stro.Thickness=1 stro.Transparency=.4 stro.Parent=win

local hdr = Instance.new("Frame")
hdr.Size=UDim2.new(1,0,0,38*SC) hdr.BackgroundTransparency=1 hdr.Parent=win

local ttl = Instance.new("TextLabel")
ttl.Size=UDim2.fromScale(1,1) ttl.BackgroundTransparency=1
ttl.Text="⭑ NOVA "..VER ttl.Font=Enum.Font.GothamBold
ttl.TextSize=math.floor(14*SC) ttl.TextColor3=Color3.fromRGB(196,181,255) ttl.Parent=hdr

local function setop(op)
	cfg.menu = op
	win.Visible = op
	if op then
		win.BackgroundTransparency=1
		ts:Create(win,TweenInfo.new(.25,Enum.EasingStyle.Quint),{BackgroundTransparency=.05}):Play()
	end
end
local function tog() setop(not cfg.menu) end

-- orb thing, click = menu, drag = move it
local OS = touch and 48 or 34
local orb = Instance.new("ImageButton")
orb.AnchorPoint=Vector2.new(.5,.5) orb.Position=UDim2.new(0,OS,.5,0)
orb.Size=UDim2.fromOffset(OS,OS)
orb.BackgroundColor3=Color3.fromRGB(15,15,22) orb.BackgroundTransparency=.2
orb.AutoButtonColor=false orb.Parent=gui
Instance.new("UICorner",orb).CornerRadius=UDim.new(1,0)
local ost = Instance.new("UIStroke") ost.Color=NC ost.Thickness=1.5 ost.Parent=orb
local olab = Instance.new("TextLabel")
olab.Size=UDim2.fromScale(1,1) olab.BackgroundTransparency=1 olab.Text="⭑"
olab.Font=Enum.Font.GothamBold olab.TextSize=math.floor(OS*.5)
olab.TextColor3=Color3.fromRGB(196,181,255) olab.Parent=orb

orb.MouseEnter:Connect(function()
	ts:Create(orb,TweenInfo.new(.15),{BackgroundTransparency=0}):Play()
end)
orb.MouseLeave:Connect(function()
	ts:Create(orb,TweenInfo.new(.15),{BackgroundTransparency=.2}):Play()
end)

do
	local dn,moved,st,sp = false,false,nil,nil
	orb.InputBegan:Connect(function(i)
		if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
			dn,moved = true,false st=i.Position sp=orb.Position
		end
	end)
	orb.InputEnded:Connect(function(i)
		if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
			if dn and not moved then tog() end
			dn=false
		end
	end)
	runsvc.RenderStepped:Connect(function()
		if dn then
			local dl = uis:GetMouseLocation()-st
			if dl.Magnitude>6 then moved=true end
			if moved then
				orb.Position=UDim2.new(0,sp.X.Offset+dl.X,0,sp.Y.Offset+dl.Y)
			end
		end
	end)
end

-- window drag
do
	local dn,st,sp = false,nil,nil
	hdr.InputBegan:Connect(function(i)
		if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
			dn=true st=i.Position sp=win.Position
		end
	end)
	uis.InputEnded:Connect(function(i)
		if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
			dn=false
		end
	end)
	runsvc.RenderStepped:Connect(function()
		if dn then
			local dl = uis:GetMouseLocation()-st
			win.Position=UDim2.new(sp.X.Scale,sp.X.Offset+dl.X,sp.Y.Scale,sp.Y.Offset+dl.Y)
		end
	end)
end

uis.InputBegan:Connect(function(i,gpe)
	if gpe then return end
	local k=i.KeyCode
	if k==Enum.KeyCode.RightShift or k==Enum.KeyCode.Insert or k==Enum.KeyCode.End then
		tog()
	end
end)

-- the list
local scr = Instance.new("ScrollingFrame")
scr.Position=UDim2.fromOffset(10,42*SC) scr.Size=UDim2.new(1,-20,1,-54*SC)
scr.BackgroundTransparency=1 scr.BorderSizePixel=0
scr.ScrollBarThickness=4 scr.ScrollBarImageColor3=NC
scr.CanvasSize=UDim2.new() scr.AutomaticCanvasSize=Enum.AutomaticSize.Y
scr.Parent=win
local lay = Instance.new("UIListLayout",scr)
lay.Padding=UDim.new(0,6)

local RH = math.floor(30*SC)

local function toggle(lab,key,cb)
	local b = Instance.new("TextButton")
	b.Size=UDim2.new(1,-6,0,RH) b.BackgroundColor3=Color3.fromRGB(26,26,38)
	b.BorderSizePixel=0 b.Text="" b.AutoButtonColor=false b.Parent=scr
	Instance.new("UICorner",b).CornerRadius=UDim.new(0,7)
	local dot = Instance.new("Frame")
	dot.AnchorPoint=Vector2.new(1,.5) dot.Position=UDim2.new(1,-16,.5,0)
	dot.Size=UDim2.fromOffset(8,8) dot.BackgroundColor3=Color3.fromRGB(60,60,80)
	dot.BorderSizePixel=0 dot.Parent=b
	Instance.new("UICorner",dot).CornerRadius=UDim.new(1,0)
	local tx = Instance.new("TextLabel")
	tx.Size=UDim2.new(1,-40,1,0) tx.Position=UDim2.fromOffset(12,0)
	tx.BackgroundTransparency=1 tx.Text=lab tx.Font=Enum.Font.GothamMedium
	tx.TextSize=math.floor(12*SC) tx.TextColor3=Color3.fromRGB(220,220,235)
	tx.TextXAlignment=Enum.TextXAlignment.Left tx.Parent=b
	local function upd()
		ts:Create(dot,TweenInfo.new(.18),{
			BackgroundColor3 = cfg[key] and NC or Color3.fromRGB(60,60,80),
			Size = UDim2.fromOffset(cfg[key] and 10 or 8, cfg[key] and 10 or 8),
		}):Play()
	end
	upd()
	b.MouseButton1Click:Connect(function()
		cfg[key] = not cfg[key]
		upd()
		if cb then pcall(cb, cfg[key]) end
	end)
end

local function slider(lab,key,mn,mx)
	local ro = Instance.new("Frame")
	ro.Size=UDim2.new(1,-6,0,40*SC) ro.BackgroundColor3=Color3.fromRGB(26,26,38)
	ro.BorderSizePixel=0 ro.Parent=scr
	Instance.new("UICorner",ro).CornerRadius=UDim.new(0,7)
	local tx = Instance.new("TextLabel")
	tx.Size=UDim2.new(1,-24,0,18*SC) tx.Position=UDim2.fromOffset(12,3)
	tx.BackgroundTransparency=1 tx.Text=lab tx.Font=Enum.Font.GothamMedium
	tx.TextSize=math.floor(11*SC) tx.TextColor3=Color3.fromRGB(220,220,235)
	tx.TextXAlignment=Enum.TextXAlignment.Left tx.Parent=ro
	local vv = Instance.new("TextLabel")
	vv.Size=UDim2.new(0,60,0,18*SC) vv.Position=UDim2.new(1,-70,0,3)
	vv.BackgroundTransparency=1 vv.Text=tostring(cfg[key]) vv.Font=Enum.Font.GothamBold
	vv.TextSize=math.floor(11*SC) vv.TextColor3=NC
	vv.TextXAlignment=Enum.TextXAlignment.Right vv.Parent=ro
	local tk = Instance.new("Frame")
	tk.Size=UDim2.new(1,-24,0,touch and 10 or 4) tk.Position=UDim2.fromOffset(12,27*SC)
	tk.BackgroundColor3=Color3.fromRGB(52,52,68) tk.BorderSizePixel=0 tk.Parent=ro
	Instance.new("UICorner",tk).CornerRadius=UDim.new(1,0)
	local fi = Instance.new("Frame")
	fi.Size=UDim2.new(math.clamp((cfg[key]-mn)/(mx-mn),0,1),0,1,0)
	fi.BackgroundColor3=NC fi.BorderSizePixel=0 fi.Parent=tk
	Instance.new("UICorner",fi).CornerRadius=UDim.new(1,0)
	local kn = Instance.new("Frame")
	kn.AnchorPoint=Vector2.new(.5,.5) kn.Position=UDim2.new(fi.Size.X.Scale,0,.5,0)
	kn.Size=UDim2.fromOffset(touch and 16 or 10,touch and 16 or 10)
	kn.BackgroundColor3=Color3.fromRGB(235,235,255) kn.BorderSizePixel=0 kn.Parent=tk
	Instance.new("UICorner",kn).CornerRadius=UDim.new(1,0)
	local function fromx(px)
		local rl = math.clamp((px-tk.AbsolutePosition.X)/tk.AbsoluteSize.X,0,1)
		local v = math.floor(mn + rl*(mx-mn) + .5)
		if v ~= cfg[key] then
			cfg[key]=v vv.Text=tostring(v)
			fi.Size=UDim2.new(rl,0,1,0)
			kn.Position=UDim2.new(rl,0,.5,0)
		end
	end
	local sl=false
	tk.InputBegan:Connect(function(i)
		if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
			sl=true fromx(i.Position.X)
		end
	end)
	tk.InputEnded:Connect(function(i)
		if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
			sl=false
		end
	end)
	uis.InputChanged:Connect(function(i)
		if sl and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then
			fromx(i.Position.X)
		end
	end)
end

-- feature list
toggle("ESP (boxes + names)","esp",function(on) if not on then hideall() end end)
toggle("Tracers","tracers",function(on) if not on then hideall() end end)
toggle("Team Check","teamchk")
toggle("ESP Wall Fade","wallfade",function(on)
	if not on then for _,o in pairs(rows) do o.block=false end end
end)
toggle("Aimbot (hold RMB)","aim",function(on) if not on then unlock() end end)
toggle("Fly","fly",function(on)
	if not on and flyholder then
		flyholder.Visible=false
		cfg.updown,cfg.downdown=false,false
		local r = rt(lp.Character)
		if r then r.AssemblyLinearVelocity=Vector3.zero end
	end
end)
toggle("Noclip","noclip",function(on)
	if not on then
		local ch = lp.Character
		if ch then
			for _,pt in ipairs(ch:GetDescendants()) do
				if pt:IsA("BasePart") then pt.CanCollide = pt.Name ~= "HumanoidRootPart" end
			end
		end
	end
end)
toggle("Walk Speed","spd",function(on)
	if on then caps() else unmod() end
end)
toggle("Jump Boost","jmp",function(on)
	if on then caps()
	else
		local hm = hu(lp.Character)
		if hm and orig_jp then hm.UseJumpPower=true hm.JumpPower=orig_jp end
	end
end)
toggle("Infinite Jump","infjump")
toggle("Anti-AFK","afk")
toggle("Fullbright","fb",function(on)
	if on then
		caps()
		light.Brightness=2.2 light.ClockTime=14 light.FogEnd=1e6
		light.GlobalShadows=false light.Ambient=Color3.fromRGB(140,140,140)
	else
		for _,p in ipairs(LIGHTPROPS) do
			if orig_light[p] ~= nil then pcall(function() light[p]=orig_light[p] end) end
		end
	end
end)

slider("Aimbot FOV","fov",30,400)
slider("Aimbot Smoothing","smooth",5,95)
slider("Fly Speed","flyspd",20,250)
slider("Walk Speed Value","spdval",16,250)

-- misc loops
task.spawn(function()
	while true do
		task.wait(.3)
		if flyholder then flyholder.Visible = cfg.fly end
	end
end)

task.spawn(function()
	local rg = Instance.new("ScreenGui")
	rg.Name="nova_fov" rg.ResetOnSpawn=false rg.IgnoreGuiInset=true
	pcall(function() rg.Parent=cg end)
	if not rg.Parent then rg.Parent = lp:WaitForChild("PlayerGui") end
	local r = Instance.new("Frame")
	r.AnchorPoint=Vector2.new(.5,.5)
	r.Size=UDim2.fromOffset(cfg.fov*2,cfg.fov*2)
	r.BackgroundTransparency=1 r.Visible=false r.Parent=rg
	Instance.new("UICorner",r).CornerRadius=UDim.new(1,0)
	local s=Instance.new("UIStroke") s.Color=NC s.Thickness=1.5 s.Transparency=.4 s.Parent=r
	fovring = r
	task.spawn(function()
		while rg.Parent do
			r.Size = UDim2.fromOffset(cfg.fov*2,cfg.fov*2)
			task.wait(.2)
		end
	end)
end)

caps()
setop(true)

pcall(function()
	sg:SetCore("SendNotification",{Title="⭑ Nova "..VER,Text="Loaded. RShift / Insert / orb",Duration=6})
end)

print("[nova] "..VER.." ok. touch="..tostring(touch).." drw="..tostring(hasdrw))
