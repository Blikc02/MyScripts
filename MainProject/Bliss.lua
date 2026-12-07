--[[
    Bliss.  |  private script hub
    ---------------------------------------------------------------
    Every feature runs through this hub only: no per-script menus,
    no keys baked into the scripts, no links, no watermarks.
    All feedback is the Bliss toast + Bliss switch.

    Start    : pick Mobile or PC for the layout
    Password : clp001
    Resize   : drag the bottom-right grip
    Keybinds : none bound by default; click a pill to bind,
               right-click a row to unbind
    Configs  : saved to the executor's workspace (Bliss/Configs/*.json)
]]

local PASSWORD = "clp001"

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")

local LocalPlayer = Players.LocalPlayer
local mouse = LocalPlayer:GetMouse()

--============================= THEME =============================--
local C = {
	bg = Color3.fromRGB(15, 14, 19),
	panel = Color3.fromRGB(22, 20, 28),
	card = Color3.fromRGB(29, 26, 37),
	cardHi = Color3.fromRGB(42, 37, 53),
	accent = Color3.fromRGB(168, 85, 247),
	text = Color3.fromRGB(238, 234, 246),
	dim = Color3.fromRGB(146, 138, 166),
	good = Color3.fromRGB(74, 222, 128),
	bad = Color3.fromRGB(248, 113, 113),
}

--============================ PLATFORM ===========================--
-- Chosen on the first card (Mobile / PC); drives the layout below.
local UI = { mobile = false }

--============================ HELPERS ============================--
local function tween(obj, duration, props, style)
	local ok, t = pcall(function()
		return TweenService:Create(
			obj,
			TweenInfo.new(duration or 0.18, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			props
		)
	end)
	if ok and t then
		t:Play()
		return t
	end
	-- some executors refuse TweenService:Create ("lacking capability
	-- Plugin"); animate the props by hand instead so the UI still moves
	if obj and props then
		local from = {}
		for k in pairs(props) do
			local okGet, v = pcall(function()
				return obj[k]
			end)
			from[k] = okGet and v or nil
		end
		task.spawn(function()
			local start = os.clock()
			local length = math.max(duration or 0.18, 0.001)
			while true do
				if not obj.Parent then return end
				local alpha = math.clamp((os.clock() - start) / length, 0, 1)
				for k, goal in pairs(props) do
					local v = from[k]
					if typeof(v) == "number" and typeof(goal) == "number" then
						local value = v + (goal - v) * alpha
						pcall(function()
							obj[k] = value
						end)
					elseif typeof(v) == "Color3" and typeof(goal) == "Color3" then
						local value = v:Lerp(goal, alpha)
						pcall(function()
							obj[k] = value
						end)
					elseif typeof(v) == "UDim2" and typeof(goal) == "UDim2" then
						local value = v:Lerp(goal, alpha)
						pcall(function()
							obj[k] = value
						end)
					elseif alpha >= 1 then
						pcall(function()
							obj[k] = goal
						end)
					end
				end
				if alpha >= 1 then return end
				task.wait()
			end
		end)
	end
	return nil
end

local function corner(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = obj
	return c
end

local function stroke(obj, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color or C.accent
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0.5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
	return s
end

local function label(props, parent)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Font = Enum.Font.GothamMedium
	l.TextColor3 = C.text
	l.TextSize = 13
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	if parent then
		l.Parent = parent
	end
	return l
end

local function button(text, parent, props, noHover)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = C.cardHi
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.TextColor3 = C.text
	b.Text = text
	b.Size = UDim2.new(0, 80, 0, 28)
	for k, v in pairs(props or {}) do
		b[k] = v
	end
	corner(b, 7)
	if not noHover then
		local base = b.BackgroundColor3
		b.MouseEnter:Connect(function()
			tween(b, 0.12, { BackgroundColor3 = base:Lerp(Color3.new(1, 1, 1), 0.14) })
		end)
		b.MouseLeave:Connect(function()
			tween(b, 0.12, { BackgroundColor3 = base })
		end)
	end
	b.Parent = parent
	return b
end

-- single input dispatcher shared by every drag / resize gesture
local activeDrag = nil

UserInputService.InputChanged:Connect(function(input)
	if not activeDrag then return end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement
		and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	activeDrag(input)
end)

local function beginDrag(input, update)
	activeDrag = update
	input.Changed:Connect(function()
		if input.UserInputState == Enum.UserInputState.End then
			activeDrag = nil
		end
	end)
end

local function isDragInput(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function makeDraggable(frame, handle)
	handle = handle or frame
	handle.InputBegan:Connect(function(input)
		if not isDragInput(input) then return end
		local startPos = frame.Position
		local startInput = input.Position
		beginDrag(input, function(current)
			local delta = current.Position - startInput
			frame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end)
	end)
end

local MIN_W, MIN_H = 470, 300

local function viewport()
	local cam = workspace.CurrentCamera
	if cam then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

local function makeResizable(frame, grip)
	grip.InputBegan:Connect(function(input)
		if not isDragInput(input) then return end
		local startSize = frame.Size
		local startPos = frame.Position
		local startInput = input.Position
		beginDrag(input, function(current)
			local delta = current.Position - startInput
			local vp = viewport()
			local left = vp.X / 2 + startPos.X.Offset
			local top = vp.Y / 2 + startPos.Y.Offset
			local maxW = math.max(MIN_W, vp.X - left - 20)
			local maxH = math.max(MIN_H, vp.Y - top - 20)
			local w = math.clamp(startSize.X.Offset + delta.X, MIN_W, maxW)
			local h = math.clamp(startSize.Y.Offset + delta.Y, MIN_H, maxH)
			frame.Size = UDim2.new(0, w, 0, h)
		end)
	end)
end

local function guiParent()
	local ok, hui = pcall(function()
		if type(gethui) == "function" then
			return gethui()
		end
		return nil
	end)
	if ok and hui then
		return hui
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local parentGui = guiParent()
for _, obj in ipairs(parentGui:GetChildren()) do
	if obj:IsA("ScreenGui") and obj.Name == "BlissHub" then
		obj:Destroy()
	end
end

local gui = Instance.new("ScreenGui")
gui.Name = "BlissHub"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

local unloaded = false
local window = nil

-- Floating touch controls (mobile only): the show/hide button and the
-- draggable trigger buttons for features that need a tap action.
local Float = { buttons = {}, labels = {}, showBtn = nil, showText = nil }

local function pointOverFloat(pos)
	local list = {}
	if Float.showBtn then
		list[1] = Float.showBtn
	end
	for _, btn in pairs(Float.buttons) do
		table.insert(list, btn)
	end
	for _, obj in ipairs(list) do
		if obj and obj.Parent and obj.Visible then
			local abs = obj.AbsolutePosition
			local size = obj.AbsoluteSize
			if pos.X >= abs.X and pos.X <= abs.X + size.X
				and pos.Y >= abs.Y and pos.Y <= abs.Y + size.Y then
				return true
			end
		end
	end
	return false
end

--============================= AUDIO =============================--
-- Assets and volumes taken from the original Sandevistan script:
-- Activate 1, Hum 0.75 (looped), ReplayStart 1, ReplayEnd 1.
local SOUND_IDS = {
	Activate = "rbxassetid://130840290979991",
	Hum = "rbxassetid://87407861133127",
	ReplayStart = "rbxassetid://104594227753486",
	ReplayEnd = "rbxassetid://123844681344865",
}

local Sfx = {
	record = { id = SOUND_IDS.Activate, volume = 1 },
	replay = { id = SOUND_IDS.ReplayStart, volume = 1 },
	finish = { id = SOUND_IDS.ReplayEnd, volume = 1 },
}

local function playSfx(kind)
	if unloaded then return end
	local spec = Sfx[kind]
	if not spec then return end
	local sound = Instance.new("Sound")
	sound.SoundId = spec.id
	sound.Volume = spec.volume
	sound.Parent = SoundService
	sound:Play()
	Debris:AddItem(sound, 10)
end

-- Looping hum while recording, same asset and volume as the original.
local sandHum

local function humStart()
	if unloaded then return end
	if not sandHum or sandHum.Parent == nil then
		sandHum = Instance.new("Sound")
		sandHum.Name = "BlissSandevistanHum"
		sandHum.SoundId = SOUND_IDS.Hum
		sandHum.Volume = 0.75
		sandHum.Looped = true
		sandHum.Parent = SoundService
	end
	if not sandHum.IsPlaying then
		sandHum:Play()
	end
end

local function humStop()
	if sandHum and sandHum.IsPlaying then
		sandHum:Stop()
	end
end

--========================== NOTIFICATIONS =========================--
local notifHolder
local notifCount = 0

local function notify(text, good)
	if unloaded then return end
	if notifHolder == nil or notifHolder.Parent == nil then
		notifHolder = Instance.new("Frame")
		notifHolder.Name = "Notifications"
		notifHolder.BackgroundTransparency = 1
		notifHolder.Size = UDim2.new(0, 280, 0, 300)
		notifHolder.Position = UDim2.new(1, -296, 0, 84)
		notifHolder.Parent = gui

		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 6)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = notifHolder
	end

	notifCount = notifCount + 1
	local card = Instance.new("Frame")
	card.BackgroundColor3 = C.panel
	card.BackgroundTransparency = 0.05
	card.BorderSizePixel = 0
	card.Size = UDim2.new(1, 0, 0, 38)
	card.LayoutOrder = notifCount
	card.Parent = notifHolder
	corner(card, 8)
	stroke(card, good and C.good or C.bad, 1, 0.35)

	local accent = Instance.new("Frame")
	accent.BackgroundColor3 = good and C.good or C.bad
	accent.BorderSizePixel = 0
	accent.Size = UDim2.new(0, 3, 1, -14)
	accent.Position = UDim2.new(0, 8, 0, 7)
	accent.Parent = card
	corner(accent, 2)

	label({
		Text = tostring(text),
		TextSize = 12,
		TextWrapped = true,
		Position = UDim2.new(0, 18, 0, 0),
		Size = UDim2.new(1, -28, 1, 0),
	}, card)

	task.delay(3, function()
		if not card.Parent then return end
		tween(card, 0.2, { BackgroundTransparency = 1 })
		task.wait(0.22)
		card:Destroy()
	end)
end

--============================ STORAGE ============================--
local function encode(data)
	local ok, out = pcall(function()
		return HttpService:JSONEncode(data)
	end)
	if ok then
		return out
	end
	return nil
end

local function decode(raw)
	local ok, out = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok then
		return out
	end
	return nil
end

local Storage = {}
local memory = {}

local hasWrite = type(writefile) == "function"
local hasRead = type(readfile) == "function"
local hasList = type(listfiles) == "function"
local hasDelete = type(delfile) == "function"
local hasFolders = type(makefolder) == "function"

if hasWrite and hasFolders then
	pcall(makefolder, "Bliss")
	pcall(makefolder, "Bliss/Configs")
end

local function cfgPath(name)
	return "Bliss/Configs/" .. name .. ".json"
end

function Storage.saveConfig(name, data)
	if not (hasWrite and hasRead) then
		memory[name] = data
		return true
	end
	local encoded = encode(data)
	if not encoded then
		return false
	end
	return (pcall(writefile, cfgPath(name), encoded))
end

function Storage.readConfig(name)
	if not (hasWrite and hasRead) then
		return memory[name]
	end
	local ok, raw = pcall(readfile, cfgPath(name))
	if not ok or type(raw) ~= "string" or raw == "" then
		return nil
	end
	local data = decode(raw)
	if type(data) == "table" then
		return data
	end
	return nil
end

function Storage.deleteConfig(name)
	memory[name] = nil
	if hasDelete then
		pcall(delfile, cfgPath(name))
	end
end

function Storage.listConfigs()
	local out = {}
	if hasList then
		local ok, files = pcall(listfiles, "Bliss/Configs")
		if ok and type(files) == "table" then
			for _, path in ipairs(files) do
				local n = tostring(path):match("([^/\\]+)%.json$")
				if n then
					table.insert(out, n)
				end
			end
		end
	end
	for n in pairs(memory) do
		local found = false
		for _, existing in ipairs(out) do
			if existing == n then
				found = true
				break
			end
		end
		if not found then
			table.insert(out, n)
		end
	end
	table.sort(out)
	return out
end

function Storage.saveSettings(settings)
	local encoded = encode(settings)
	if hasWrite and encoded then
		pcall(writefile, "Bliss/settings.json", encoded)
	end
end

function Storage.loadSettings()
	if hasWrite and hasRead then
		local ok, raw = pcall(readfile, "Bliss/settings.json")
		if ok and type(raw) == "string" and raw ~= "" then
			local data = decode(raw)
			if type(data) == "table" then
				return data
			end
		end
	end
	return {}
end

--============================= STATE =============================--
local State = {
	moveSpeed = 20,
	jumpSpeed = 42,
	playback = 1000,
	baseSpeed = nil,
	toggles = {},
	binds = {},
	uiKey = Enum.KeyCode.RightShift,
}

local rowRefs = {}
local featureById = {}
local toggleFeature
local refreshFeature
local setHoldFeature

local CharCache = { char = nil, hum = nil, root = nil }

local function bindCharacter()
	local char = LocalPlayer.Character
	CharCache.char = char
	CharCache.hum = char and char:FindFirstChildOfClass("Humanoid") or nil
	CharCache.root = char and char:FindFirstChild("HumanoidRootPart") or nil
end

local function currentHumanoid()
	local char = LocalPlayer.Character
	local hum = CharCache.hum
	if char ~= CharCache.char or not hum or not hum.Parent then
		bindCharacter()
		hum = CharCache.hum
	end
	return hum, CharCache.root
end

local function flatten(vector)
	local horizontal = Vector3.new(vector.X, 0, vector.Z)
	if horizontal.Magnitude < 0.001 then
		return Vector3.zero
	end
	return horizontal.Unit
end

-- mobile thumbstick, cached: the keyboard has no equivalent on touch
local cachedControls = nil
local function controlMoveVector()
	if not cachedControls then
		local ok, module = pcall(function()
			return require(LocalPlayer.PlayerScripts:WaitForChild("PlayerModule", 3))
		end)
		if ok and module then
			local okGet, controls = pcall(function()
				return module:GetControls()
			end)
			if okGet then
				cachedControls = controls
			end
		end
	end
	if not cachedControls then return nil end
	local okVec, vector = pcall(function()
		return cachedControls:GetMoveVector()
	end)
	if okVec then return vector end
	return nil
end

--======================== FRONT JUMP ============================--
-- Straight port of the original Front Jump script: WalkSpeed 36, a
-- per-frame state machine, a BodyVelocity on the HumanoidRootPart and a
-- forward dash on every run / landing with a 0.15s cooldown.
local JUMP_WALK_SPEED = 36
local JUMP_HORIZONTAL = 42
local JUMP_BODY_FORCE = 50
local JUMP_COOLDOWN = 0.15
local JUMP_GROUND_RAY = 4

local jumpBody = nil
local jumpLastAt = 0

local function clearJumpBody()
	if jumpBody then
		jumpBody:Destroy()
		jumpBody = nil
	end
end

local function getJumpBody(root)
	if jumpBody and jumpBody.Parent == root then
		return jumpBody
	end
	clearJumpBody()
	local bv = Instance.new("BodyVelocity")
	bv.Name = "BlissFrontJump"
	bv.MaxForce = Vector3.new(math.huge, 0, math.huge)
	bv.Parent = root
	jumpBody = bv
	return bv
end

local function jumpDirection(root)
	local cam = workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	if flat.Magnitude < 0.01 then
		return Vector3.new(0, 0, -1)
	end
	return flat.Unit
end

local function jumpAirborne(state)
	return state == Enum.HumanoidStateType.Jumping
		or state == Enum.HumanoidStateType.Freefall
		or state == Enum.HumanoidStateType.Flying
end

local function jumpBlocked(state)
	return state == Enum.HumanoidStateType.Swimming
		or state == Enum.HumanoidStateType.Dead
		or state == Enum.HumanoidStateType.Climbing
		or state == Enum.HumanoidStateType.Seated
end

local jumpRay = RaycastParams.new()
jumpRay.FilterType = Enum.RaycastFilterType.Exclude

local function jumpGrounded(hum, root)
	if hum.FloorMaterial ~= Enum.Material.Air then
		return true
	end
	jumpRay.FilterDescendantsInstances = { LocalPlayer.Character }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -JUMP_GROUND_RAY, 0), jumpRay)
	return hit ~= nil
end

-- dash speed comes from the Front Jump speed field; the body push keeps
-- its original ratio to that speed so the default 42 feels like the port.
local function jumpSpeeds()
	local speed = tonumber(State.jumpSpeed) or JUMP_HORIZONTAL
	if speed < 1 then speed = 1 end
	return speed, speed * (JUMP_BODY_FORCE / JUMP_HORIZONTAL)
end

local function jumpDash(hum, root)
	local dir = jumpDirection(root)
	local speed, push = jumpSpeeds()
	hum.Jump = true
	pcall(function()
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end)
	root.AssemblyLinearVelocity = Vector3.new(
		dir.X * speed,
		root.AssemblyLinearVelocity.Y,
		dir.Z * speed
	)
	local bv = getJumpBody(root)
	bv.Velocity = Vector3.new(dir.X * push, 0, dir.Z * push)
end

local function syncJumpSpeed()
	local hum = currentHumanoid()
	if not hum then return end
	if State.baseSpeed == nil or State.baseSpeed < 1 then
		State.baseSpeed = hum.WalkSpeed > 0 and hum.WalkSpeed or 16
	end
	if State.toggles.frontjump then
		hum.WalkSpeed = JUMP_WALK_SPEED
	else
		hum.WalkSpeed = State.baseSpeed
	end
end

local function frontJumpOff()
	clearJumpBody()
	syncJumpSpeed()
end

local function jumpStep()
	if unloaded or not State.toggles.frontjump then return end
	local hum, root = currentHumanoid()
	if not hum or not root or hum.Health <= 0 then return end

	local state = hum:GetState()
	if jumpBlocked(state) then return end

	local dir = jumpDirection(root)
	if jumpAirborne(state) then
		local bv = getJumpBody(root)
		local _, push = jumpSpeeds()
		bv.Velocity = Vector3.new(dir.X * push, 0, dir.Z * push)
		return
	end

	if not jumpGrounded(hum, root) then return end
	local now = os.clock()
	if now - jumpLastAt < JUMP_COOLDOWN then return end
	jumpLastAt = now
	jumpDash(hum, root)
end

-- Used by the mobile floating button: one dash on tap.
local function doFrontJump()
	if unloaded then return end
	local hum, root = currentHumanoid()
	if not hum or not root or hum.Health <= 0 then return end
	if jumpBlocked(hum:GetState()) then return end
	jumpLastAt = os.clock()
	jumpDash(hum, root)
end

--=========================== CLICK TP ===========================--
local function pointOverWindow(pos)
	if not window or not window.Visible then return false end
	local abs = window.AbsolutePosition
	local size = window.AbsoluteSize
	return pos.X >= abs.X and pos.X <= abs.X + size.X and pos.Y >= abs.Y and pos.Y <= abs.Y + size.Y
end

-- one teleport to a world position, snapped down to the floor under it
local function clickTpTo(position)
	local hum, root = currentHumanoid()
	if not hum or not root then return end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character }
	local result = workspace:Raycast(position + Vector3.new(0, 5, 0), Vector3.new(0, -20, 0), params)
	local target = result and result.Position or position
	root.CFrame = CFrame.new(target + Vector3.new(0, 3, 0))
end

-- teleport to where the mouse is aiming, unless the hub itself is in the way
local function clickTpAim()
	if unloaded or not State.toggles.clicktp then return false end
	if UserInputService:GetFocusedTextBox() then return false end
	if pointOverWindow(UserInputService:GetMouseLocation()) then return false end
	local hit = mouse.Hit
	if not hit then return false end
	clickTpTo(hit.Position)
	return true
end

-- PC: the keybind arms click TP while it is held (see setHoldFeature),
-- so a normal click teleports and letting go of the key disarms it.
mouse.Button1Down:Connect(function()
	clickTpAim()
end)

-- same thing from a tap, since touch does not fire mouse.Button1Down.
-- A tap is short and barely moves, so dragging the camera does not teleport.
local touchTap = nil

local function teleportToTouch(position)
	local cam = workspace.CurrentCamera
	local hum, root = currentHumanoid()
	if not cam or not hum or not root then return end

	local ray = cam:ScreenPointToRay(position.X, position.Y)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character }
	params.IgnoreWater = true

	local hit = workspace:Raycast(ray.Origin, ray.Direction * 4000, params)
	if not hit then return end

	local floor = workspace:Raycast(hit.Position + Vector3.new(0, 5, 0), Vector3.new(0, -20, 0), params)
	local target = floor and floor.Position or hit.Position
	root.CFrame = CFrame.new(target + Vector3.new(0, 3, 0))
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if unloaded or not State.toggles.clicktp then return end
	if input.UserInputType ~= Enum.UserInputType.Touch then return end
	if gameProcessed then return end
	if UserInputService:GetFocusedTextBox() then return end
	if pointOverWindow(input.Position) or pointOverFloat(input.Position) then return end
	touchTap = { input = input, pos = input.Position, at = os.clock() }
end)

UserInputService.InputEnded:Connect(function(input)
	local tap = touchTap
	if not tap or tap.input ~= input then return end
	touchTap = nil
	if unloaded or not State.toggles.clicktp then return end
	if (input.Position - tap.pos).Magnitude > 14 then return end
	if os.clock() - tap.at > 0.4 then return end
	if pointOverWindow(input.Position) or pointOverFloat(input.Position) then return end
	teleportToTouch(input.Position)
end)

--=========================== NPC ESP ============================--
local Esp = { items = {}, conn = nil }

local function espIsNpc(model)
	if not model or not model:IsA("Model") then return false end
	if model == LocalPlayer.Character then return false end
	if Players:GetPlayerFromCharacter(model) then return false end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end
	local lower = string.lower(model.Name)
	if model:GetAttribute("RangeDummy") then return false end
	if string.find(lower, "dummy", 1, true) then return false end
	if string.find(lower, "corpse", 1, true) then return false end
	local corpses = workspace:FindFirstChild("Corpses")
	if corpses and model:IsDescendantOf(corpses) then return false end
	return true
end

local function espAdd(model)
	if Esp.items[model] then return end
	if not espIsNpc(model) then return end

	local highlight = Instance.new("Highlight")
	highlight.Name = "BlissESP"
	highlight.FillColor = Color3.fromRGB(255, 64, 64)
	highlight.FillTransparency = 0.65
	highlight.OutlineColor = Color3.fromRGB(255, 190, 190)
	highlight.OutlineTransparency = 0.15
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = model
	Esp.items[model] = highlight
end

local function espScan()
	for _, descendant in ipairs(workspace:GetDescendants()) do
		if descendant:IsA("Model") then
			espAdd(descendant)
		end
	end
end

local function espEnable()
	espScan()
	if not Esp.conn then
		Esp.conn = workspace.DescendantAdded:Connect(function(instance)
			if not State.toggles.esp then return end
			if instance:IsA("Model") then
				espAdd(instance)
			end
		end)
	end
end

local function espDisable()
	if Esp.conn then
		Esp.conn:Disconnect()
		Esp.conn = nil
	end
	for model, highlight in pairs(Esp.items) do
		if highlight then
			highlight:Destroy()
		end
		Esp.items[model] = nil
	end
end

--====================== INSTANT INTERACT ========================--
local interactOriginals = {}
local interactHooked = {}
local interactConn = nil

local function interactApply(prompt)
	if not prompt:IsA("ProximityPrompt") then return end
	if not State.toggles.interact then return end

	if interactOriginals[prompt] == nil then
		interactOriginals[prompt] = prompt.HoldDuration
	end
	if prompt.HoldDuration ~= 0 then
		prompt.HoldDuration = 0
	end

	if not interactHooked[prompt] then
		interactHooked[prompt] = true
		prompt:GetPropertyChangedSignal("HoldDuration"):Connect(function()
			if not State.toggles.interact then return end
			if prompt.HoldDuration ~= 0 then
				prompt.HoldDuration = 0
			end
		end)
	end
end

local function interactScan()
	for _, descendant in ipairs(workspace:GetDescendants()) do
		if descendant:IsA("ProximityPrompt") then
			interactApply(descendant)
		end
	end
end

local function interactEnable()
	interactScan()
	if not interactConn then
		interactConn = workspace.DescendantAdded:Connect(function(instance)
			if not State.toggles.interact then return end
			if instance:IsA("ProximityPrompt") then
				interactApply(instance)
			end
		end)
	end
end

local function interactDisable()
	if interactConn then
		interactConn:Disconnect()
		interactConn = nil
	end
	for prompt, original in pairs(interactOriginals) do
		if prompt and prompt.Parent then
			prompt.HoldDuration = original
		end
	end
	interactOriginals = {}
	interactHooked = {}
end

--============================ NOCLIP ===========================--
local noclipSaved = {}

local noclipAcc = 0

local function noclipStep(dt)
	noclipAcc = noclipAcc + dt
	if noclipAcc < 0.1 then return end
	noclipAcc = 0

	local char = LocalPlayer.Character
	if not char then return end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if noclipSaved[part] == nil then
				noclipSaved[part] = part.CanCollide
			end
			part.CanCollide = false
		end
	end
end

local function noclipRestore()
	for part, value in pairs(noclipSaved) do
		if part and part.Parent then
			part.CanCollide = value
		end
	end
	noclipSaved = {}
end

--========================= CFrame MOVE ==========================--
local function cframeStep(dt)
	local hum, root = currentHumanoid()
	if not root then return end
	local cam = workspace.CurrentCamera
	if not cam then return end

	local look = flatten(cam.CFrame.LookVector)
	local right = flatten(cam.CFrame.RightVector)
	local direction = Vector3.new(0, 0, 0)

	if UI.mobile then
		local vector = controlMoveVector()
		if vector then
			direction = look * -vector.Z + right * vector.X
		end
	else
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			direction = direction + look
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			direction = direction - look
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			direction = direction + right
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			direction = direction - right
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			direction = direction + Vector3.yAxis
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			direction = direction - Vector3.yAxis
		end
	end

	if direction.Magnitude > 0 then
		direction = direction.Unit
	end

	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = root.CFrame + direction * State.moveSpeed * math.clamp(dt, 0, 0.1)
end

--============================ EFFECTS ===========================--
local Fx = { gui = nil, blur = nil, color = nil, lines = {}, frame = 0 }

local function fxStart(mode)
	if Fx.gui then return end

	local effects = Instance.new("ScreenGui")
	effects.Name = "BlissEffects"
	effects.IgnoreGuiInset = true
	effects.ResetOnSpawn = false
	effects.DisplayOrder = 999
	effects.Parent = parentGui
	Fx.gui = effects

	local tint = Instance.new("Frame")
	tint.BackgroundColor3 = Color3.fromRGB(0, 130, 255)
	tint.BackgroundTransparency = (mode == "REPLAY") and 0.88 or 0.95
	tint.BorderSizePixel = 0
	tint.Size = UDim2.fromScale(1, 1)
	tint.Parent = effects

	local flash = Instance.new("Frame")
	flash.BackgroundColor3 = Color3.fromRGB(100, 220, 255)
	flash.BackgroundTransparency = 0.15
	flash.BorderSizePixel = 0
	flash.Size = UDim2.fromScale(1, 1)
	flash.ZIndex = 10
	flash.Parent = effects
	tween(flash, 0.4, { BackgroundTransparency = 1 })

	Fx.lines = {}
	for _ = 1, 20 do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.fromOffset(math.random(35, 100), math.random(1, 3))
		line.Position = UDim2.fromScale(math.random(0, 100) / 100, math.random(0, 100) / 100)
		line.Rotation = math.random(0, 359)
		line.BackgroundColor3 = Color3.fromRGB(70, 210, 255)
		line.BackgroundTransparency = 0.65
		line.BorderSizePixel = 0
		line.Parent = effects
		table.insert(Fx.lines, line)
	end

	local blur = Instance.new("BlurEffect")
	blur.Name = "BlissBlur"
	blur.Size = (mode == "REPLAY") and 8 or 3
	blur.Parent = Lighting
	Fx.blur = blur

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = "BlissColor"
	color.TintColor = Color3.fromRGB(155, 220, 255)
	color.Contrast = 0.2
	color.Saturation = -0.15
	color.Brightness = 0.03
	color.Parent = Lighting
	Fx.color = color
end

local function fxStop()
	if Fx.gui then
		Fx.gui:Destroy()
		Fx.gui = nil
	end
	if Fx.blur then
		Fx.blur:Destroy()
		Fx.blur = nil
	end
	if Fx.color then
		Fx.color:Destroy()
		Fx.color = nil
	end
	Fx.lines = {}
end

local function fxStep()
	if not Fx.gui then return end
	Fx.frame = Fx.frame + 1
	if Fx.frame % 3 ~= 0 then return end
	for _, line in ipairs(Fx.lines) do
		line.BackgroundTransparency = 0.45 + math.random() * 0.4
	end
end

local function afterimage()
	local char = LocalPlayer.Character
	if not char or not char.Parent then return end

	local oldArchivable = char.Archivable
	char.Archivable = true
	local ok, ghost = pcall(function()
		return char:Clone()
	end)
	char.Archivable = oldArchivable
	if not ok or not ghost then return end

	ghost.Name = "BlissAfterimage"
	local hue = math.random()
	for _, object in ipairs(ghost:GetDescendants()) do
		if object:IsA("Script") or object:IsA("LocalScript")
			or object:IsA("Humanoid") or object:IsA("Animator") then
			object:Destroy()
		elseif object:IsA("BasePart") then
			object.Anchored = true
			object.CanCollide = false
			object.CanTouch = false
			object.CanQuery = false
			object.Material = Enum.Material.Neon
			object.Color = Color3.fromHSV(hue, 1, 1)
			object.Transparency = 0.25
		elseif object:IsA("Decal") or object:IsA("Texture") then
			object.Transparency = 1
		end
	end
	ghost.Parent = workspace
	pcall(function()
		ghost:PivotTo(char:GetPivot())
	end)
	Debris:AddItem(ghost, 0.4)
end

--========================= SANDEVISTAN ==========================--
-- Port of the original Sandevistan camera replay script: free camera
-- recording at 30 Hz, then a blitz replay of the recorded path with
-- rainbow afterimages, an energy trail, blue screen effects and the
-- original four sounds.
local SAND_CAMERA_SPEED = 55
local SAND_CAMERA_BOOST = 3
local SAND_SENSITIVITY = 0.006
local SAND_JUMP_HEIGHT = 20
local SAND_JUMP_DURATION = 1
local SAND_RECORD_INTERVAL = 1 / 30
local SAND_AFTERIMAGE_INTERVAL = 1 / 30

local Sand = {
	recording = false,
	playing = false,
	busy = false,
	path = {},
	camPos = nil,
	yaw = 0,
	pitch = 0,
	jumpStart = nil,
	jumpCool = false,
	acc = 0,
	saved = {},
	controls = nil,
	trail = nil,
	trailAttachments = {},
}

local function sandControls()
	local ok, module = pcall(function()
		return require(LocalPlayer.PlayerScripts:WaitForChild("PlayerModule"))
	end)
	if not ok or not module then
		return nil
	end
	local okControls, controls = pcall(function()
		return module:GetControls()
	end)
	if okControls then
		return controls
	end
	return nil
end

local function sandStart()
	if Sand.busy or Sand.recording or Sand.playing then return false end

	local hum, root = currentHumanoid()
	local cam = workspace.CurrentCamera
	if not hum or not root or not cam then
		notify("Sandevistan needs a character.", false)
		return false
	end

	Sand.busy = true
	Sand.recording = true
	Sand.playing = false
	Sand.path = {}
	Sand.acc = 0

	Sand.saved = {
		cameraType = cam.CameraType,
		cameraSubject = cam.CameraSubject,
		mouseBehavior = UserInputService.MouseBehavior,
		mouseIcon = UserInputService.MouseIconEnabled,
		anchored = root.Anchored,
		autoRotate = hum.AutoRotate,
		walkSpeed = hum.WalkSpeed,
		jumpPower = hum.JumpPower,
		jumpHeight = hum.JumpHeight,
	}

	root.Anchored = true
	hum.AutoRotate = false

	Sand.controls = sandControls()
	-- On mobile the thumbstick is the only way to steer, so leave it on.
	if Sand.controls and not UI.mobile then
		pcall(function()
			Sand.controls:Disable()
		end)
	end

	Sand.camPos = root.Position + Vector3.new(0, 2.5, 0)
	local look = root.CFrame.LookVector
	Sand.yaw = math.atan2(-look.X, -look.Z)
	Sand.pitch = 0
	Sand.jumpStart = nil
	Sand.jumpCool = false

	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.new(Sand.camPos) * CFrame.Angles(0, Sand.yaw, 0)

	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false

	playSfx("record")
	humStart()
	fxStart("RECORD")
	table.insert(Sand.path, cam.CFrame)
	return true
end

local function sandStep(dt)
	local cam = workspace.CurrentCamera
	if not cam then return end

	local delta = UserInputService:GetMouseDelta()
	Sand.yaw = Sand.yaw - delta.X * SAND_SENSITIVITY
	Sand.pitch = math.clamp(Sand.pitch - delta.Y * SAND_SENSITIVITY, -math.rad(85), math.rad(85))

	local rotation = CFrame.Angles(0, Sand.yaw, 0) * CFrame.Angles(Sand.pitch, 0, 0)

	local movement
	if UI.mobile and Sand.controls then
		local okMove, vector = pcall(function()
			return Sand.controls:GetMoveVector()
		end)
		if okMove and vector then
			movement = Vector3.new(vector.X, 0, vector.Z)
		else
			movement = Vector3.zero
		end
	else
		local x, z = 0, 0
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then x = x - 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then x = x + 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then z = z - 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then z = z + 1 end
		movement = Vector3.new(x, 0, z)
	end
	if movement.Magnitude > 0 then
		movement = movement.Unit
	end

	local speed = SAND_CAMERA_SPEED
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
		speed = speed * SAND_CAMERA_BOOST
	end

	Sand.camPos = Sand.camPos
		+ CFrame.Angles(0, Sand.yaw, 0):VectorToWorldSpace(movement) * speed * dt

	if UserInputService:IsKeyDown(Enum.KeyCode.Space) and not Sand.jumpCool then
		Sand.jumpStart = os.clock()
		Sand.jumpCool = true
	end

	local jumpOffset = 0
	if Sand.jumpStart then
		local alpha = math.clamp((os.clock() - Sand.jumpStart) / SAND_JUMP_DURATION, 0, 1)
		jumpOffset = math.sin(alpha * math.pi) * SAND_JUMP_HEIGHT
		if alpha >= 1 then
			Sand.jumpStart = nil
			task.delay(0.15, function()
				Sand.jumpCool = false
			end)
		end
	end

	cam.CFrame = CFrame.new(Sand.camPos + Vector3.new(0, jumpOffset, 0)) * rotation

	Sand.acc = Sand.acc + dt
	if Sand.acc >= SAND_RECORD_INTERVAL then
		Sand.acc = 0
		table.insert(Sand.path, cam.CFrame)
	end
end

-- touch look while recording: drag outside the hub window
UserInputService.InputChanged:Connect(function(input)
	if unloaded or not UI.mobile or not Sand.recording then return end
	if input.UserInputType ~= Enum.UserInputType.Touch then return end
	if pointOverWindow(input.Position) or pointOverFloat(input.Position) then return end
	local delta = input.Delta
	Sand.yaw = Sand.yaw - delta.X * 0.004
	Sand.pitch = math.clamp(Sand.pitch - delta.Y * 0.004, -math.rad(85), math.rad(85))
end)

local function sandTrailOn(root)
	if Sand.trail or not root then return end

	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 1.5, 0)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -1.5, 0)
	bottom.Parent = root

	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(0, 220, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 100, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(100, 0, 255)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Lifetime = 0.45
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = root

	Sand.trail = trail
	Sand.trailAttachments = { top, bottom }
end

local function sandTrailOff()
	if Sand.trail then
		Sand.trail:Destroy()
		Sand.trail = nil
	end
	for _, attachment in ipairs(Sand.trailAttachments) do
		if attachment then
			attachment:Destroy()
		end
	end
	Sand.trailAttachments = {}
end

local function sandRestoreView()
	local cam = workspace.CurrentCamera
	if Sand.controls then
		pcall(function()
			Sand.controls:Enable()
		end)
	end
	if cam then
		cam.CameraSubject = Sand.saved.cameraSubject or CharCache.hum
		cam.CameraType = Sand.saved.cameraType or Enum.CameraType.Custom
	end
	UserInputService.MouseBehavior = Sand.saved.mouseBehavior or Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = Sand.saved.mouseIcon ~= false
end

local function sandRestoreCharacter()
	local hum, root = currentHumanoid()
	if not root or not hum then return end
	root.Anchored = Sand.saved.anchored or false
	hum.AutoRotate = Sand.saved.autoRotate ~= false
	hum.WalkSpeed = Sand.saved.walkSpeed or 16
	hum.JumpPower = Sand.saved.jumpPower or 50
	hum.JumpHeight = Sand.saved.jumpHeight or 7.2
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function sandFinish(playEnd)
	if playEnd then
		playSfx("finish")
	end
	Sand.playing = false
	Sand.recording = false
	Sand.busy = false
	humStop()
	fxStop()
	sandTrailOff()
	sandRestoreCharacter()
	sandRestoreView()
	State.toggles.sandevistan = false
	refreshFeature("sandevistan")
end

local function sandReplay()
	local ok, err = pcall(function()
		local index = 1
		local progress = 0
		local playback = math.max(State.playback, 1)

		while Sand.playing and index < #Sand.path do
			local dt = RunService.Heartbeat:Wait()
			local first = Sand.path[index]
			local second = Sand.path[index + 1]

			local p1 = first.Position - Vector3.new(0, 2.5, 0)
			local p2 = second.Position - Vector3.new(0, 2.5, 0)
			local distance = (p2 - p1).Magnitude
			local duration = distance / playback

			if duration <= 0 then
				index = index + 1
			else
				progress = progress + dt / duration

				while progress >= 1 and index < #Sand.path do
					progress = progress - 1
					index = index + 1
					if index >= #Sand.path then
						break
					end
					first = Sand.path[index]
					second = Sand.path[index + 1]
					p1 = first.Position - Vector3.new(0, 2.5, 0)
					p2 = second.Position - Vector3.new(0, 2.5, 0)
					distance = (p2 - p1).Magnitude
					duration = distance / playback
					if duration <= 0 then
						duration = 0.000001
					end
				end

				if index < #Sand.path then
					first = Sand.path[index]
					second = Sand.path[index + 1]
					p1 = first.Position - Vector3.new(0, 2.5, 0)
					p2 = second.Position - Vector3.new(0, 2.5, 0)

					local alpha = math.clamp(progress, 0, 1)
					local direction = second.LookVector
					direction = Vector3.new(direction.X, 0, direction.Z)
					if direction.Magnitude < 0.001 then
						direction = Vector3.new(0, 0, -1)
					end

					local position = p1:Lerp(p2, alpha)
					local hum, root = currentHumanoid()
					if root then
						root.CFrame = CFrame.lookAt(position, position + direction.Unit)
					end
				end
			end
		end

		local hum, root = currentHumanoid()
		if root and #Sand.path > 0 then
			root.CFrame = CFrame.new(Sand.path[#Sand.path].Position - Vector3.new(0, 2.5, 0))
		end
	end)

	if not ok and err then
		warn("[Bliss] sandevistan replay: " .. tostring(err))
	end
	sandFinish(true)
	notify("Sandevistan replay finished.", true)
end

local function sandStop()
	if not Sand.recording then return end

	Sand.recording = false
	humStop()
	local cam = workspace.CurrentCamera
	if cam then
		table.insert(Sand.path, cam.CFrame)
	end

	local hum, root = currentHumanoid()
	if not hum or not root or #Sand.path < 2 then
		sandFinish(false)
		notify("Sandevistan: not enough recorded data.", false)
		return
	end

	Sand.playing = true
	fxStop()
	fxStart("REPLAY")
	playSfx("replay")
	sandTrailOn(root)

	root.Anchored = false
	hum.AutoRotate = false
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	if Sand.controls then
		pcall(function()
			Sand.controls:Enable()
		end)
	end

	task.spawn(function()
		while Sand.playing do
			afterimage()
			task.wait(SAND_AFTERIMAGE_INTERVAL)
		end
	end)

	task.spawn(sandReplay)
end

local function sandBusy()
	return Sand.playing
end

-- Mobile: the switch only arms the feature; the floating button records
-- and then replays. Turning the switch off cancels without replaying.
local function sandMobileOff()
	if Sand.recording then
		Sand.recording = false
		sandFinish(false)
		notify("Sandevistan recording cancelled.", false)
	elseif Sand.playing then
		sandFinish(false)
	end
end

local function sandTrigger()
	if unloaded then return end
	if Sand.playing then
		notify("Sandevistan is still replaying.", false)
		return
	end
	if Sand.recording then
		sandStop()
		local lbl = Float.labels.sandevistan
		if lbl then
			lbl.Text = "REPLAY"
		end
		return
	end
	sandStart()
	refreshFeature("sandevistan")
end

--========================== AUTO JUMP ==========================--
local AutoJump = { held = false, last = 0 }

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.KeyCode ~= Enum.KeyCode.Space then return end
	if gameProcessed then return end
	AutoJump.held = true
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Space then
		AutoJump.held = false
	end
end)

UserInputService.WindowFocusReleased:Connect(function()
	AutoJump.held = false
end)

local function autoJumpStep()
	if not State.toggles.autojump then return end
	-- Mobile has no Space key, so the switch alone keeps it hopping.
	if not UI.mobile and not AutoJump.held then return end

	local hum = currentHumanoid()
	if not hum or hum.Health <= 0 then return end
	if hum.FloorMaterial == Enum.Material.Air then return end

	local now = os.clock()
	if now - AutoJump.last < 0.05 then return end
	AutoJump.last = now
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
end

--========================= AUTO STRAFE =========================--
-- This one wraps Evade's own movement module, so it can only run there.
local Strafe = {
	installed = false,
	funcs = nil,
	originals = nil,
	spd = 0,
	extra = 0,
	dir = Vector2.new(0, -1),
	lastY = 0,
}

local STRAFE = {
	topSpeed = 35,
	maxSpeed = 60,
	cut = 0.65,
	backCut = 0.4,
	accel = 80,
	turn = 10,
	gain = 25,
	decay = 8,
	swingRef = 5,
	ease = 70,
	drag = 18,
	brake = 200,
	scale = 90,
}

local function strafeTurn(cur, goal, max)
	if goal.Magnitude < 1e-4 then return cur end
	if cur.Magnitude < 1e-4 then return goal.Unit end
	local a, b = cur.Unit, goal.Unit
	local ang = math.acos(math.clamp(a.X * b.X + a.Y * b.Y, -1, 1))
	if ang <= max then return b end
	local side = 1
	if (a.X * b.Y - a.Y * b.X) < 0 then side = -1 end
	local c, s = math.cos(max * side), math.sin(max * side)
	return Vector2.new(a.X * c - a.Y * s, a.X * s + a.Y * c)
end

local function strafeStep(dt, data, mover, state, grounded)
	if not (mover and mover.BaseMover) then return mover, state end
	if not State.toggles.autostrafe then return mover, state end

	local look = data:Get("LookCFrame")
	local input = data:Get("MoveDirection") or Vector3.zero
	local world = look and look:VectorToWorldSpace(input) or input
	local wish = Vector2.new(world.X, world.Z)
	local moving = wish.Magnitude > 0.05

	local aim = wish
	if not moving and look then
		aim = Vector2.new(look.LookVector.X, look.LookVector.Z)
	end
	Strafe.dir = strafeTurn(Strafe.dir, aim, STRAFE.turn * dt)

	local face = Strafe.dir
	if look then
		face = Vector2.new(look.LookVector.X, look.LookVector.Z)
	end
	local align = 1
	if face.Magnitude > 0 then
		align = Strafe.dir:Dot(face.Unit)
	end

	local cut
	if align >= 0 then
		cut = STRAFE.cut + (1 - STRAFE.cut) * align
	else
		cut = STRAFE.cut + (STRAFE.cut - STRAFE.backCut) * align
	end

	local y = Strafe.lastY
	if look then
		y = math.atan2(look.LookVector.X, look.LookVector.Z)
	end
	local dy = (y - Strafe.lastY + math.pi) % (2 * math.pi) - math.pi
	Strafe.lastY = y

	local swing = 0
	if dt > 0 then
		swing = math.clamp(math.abs(dy) / dt / STRAFE.swingRef, 0, 1)
	end

	local gain = 0
	if moving then
		gain = swing * STRAFE.gain
	end
	Strafe.extra = math.clamp(
		Strafe.extra + (gain - STRAFE.decay) * dt,
		0,
		STRAFE.maxSpeed - STRAFE.topSpeed
	)

	local target = 0
	if moving then
		target = (STRAFE.topSpeed + Strafe.extra) * cut
	end

	if Strafe.spd < target then
		Strafe.spd = math.min(target, Strafe.spd + STRAFE.accel * dt)
	elseif moving then
		Strafe.spd = math.max(target, Strafe.spd - STRAFE.ease * dt)
	elseif grounded then
		Strafe.spd = math.max(target, Strafe.spd - STRAFE.brake * dt)
	else
		Strafe.spd = math.max(target, Strafe.spd - STRAFE.drag * dt)
	end

	local v = Strafe.dir * (Strafe.spd * STRAFE.scale)
	mover.BaseMover.PlaneVelocity = v
	if state and state.Velocity then
		state.Velocity = Vector3.new(v.X, state.Velocity.Y, v.Y)
	end
	return mover, state
end

local function strafeEnable()
	if Strafe.installed then return true end

	local ok, funcs = pcall(function()
		local objects = game:GetService("ReplicatedStorage"):WaitForChild("Objects", 5)
		return require(objects.Game.Character.Client.Movement.MoveFunction.Functions)
	end)

	if not ok or not funcs or not funcs.Run or not funcs.Air then
		notify("Auto Strafe only works in Evade (movement module not found).", false)
		return false
	end

	Strafe.funcs = funcs
	Strafe.originals = { Run = funcs.Run, Air = funcs.Air }

	funcs.Run = function(dt, m, data, char, stats)
		local mover, state = Strafe.originals.Run(dt, m, data, char, stats)
		return strafeStep(dt, data, mover, state, true)
	end

	funcs.Air = function(dt, m, data, char, stats)
		local mover, state = Strafe.originals.Air(dt, m, data, char, stats)
		return strafeStep(dt, data, mover, state, false)
	end

	Strafe.installed = true
	return true
end

local function strafeDisable()
	if not Strafe.installed then return end
	local funcs = Strafe.funcs
	if funcs and Strafe.originals then
		funcs.Run = Strafe.originals.Run
		funcs.Air = Strafe.originals.Air
	end
	Strafe.installed = false
	Strafe.funcs = nil
	Strafe.originals = nil
	Strafe.spd = 0
	Strafe.extra = 0
	Strafe.dir = Vector2.new(0, -1)
end

--=========================== FEATURES ===========================--
local Features = {
	{
		id = "frontjump",
		name = "Front Jump",
		short = "FRONT\nJUMP",
		desc = "Dash forward toward the camera aim on every landing.",
		inputKey = "jumpSpeed",
		min = 1,
		max = 200,
		mobileTrigger = true,
		onTrigger = doFrontJump,
		onEnable = syncJumpSpeed,
		onDisable = frontJumpOff,
	},
	{
		id = "clicktp",
		name = "Click TP",
		desc = "PC: hold its keybind, then click the world. Mobile: switch on, then tap.",
		holdKey = true,
	},
	{
		id = "esp",
		name = "NPC ESP",
		desc = "Highlights NPCs through walls.",
		onEnable = espEnable,
		onDisable = espDisable,
	},
	{
		id = "interact",
		name = "Instant Interact",
		desc = "Proximity prompts trigger with no hold time.",
		onEnable = interactEnable,
		onDisable = interactDisable,
	},
	{
		id = "noclip",
		name = "Noclip",
		desc = "Walk through walls and props.",
		onDisable = noclipRestore,
	},
	{
		id = "cframe",
		name = "CFrame Move",
		desc = "Fly with WASD, Space up, Left Ctrl down.",
		inputKey = "moveSpeed",
		min = 1,
		max = 200,
	},
	{
		id = "sandevistan",
		name = "Sandevistan",
		short = "SAND",
		desc = "Free camera record, then blitz replay.",
		inputKey = "playback",
		min = 1,
		max = 5000,
		onEnable = sandStart,
		onDisable = sandStop,
		busy = sandBusy,
		mobileTrigger = true,
		mobileNoAuto = true,
		mobileOff = sandMobileOff,
		onTrigger = sandTrigger,
	},
	{
		id = "autojump",
		name = "Auto Jump",
		desc = "Hold Space to bunny hop on every landing.",
	},
	{
		id = "autostrafe",
		name = "Auto Strafe",
		desc = "Evade-only movement patch for faster strafing.",
		onEnable = strafeEnable,
		onDisable = strafeDisable,
	},
}

for _, f in ipairs(Features) do
	featureById[f.id] = f
	State.toggles[f.id] = false
	State.binds[f.id] = f.defaultKey and Enum.KeyCode[f.defaultKey] or nil
end

--=========================== KEYBINDS ===========================--
local listening = nil

local function pillText(id)
	local key = State.binds[id]
	return key and key.Name or "\u{2014}"
end

local function setBind(id, keyCode)
	State.binds[id] = keyCode
	local ref = rowRefs[id]
	if ref and ref.pill then
		ref.pill.Text = pillText(id)
		ref.pill.TextColor3 = keyCode and C.text or C.dim
	end
end

local function startListening(ref, id)
	listening = { ref = ref, id = id }
	ref.pill.Text = "..."
	notify("Press a key to bind. Backspace clears it, Escape cancels.", true)
end

local function finishListening(keyCode)
	local target = listening
	listening = nil
	if not target then return end

	if keyCode == Enum.KeyCode.Escape then
		setBind(target.id, State.binds[target.id])
		return
	end
	if keyCode == Enum.KeyCode.Backspace then
		setBind(target.id, nil)
		notify("Keybind removed.", true)
		return
	end
	setBind(target.id, keyCode)
	notify("Bound to " .. keyCode.Name, true)
end

--=========================== FEATURE UI =========================--
local function makeSwitch(parent)
	local tw = UI.mobile and 48 or 38
	local th = UI.mobile and 28 or 20
	local knobSize = th - 6

	local track = Instance.new("Frame")
	track.BackgroundColor3 = C.cardHi
	track.BorderSizePixel = 0
	track.Size = UDim2.new(0, tw, 0, th)
	track.Parent = parent
	corner(track, th / 2)

	local knob = Instance.new("Frame")
	knob.BackgroundColor3 = C.dim
	knob.BorderSizePixel = 0
	knob.Size = UDim2.new(0, knobSize, 0, knobSize)
	knob.Position = UDim2.new(0, 3, 0.5, -knobSize / 2)
	knob.Parent = track
	corner(knob, knobSize / 2)

	local hit = Instance.new("TextButton")
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.Size = UDim2.new(1, 0, 1, 0)
	hit.ZIndex = 5
	hit.Parent = track

	return track, knob, hit, knobSize
end

local function buildFeatureRow(feature, parent)
	local row = Instance.new("Frame")
	row.BackgroundColor3 = C.card
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, 0, 0, UI.mobile and 104 or 64)
	row.Parent = parent
	corner(row, 10)
	stroke(row, C.accent, 1, 0.85)

	local catcher = Instance.new("TextButton")
	catcher.Text = ""
	catcher.BackgroundTransparency = 1
	catcher.Size = UDim2.new(1, 0, 1, 0)
	catcher.ZIndex = 1
	catcher.Parent = row

	label({
		Text = feature.name,
		Font = Enum.Font.GothamBold,
		TextSize = UI.mobile and 16 or 15,
		Position = UDim2.new(0, 12, 0, 10),
		Size = UDim2.new(1, UI.mobile and -76 or -210, 0, 18),
		ZIndex = 3,
	}, row)

	label({
		Text = feature.desc,
		TextColor3 = C.dim,
		TextSize = UI.mobile and 12 or 11,
		TextWrapped = UI.mobile,
		Position = UDim2.new(0, 12, 0, UI.mobile and 32 or 30),
		Size = UDim2.new(1, UI.mobile and -76 or -210, 0, UI.mobile and 32 or 16),
		ZIndex = 3,
	}, row)

	local hint = label({
		Text = "right-click to unbind",
		TextColor3 = C.dim,
		TextSize = 10,
		Position = UDim2.new(0, 12, 0, 46),
		Size = UDim2.new(1, -210, 0, 14),
		ZIndex = 3,
	}, row)
	if UI.mobile then
		hint.Visible = false
	end

	local inputBox = nil
	if feature.inputKey then
		inputBox = Instance.new("TextBox")
		inputBox.BackgroundColor3 = C.cardHi
		inputBox.BorderSizePixel = 0
		inputBox.Font = Enum.Font.GothamMedium
		inputBox.TextSize = UI.mobile and 13 or 12
		inputBox.TextColor3 = C.text
		inputBox.PlaceholderText = "value"
		inputBox.PlaceholderColor3 = C.dim
		inputBox.Text = tostring(State[feature.inputKey])
		inputBox.Position = UDim2.new(1, -110, 0, UI.mobile and 70 or 20)
		inputBox.Size = UDim2.new(0, UI.mobile and 94 or 56, 0, UI.mobile and 30 or 24)
		inputBox.ZIndex = 3
		inputBox.Parent = row
		corner(inputBox, 6)
	end

	local pill = button(pillText(feature.id), row, {
		Size = UDim2.new(0, 52, 0, 24),
		Position = UDim2.new(1, feature.inputKey and -174 or -112, 0, 20),
		TextSize = 11,
		ZIndex = 3,
	})
	pill.TextColor3 = State.binds[feature.id] and C.text or C.dim
	if UI.mobile then
		pill.Visible = false
	end

	local track, knob, hit, knobSize = makeSwitch(row)
	track.Position = UDim2.new(1, UI.mobile and -62 or -50, 0, UI.mobile and 12 or 22)
	track.ZIndex = 3

	-- a hold feature has no switch on PC: its keybind is the on/off
	if feature.holdKey and not UI.mobile then
		track.Visible = false
		label({
			Text = "HOLD",
			Font = Enum.Font.GothamBold,
			TextColor3 = C.dim,
			TextSize = 9,
			Position = UDim2.new(1, -58, 0, 23),
			Size = UDim2.new(0, 52, 0, 14),
			ZIndex = 3,
		}, row)
	end

	local ref = {
		row = row,
		pill = pill,
		track = track,
		knob = knob,
		knobSize = knobSize,
		input = inputBox,
	}
	rowRefs[feature.id] = ref

	hit.MouseButton1Click:Connect(function()
		toggleFeature(feature.id)
	end)
	pill.MouseButton1Click:Connect(function()
		startListening(ref, feature.id)
	end)

	local function unbind()
		if not State.binds[feature.id] then
			notify("No keybind to remove.", false)
			return
		end
		setBind(feature.id, nil)
		if feature.holdKey then
			setHoldFeature(feature.id, false)
		end
		notify(feature.name .. " unbound.", true)
	end
	catcher.MouseButton2Click:Connect(unbind)
	hit.MouseButton2Click:Connect(unbind)
	pill.MouseButton2Click:Connect(unbind)

	if inputBox then
		inputBox.FocusLost:Connect(function()
			local value = tonumber(inputBox.Text)
			if not value then
				inputBox.Text = tostring(State[feature.inputKey])
				return
			end
			value = math.floor(value)
			value = math.clamp(value, feature.min or 1, feature.max or 1000)
			State[feature.inputKey] = value
			inputBox.Text = tostring(value)
		end)
	end

	return ref
end

--===================== MOBILE FLOATING CONTROLS ==================--
local function makeFloating(holder, hit, onTap)
	makeDraggable(holder, hit)
	local pressAt = nil
	local moved = false
	hit.InputBegan:Connect(function(input)
		if not isDragInput(input) then return end
		pressAt = input.Position
		moved = false
		local conn
		conn = UserInputService.InputChanged:Connect(function(current)
			if pressAt and (current.Position - pressAt).Magnitude > 10 then
				moved = true
			end
		end)
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				pressAt = nil
				conn:Disconnect()
			end
		end)
	end)
	hit.MouseButton1Click:Connect(function()
		if moved then return end
		onTap()
	end)
end

local function floatBase(holder, caption)
	holder.BackgroundColor3 = C.panel
	holder.BackgroundTransparency = 0.04
	holder.BorderSizePixel = 0
	corner(holder, 34)
	stroke(holder, C.accent, 1, 0.15)
	holder.ZIndex = 30
	holder.Parent = gui

	local text = label({
		Text = caption,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextWrapped = true,
		TextColor3 = C.text,
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.new(0, 4, 0, 4),
		ZIndex = 32,
	}, holder)

	local hit = Instance.new("TextButton")
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.Size = UDim2.new(1, 0, 1, 0)
	hit.ZIndex = 31
	hit.Parent = holder

	return text, hit
end

local function createFloatButton(feature)
	local holder = Instance.new("Frame")
	holder.Name = "BlissFloat_" .. feature.id
	holder.Size = UDim2.new(0, 68, 0, 68)
	local slot = 0
	for _ in pairs(Float.buttons) do
		slot = slot + 1
	end
	holder.Position = UDim2.new(1, -84, 0.36, slot * 78)

	local text, hit = floatBase(holder, feature.short or feature.name)
	Float.buttons[feature.id] = holder
	Float.labels[feature.id] = text

	makeFloating(holder, hit, function()
		if feature.onTrigger then
			feature.onTrigger()
		end
	end)

	return holder
end

local function createShowButton()
	if Float.showBtn then return end
	local holder = Instance.new("Frame")
	holder.Name = "BlissShow"
	holder.Size = UDim2.new(0, 48, 0, 48)
	holder.Position = UDim2.new(0, 12, 0.42, 0)

	local text, hit = floatBase(holder, "\u{2630}")
	Float.showBtn = holder
	Float.showText = text

	if window then
		text.Text = window.Visible and "\u{2715}" or "\u{2630}"
		window:GetPropertyChangedSignal("Visible"):Connect(function()
			text.Text = window.Visible and "\u{2715}" or "\u{2630}"
		end)
	end

	makeFloating(holder, hit, function()
		if window then
			window.Visible = not window.Visible
		end
	end)
end

local function refreshFloats()
	if not UI.mobile then return end

	for _, f in ipairs(Features) do
		if f.mobileTrigger then
			local on = State.toggles[f.id]
			local holder = Float.buttons[f.id]
			if on then
				if not holder or not holder.Parent then
					createFloatButton(f)
				else
					holder.Visible = true
				end
			elseif holder then
				holder.Visible = false
			end
		end
	end

	local sandLabel = Float.labels.sandevistan
	if sandLabel then
		if Sand.playing then
			sandLabel.Text = "REPLAY"
		elseif Sand.recording then
			sandLabel.Text = "STOP"
		else
			sandLabel.Text = "SAND"
		end
	end
end

Float.refresh = refreshFloats
Float.createShow = createShowButton

--====================== TOGGLE / REFRESH ========================--
-- a hold feature is only on while its keybind is held (PC click TP)
function setHoldFeature(id, on)
	if unloaded then return end
	local feature = featureById[id]
	if not feature then return end
	if (State.toggles[id] and true or false) == on then return end
	State.toggles[id] = on
	if on then
		if feature.onEnable then feature.onEnable() end
	elseif feature.onDisable then
		feature.onDisable()
	end
	refreshFeature(id)
end

function toggleFeature(id)
	if unloaded then return end
	local feature = featureById[id]
	if not feature then return end
	if feature.busy and feature.busy() then
		notify("Sandevistan is still replaying.", false)
		return
	end

	local on = not State.toggles[id]
	State.toggles[id] = on

	if on then
		if feature.onEnable and not (UI.mobile and feature.mobileNoAuto) then
			if feature.onEnable() == false then
				State.toggles[id] = false
				refreshFeature(id)
				return
			end
		end
	elseif UI.mobile and feature.mobileOff then
		feature.mobileOff()
	elseif feature.onDisable then
		feature.onDisable()
	end

	refreshFeature(id)
	local message = feature.name .. (State.toggles[id] and " enabled" or " disabled")
	if UI.mobile and feature.mobileTrigger and State.toggles[id] then
		message = feature.name .. " on \u{2014} tap its floating button."
	end
	notify(message, State.toggles[id])
end

function refreshFeature(id)
	if unloaded then return end
	local ref = rowRefs[id]
	if not ref then return end
	local on = State.toggles[id] and true or false
	local feature = featureById[id]

	local knobSize = ref.knobSize or 14
	tween(ref.track, 0.15, { BackgroundColor3 = on and C.accent or C.cardHi })
	tween(ref.knob, 0.15, {
		Position = on and UDim2.new(1, -(knobSize + 3), 0.5, -knobSize / 2)
			or UDim2.new(0, 3, 0.5, -knobSize / 2),
		BackgroundColor3 = on and Color3.fromRGB(255, 255, 255) or C.dim,
	})
	ref.pill.Text = pillText(id)
	ref.pill.TextColor3 = State.binds[id] and C.text or C.dim
	if ref.input and feature and feature.inputKey then
		ref.input.Text = tostring(State[feature.inputKey])
	end
	refreshFloats()
end

local function refreshAll()
	for _, f in ipairs(Features) do
		refreshFeature(f.id)
	end
end

--========================= CONFIG SNAPSHOT ========================--
local function snapshot()
	local data = {
		moveSpeed = State.moveSpeed,
		jumpSpeed = State.jumpSpeed,
		playback = State.playback,
		toggles = {},
		binds = {},
	}
	for _, f in ipairs(Features) do
		data.toggles[f.id] = State.toggles[f.id] and true or false
		local key = State.binds[f.id]
		if key then
			data.binds[f.id] = key.Name
		end
	end
	return data
end

local function applySnapshot(data)
	State.moveSpeed = tonumber(data.moveSpeed) or 20
	State.jumpSpeed = math.clamp(tonumber(data.jumpSpeed) or 42, 1, 200)
	State.playback = tonumber(data.playback) or 1000

	for _, f in ipairs(Features) do
		local want = (data.toggles and data.toggles[f.id]) and true or false

		-- never auto-start a recording from a config
		if f.id == "sandevistan" then
			want = false
		end

		if want ~= (State.toggles[f.id] and true or false) then
			State.toggles[f.id] = want
			if want then
				if f.onEnable then
					f.onEnable()
				end
			else
				if f.onDisable then
					f.onDisable()
				end
			end
		end

		local name = data.binds and data.binds[f.id]
		local key = nil
		if name then
			pcall(function()
				key = Enum.KeyCode[name]
			end)
		end
		State.binds[f.id] = key
	end

	syncJumpSpeed()

	refreshAll()
end

--=========================== THE HUB UI ===========================--
local configList, pages, tabButtons
local Configs = { autoload = nil }

local function selectTab(key)
	for name, page in pairs(pages) do
		page.Visible = (name == key)
	end
	for name, btn in pairs(tabButtons) do
		local active = (name == key)
		tween(btn, 0.15, {
			BackgroundColor3 = active and C.accent or C.card,
			TextColor3 = active and Color3.fromRGB(255, 255, 255) or C.dim,
		})
	end
end

local function buildFeaturesPage(parent)
	local page = Instance.new("Frame")
	page.BackgroundTransparency = 1
	page.Size = UDim2.new(1, 0, 1, 0)
	page.Parent = parent

	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.new(0, 16, 0, 16)
	scroll.Size = UDim2.new(1, -32, 1, -32)
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = C.accent
	scroll.ScrollBarImageTransparency = 0.3
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = page

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	for _, feature in ipairs(Features) do
		buildFeatureRow(feature, scroll)
	end

	return page
end

local function refreshConfigList()
	if not configList then return end
	for _, child in ipairs(configList:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local names = Storage.listConfigs()

	if #names == 0 then
		label({
			Text = "No saved configs yet. Type a name above and press Save.",
			TextColor3 = C.dim,
			TextSize = 12,
			TextWrapped = true,
			Size = UDim2.new(1, 0, 0, 40),
		}, configList)
		return
	end

	for _, name in ipairs(names) do
		local row = Instance.new("Frame")
		row.BackgroundColor3 = (Configs.autoload == name) and C.cardHi or C.card
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, UI.mobile and 48 or 38)
		row.Parent = configList
		corner(row, 8)

		label({
			Text = name,
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			Position = UDim2.new(0, 12, 0, 0),
			Size = UDim2.new(1, UI.mobile and -178 or -160, 1, 0),
		}, row)

		local loadBtn = button("Load", row, {
			Size = UDim2.new(0, UI.mobile and 56 or 50, 0, UI.mobile and 32 or 26),
			Position = UDim2.new(1, UI.mobile and -164 or -154, 0, UI.mobile and 8 or 6),
			TextSize = UI.mobile and 12 or 11,
		}, true)

		local autoBtn = button(Configs.autoload == name and "\u{2605}" or "\u{2606}", row, {
			Size = UDim2.new(0, UI.mobile and 44 or 40, 0, UI.mobile and 32 or 26),
			Position = UDim2.new(1, UI.mobile and -102 or -98, 0, UI.mobile and 8 or 6),
			TextSize = 14,
			TextColor3 = Configs.autoload == name and C.accent or C.dim,
		}, true)

		local delBtn = button("\u{2715}", row, {
			Size = UDim2.new(0, UI.mobile and 36 or 32, 0, UI.mobile and 32 or 26),
			Position = UDim2.new(1, UI.mobile and -54 or -52, 0, UI.mobile and 8 or 6),
			TextSize = 12,
			BackgroundColor3 = C.card,
		}, true)

		loadBtn.MouseButton1Click:Connect(function()
			local data = Storage.readConfig(name)
			if not data then
				notify('Could not read "' .. name .. '"', false)
				return
			end
			applySnapshot(data)
			notify('Loaded "' .. name .. '"', true)
		end)

		autoBtn.MouseButton1Click:Connect(function()
			if Configs.autoload == name then
				Configs.autoload = nil
				notify("Autoload cleared.", true)
			else
				Configs.autoload = name
				notify('Autoload set to "' .. name .. '"', true)
			end
			Storage.saveSettings({ autoload = Configs.autoload, uiKey = State.uiKey.Name })
			refreshConfigList()
		end)

		delBtn.MouseButton1Click:Connect(function()
			if Configs.autoload == name then
				Configs.autoload = nil
				Storage.saveSettings({ autoload = nil, uiKey = State.uiKey.Name })
			end
			Storage.deleteConfig(name)
			notify('Deleted "' .. name .. '"', false)
			refreshConfigList()
		end)
	end
end

local function buildConfigsPage(parent)
	local page = Instance.new("Frame")
	page.BackgroundTransparency = 1
	page.Size = UDim2.new(1, 0, 1, 0)
	page.Parent = parent

	local nameBox = Instance.new("TextBox")
	nameBox.BackgroundColor3 = C.card
	nameBox.BorderSizePixel = 0
	nameBox.Font = Enum.Font.GothamMedium
	nameBox.TextSize = 12
	nameBox.TextColor3 = C.text
	nameBox.PlaceholderText = "Config name"
	nameBox.PlaceholderColor3 = C.dim
	nameBox.Text = ""
	nameBox.TextXAlignment = Enum.TextXAlignment.Left
	nameBox.Position = UDim2.new(0, 16, 0, 16)
	nameBox.Size = UDim2.new(1, -136, 0, 34)
	nameBox.Parent = page
	corner(nameBox, 8)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.Parent = nameBox

	local saveBtn = button("Save", page, {
		Size = UDim2.new(0, 96, 0, 34),
		Position = UDim2.new(1, -112, 0, 16),
		BackgroundColor3 = C.accent,
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
	}, true)

	local function save()
		local name = nameBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
		name = name:gsub("[^%w _%-%.]", "")
		if name == "" then
			notify("Enter a config name first.", false)
			return
		end
		if Storage.saveConfig(name, snapshot()) then
			nameBox.Text = ""
			notify('Saved "' .. name .. '"', true)
			refreshConfigList()
		else
			notify("Failed to save config.", false)
		end
	end

	saveBtn.MouseButton1Click:Connect(save)
	nameBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			save()
		end
	end)

	label({
		Text = "Saved configs",
		TextColor3 = C.dim,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		Position = UDim2.new(0, 16, 0, 58),
		Size = UDim2.new(1, -32, 0, 16),
	}, page)

	configList = Instance.new("ScrollingFrame")
	configList.BackgroundTransparency = 1
	configList.BorderSizePixel = 0
	configList.Position = UDim2.new(0, 16, 0, 80)
	configList.Size = UDim2.new(1, -32, 1, -132)
	configList.ScrollBarThickness = 4
	configList.ScrollBarImageColor3 = C.accent
	configList.ScrollBarImageTransparency = 0.3
	configList.CanvasSize = UDim2.new(0, 0, 0, 0)
	configList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	configList.Parent = page

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = configList

	label({
		Text = "Autoloaded when the hub opens. Press the star to pick it.",
		TextColor3 = C.dim,
		TextSize = 10,
		Position = UDim2.new(0, 16, 1, -40),
		Size = UDim2.new(1, -32, 0, 24),
		TextWrapped = true,
	}, page)

	return page
end

local httpRequest = (syn and syn.request)
	or (http and http.request)
	or (fluxus and fluxus.request)
	or (krnl and krnl.request)
	or (type(request) == "function" and request)
	or nil

local miscStatus

local function setStatus(text, good)
	if miscStatus then
		miscStatus.Text = text
		miscStatus.TextColor3 = good and C.good or C.dim
	end
end

local function rejoin()
	setStatus("Rejoining...", true)
	local ok = pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
	end)
	if not ok then
		local ok2 = pcall(function()
			TeleportService:Teleport(game.PlaceId, LocalPlayer)
		end)
		if not ok2 then
			setStatus("Teleport blocked by this game.", false)
			notify("Rejoin failed (game may block teleports).", false)
			return
		end
	end
	notify("Rejoining server...", true)
end

local function serverHop()
	if not httpRequest then
		setStatus("This executor cannot send HTTP requests.", false)
		notify("Server hop needs an executor with HTTP support.", false)
		return
	end

	setStatus("Fetching servers...", true)

	local servers = {}
	local ok = pcall(function()
		local cursor = ""
		for _ = 1, 4 do
			local url = string.format(
				"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100&cursor=%s",
				game.PlaceId,
				cursor
			)
			local res = httpRequest({ Url = url, Method = "GET" })
			if not res or not res.Body then
				break
			end
			local data = decode(res.Body)
			if not data or not data.data then
				break
			end
			for _, server in ipairs(data.data) do
				if server.id and server.id ~= game.JobId then
					if server.playing and server.maxPlayers and server.playing < server.maxPlayers then
						table.insert(servers, server.id)
					end
				end
			end
			if data.nextPageCursor and data.nextPageCursor ~= "" then
				cursor = data.nextPageCursor
			else
				break
			end
		end
	end)

	if not ok then
		setStatus("Server list request failed.", false)
		notify("Could not fetch the server list.", false)
		return
	end

	if #servers == 0 then
		setStatus("No open servers found.", false)
		notify("No joinable servers right now.", false)
		return
	end

	local chosen = servers[math.random(1, #servers)]
	setStatus("Hopping...", true)
	local teleported = pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, chosen, LocalPlayer)
	end)
	if teleported then
		notify("Hopping to a new server...", true)
	else
		setStatus("Teleport failed.", false)
		notify("Server hop failed (teleports blocked?).", false)
	end
end

local function buildMiscPage(parent)
	local page = Instance.new("Frame")
	page.BackgroundTransparency = 1
	page.Size = UDim2.new(1, 0, 1, 0)
	page.Parent = parent

	button("Rejoin", page, {
		Size = UDim2.new(UI.mobile and 1 or 0, UI.mobile and -32 or 150, 0, UI.mobile and 44 or 38),
		Position = UDim2.new(0, 16, 0, 16),
		BackgroundColor3 = C.card,
		Font = Enum.Font.GothamBold,
	}, true).MouseButton1Click:Connect(rejoin)

	button("Server Hop", page, {
		Size = UDim2.new(UI.mobile and 1 or 0, UI.mobile and -32 or 150, 0, UI.mobile and 44 or 38),
		Position = UDim2.new(0, UI.mobile and 16 or 176, 0, UI.mobile and 66 or 16),
		BackgroundColor3 = C.card,
		Font = Enum.Font.GothamBold,
	}, true).MouseButton1Click:Connect(serverHop)

	miscStatus = label({
		Text = "Ready.",
		TextColor3 = C.dim,
		TextSize = 11,
		Position = UDim2.new(0, 16, 0, UI.mobile and 122 or 62),
		Size = UDim2.new(1, -32, 0, 18),
	}, page)

	local divider = Instance.new("Frame")
	divider.BackgroundColor3 = C.cardHi
	divider.BorderSizePixel = 0
	divider.Size = UDim2.new(1, -32, 0, 1)
	divider.Position = UDim2.new(0, 16, 0, UI.mobile and 154 or 96)
	divider.Parent = page

	label({
		Text = "Show / hide keybind",
		TextSize = 12,
		Position = UDim2.new(0, 16, 0, UI.mobile and 176 or 114),
		Size = UDim2.new(1, -160, 0, 20),
		Visible = not UI.mobile,
	}, page)

	local uiPill = button(State.uiKey and State.uiKey.Name or "...", page, {
		Size = UDim2.new(0, 88, 0, 26),
		Position = UDim2.new(1, -104, 0, UI.mobile and 174 or 112),
		TextSize = 11,
		Visible = not UI.mobile,
	}, true)

	uiPill.MouseButton1Click:Connect(function()
		listening = { ui = true }
		uiPill.Text = "..."
		notify("Press a key to show/hide the hub.", true)
	end)

	label({
		Text = "Unloads the hub, restores your character and clears effects.",
		TextColor3 = C.dim,
		TextSize = 11,
		Position = UDim2.new(0, 16, 0, UI.mobile and 176 or 150),
		Size = UDim2.new(1, -32, 0, 18),
	}, page)

	button("Unload Bliss.", page, {
		Size = UDim2.new(0, 150, 0, 34),
		Position = UDim2.new(0, 16, 0, UI.mobile and 202 or 174),
		BackgroundColor3 = C.bad,
		TextColor3 = Color3.fromRGB(255, 255, 255),
		Font = Enum.Font.GothamBold,
	}, true).MouseButton1Click:Connect(function()
		local hum = currentHumanoid()
		if hum and State.baseSpeed then
			hum.WalkSpeed = State.baseSpeed
		end
		unloaded = true
		Sand.playing = false
		Sand.recording = false
		strafeDisable()
		AutoJump.held = false
		noclipRestore()
		espDisable()
		interactDisable()
		fxStop()
		sandTrailOff()
		humStop()
		clearJumpBody()
		if sandHum then
			sandHum:Destroy()
			sandHum = nil
		end
		gui:Destroy()
	end)

	return page
end

local function buildHub()
	window = Instance.new("Frame")
	window.Name = "Window"
	window.BackgroundColor3 = C.bg
	window.BorderSizePixel = 0
	if UI.mobile then
		MIN_W, MIN_H = 300, 360
		local vp = viewport()
		local w = math.clamp(math.floor(vp.X * 0.94), 300, 560)
		local h = math.clamp(math.floor(vp.Y * 0.72), 360, 780)
		window.Size = UDim2.new(0, w, 0, h)
		window.Position = UDim2.new(0.5, -w / 2, 0.5, -h / 2)
	else
		window.Size = UDim2.new(0, 600, 0, 400)
		window.Position = UDim2.new(0.5, -300, 0.5, -200)
	end
	window.Parent = gui
	corner(window, 14)
	stroke(window, C.accent, 1, 0.55)

	-- bottom-right resize grip
	local grip = Instance.new("Frame")
	grip.Name = "ResizeGrip"
	grip.BackgroundTransparency = 1
	local gripSize = UI.mobile and 34 or 16
	grip.Size = UDim2.new(0, gripSize, 0, gripSize)
	grip.Position = UDim2.new(1, -gripSize, 1, -gripSize)
	grip.ZIndex = 8
	grip.Parent = window

	for i = 0, 1 do
		local line = Instance.new("Frame")
		line.BackgroundColor3 = C.dim
		line.BackgroundTransparency = 0.25
		line.BorderSizePixel = 0
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.new(0, 8, 0, 1)
		line.Position = UDim2.new(1, -(3 + i * 4), 1, -(4 + i * 4))
		line.Rotation = -45
		line.ZIndex = 8
		line.Parent = grip
	end

	local gripHit = Instance.new("TextButton")
	gripHit.Text = ""
	gripHit.BackgroundTransparency = 1
	gripHit.Size = UDim2.new(1, 0, 1, 0)
	gripHit.ZIndex = 9
	gripHit.Parent = grip

	makeResizable(window, gripHit)

	local header = Instance.new("Frame")
	header.BackgroundColor3 = C.panel
	header.BorderSizePixel = 0
	header.Size = UDim2.new(1, 0, 0, 56)
	header.Parent = window
	corner(header, 14)

	local headerFix = Instance.new("Frame")
	headerFix.BackgroundColor3 = C.panel
	headerFix.BorderSizePixel = 0
	headerFix.Size = UDim2.new(1, 0, 0, 20)
	headerFix.Position = UDim2.new(0, 0, 1, -20)
	headerFix.Parent = header

	makeDraggable(window, header)

	label({
		Text = "Bliss.",
		Font = Enum.Font.GothamBlack,
		TextSize = 22,
		Position = UDim2.new(0, 18, 0, 14),
		Size = UDim2.new(0, 90, 0, 28),
	}, header)

	local dot = Instance.new("Frame")
	dot.BackgroundColor3 = C.accent
	dot.BorderSizePixel = 0
	dot.Size = UDim2.new(0, 5, 0, 5)
	dot.Position = UDim2.new(0, 86, 0, 30)
	dot.Parent = header
	corner(dot, 3)

	local closeBtn = button("\u{2715}", header, {
		Size = UDim2.new(0, 28, 0, 28),
		Position = UDim2.new(1, -44, 0, 14),
		BackgroundColor3 = C.card,
		TextSize = 13,
		ZIndex = 4,
	}, true)
	closeBtn.MouseButton1Click:Connect(function()
		window.Visible = false
	end)

	pages = {}
	tabButtons = {}

	local function makeTab(key, text, offset)
		local btn = button(text, header, {
			Size = UDim2.new(0, 82, 0, 28),
			Position = UDim2.new(0, offset, 0, 14),
			BackgroundColor3 = C.card,
			TextColor3 = C.dim,
			TextSize = 12,
			ZIndex = 4,
		}, true)
		btn.MouseButton1Click:Connect(function()
			selectTab(key)
		end)
		tabButtons[key] = btn
	end

	makeTab("features", "Features", 112)
	makeTab("configs", "Configs", 202)
	makeTab("misc", "Misc", 292)

	local content = Instance.new("Frame")
	content.BackgroundTransparency = 1
	content.Position = UDim2.new(0, 0, 0, 56)
	content.Size = UDim2.new(1, 0, 1, -56)
	content.ClipsDescendants = true
	content.Parent = window

	pages.features = buildFeaturesPage(content)
	pages.configs = buildConfigsPage(content)
	pages.misc = buildMiscPage(content)

	if UI.mobile then
		-- title on top, tabs as a full-width touch row underneath
		header.Size = UDim2.new(1, 0, 0, 104)
		local order = { "features", "configs", "misc" }
		for i, key in ipairs(order) do
			local btn = tabButtons[key]
			btn.Size = UDim2.new(1 / 3, -12, 0, 36)
			btn.Position = UDim2.new((i - 1) / 3, 8, 0, 56)
			btn.TextSize = 13
		end
		content.Position = UDim2.new(0, 0, 0, 104)
		content.Size = UDim2.new(1, 0, 1, -104)
		Float.createShow()
	end

	local hum = currentHumanoid()
	if hum then
		State.baseSpeed = hum.WalkSpeed
	end

	local settings = Storage.loadSettings()
	if type(settings.uiKey) == "string" then
		local ok, key = pcall(function()
			return Enum.KeyCode[settings.uiKey]
		end)
		if ok and key then
			State.uiKey = key
		end
	end
	Configs.autoload = type(settings.autoload) == "string" and settings.autoload or nil

	refreshAll()
	refreshConfigList()
	selectTab("features")

	if Configs.autoload then
		local data = Storage.readConfig(Configs.autoload)
		if data then
			applySnapshot(data)
			notify('Autoloaded "' .. Configs.autoload .. '"', true)
		else
			notify('Autoload config "' .. Configs.autoload .. '" is missing.', false)
		end
	end
end

--=========================== PASSWORD UI ==========================--
local pwLayer = Instance.new("Frame")
pwLayer.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
pwLayer.BackgroundTransparency = 0.45
pwLayer.BorderSizePixel = 0
pwLayer.Size = UDim2.new(1, 0, 1, 0)
pwLayer.Visible = false
pwLayer.Parent = gui

local pwCard = Instance.new("Frame")
pwCard.BackgroundColor3 = C.bg
pwCard.BorderSizePixel = 0
pwCard.Size = UDim2.new(0, 300, 0, 176)
pwCard.Position = UDim2.new(0.5, -150, 0.5, -88)
pwCard.Parent = pwLayer
corner(pwCard, 14)
stroke(pwCard, C.accent, 1, 0.4)

local pwHome = pwCard.Position

label({
	Text = "Bliss.",
	Font = Enum.Font.GothamBlack,
	TextSize = 24,
	Position = UDim2.new(0, 24, 0, 22),
	Size = UDim2.new(1, -48, 0, 30),
}, pwCard)

label({
	Text = "Enter the password to continue",
	TextColor3 = C.dim,
	TextSize = 11,
	Position = UDim2.new(0, 24, 0, 54),
	Size = UDim2.new(1, -48, 0, 16),
}, pwCard)

local pwBox = Instance.new("TextBox")
pwBox.BackgroundColor3 = C.card
pwBox.BorderSizePixel = 0
pwBox.Font = Enum.Font.GothamMedium
pwBox.TextSize = 14
pwBox.TextColor3 = C.text
pwBox.PlaceholderText = "Password"
pwBox.PlaceholderColor3 = C.dim
pwBox.Text = ""
pwBox.ClearTextOnFocus = false
pwBox.Position = UDim2.new(0, 24, 0, 80)
pwBox.Size = UDim2.new(1, -48, 0, 36)
pwBox.Parent = pwCard
corner(pwBox, 8)

local pwPad = Instance.new("UIPadding")
pwPad.PaddingLeft = UDim.new(0, 12)
pwPad.Parent = pwBox

local pwError = label({
	Text = "",
	TextColor3 = C.bad,
	TextSize = 11,
	Position = UDim2.new(0, 24, 0, 122),
	Size = UDim2.new(1, -48, 0, 16),
}, pwCard)

local pwBtn = button("Unlock", pwCard, {
	Size = UDim2.new(1, -48, 0, 32),
	Position = UDim2.new(0, 24, 0, 142),
	BackgroundColor3 = C.accent,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Font = Enum.Font.GothamBold,
}, true)

local unlocked = false

local function shake()
	local x = pwHome.X.Offset
	for i = 1, 4 do
		pwCard.Position = UDim2.new(0.5, x + ((i % 2 == 0) and 10 or -10), 0.5, -88)
		task.wait(0.04)
	end
	pwCard.Position = pwHome
end

local function tryUnlock()
	if unlocked then return end
	local typed = tostring(pwBox.Text):gsub("%s", "")
	if typed == PASSWORD then
		unlocked = true
		pwLayer:Destroy()
		local ok, err = pcall(buildHub)
		if not ok then
			warn("[Bliss] " .. tostring(err))
			notify("Hub failed to build: " .. tostring(err), false)
		end
	else
		pwError.Text = "Incorrect password."
		pwBox.Text = ""
		shake()
	end
end

pwBtn.MouseButton1Click:Connect(tryUnlock)
pwBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		tryUnlock()
	end
end)

--====================== PLATFORM CHOICE =========================--
local platLayer = Instance.new("Frame")
platLayer.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
platLayer.BackgroundTransparency = 0.45
platLayer.BorderSizePixel = 0
platLayer.Size = UDim2.new(1, 0, 1, 0)
platLayer.Parent = gui

local platCard = Instance.new("Frame")
platCard.BackgroundColor3 = C.bg
platCard.BorderSizePixel = 0
platCard.Size = UDim2.new(0, 340, 0, 212)
platCard.Position = UDim2.new(0.5, -170, 0.5, -106)
platCard.Parent = platLayer
corner(platCard, 14)
stroke(platCard, C.accent, 1, 0.4)

label({
	Text = "Bliss.",
	Font = Enum.Font.GothamBlack,
	TextSize = 26,
	Position = UDim2.new(0, 24, 0, 20),
	Size = UDim2.new(1, -48, 0, 34),
}, platCard)

label({
	Text = "Are you on Mobile or PC?",
	TextColor3 = C.dim,
	TextSize = 12,
	Position = UDim2.new(0, 24, 0, 58),
	Size = UDim2.new(1, -48, 0, 18),
}, platCard)

local function choosePlatform(mobile)
	UI.mobile = mobile
	if platLayer then
		platLayer:Destroy()
		platLayer = nil
	end
	pwLayer.Visible = true
	notify(mobile and "Mobile layout loaded." or "PC layout loaded.", true)
	if not mobile then
		task.defer(function()
			pcall(function()
				pwBox:CaptureFocus()
			end)
		end)
	end
end

button("Mobile", platCard, {
	Size = UDim2.new(0, 140, 0, 48),
	Position = UDim2.new(0, 24, 0, 96),
	BackgroundColor3 = C.card,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
}, true).MouseButton1Click:Connect(function()
	choosePlatform(true)
end)

button("PC", platCard, {
	Size = UDim2.new(0, 140, 0, 48),
	Position = UDim2.new(0, 176, 0, 96),
	BackgroundColor3 = C.accent,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Font = Enum.Font.GothamBold,
	TextSize = 14,
}, true).MouseButton1Click:Connect(function()
	choosePlatform(false)
end)

label({
	Text = "Mobile: bigger touch controls, no keybind pills.  PC: full layout with keybinds.",
	TextColor3 = C.dim,
	TextSize = 10,
	TextWrapped = true,
	Position = UDim2.new(0, 24, 0, 158),
	Size = UDim2.new(1, -48, 0, 34),
}, platCard)

--============================ FRAME LOOP ==========================--
RunService.RenderStepped:Connect(function(dt)
	if unloaded then return end
	if State.toggles.noclip then
		noclipStep(dt)
	end
	if State.toggles.cframe then
		cframeStep(dt)
	end
	if State.toggles.autojump then
		autoJumpStep()
	end
	-- never fight the Sandevistan camera, which owns the character then
	if State.toggles.frontjump and not Sand.recording and not Sand.playing then
		jumpStep()
	end
	if Sand.recording then
		sandStep(dt)
	end
	fxStep()
end)

--============================ INPUT =============================--
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if unloaded then return end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end

	if listening then
		if listening.ui then
			listening = nil
			State.uiKey = input.KeyCode
			Storage.saveSettings({ autoload = Configs.autoload, uiKey = input.KeyCode.Name })
			notify("Show/hide bound to " .. input.KeyCode.Name, true)
			return
		end
		finishListening(input.KeyCode)
		return
	end

	if gameProcessed then return end
	if UserInputService:GetFocusedTextBox() then return end

	for _, f in ipairs(Features) do
		local key = State.binds[f.id]
		if key and input.KeyCode == key then
			if f.holdKey and not UI.mobile then
				setHoldFeature(f.id, true)
			else
				toggleFeature(f.id)
			end
			return
		end
	end

	if input.KeyCode == State.uiKey and window then
		window.Visible = not window.Visible
	end
end)

-- letting go of a hold feature's key disarms it again
UserInputService.InputEnded:Connect(function(input)
	if unloaded then return end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	if UI.mobile then return end
	for _, f in ipairs(Features) do
		local key = State.binds[f.id]
		if f.holdKey and key and input.KeyCode == key then
			setHoldFeature(f.id, false)
			return
		end
	end
end)

UserInputService.JumpRequest:Connect(function()
	if unloaded then return end
	-- on mobile the jump button stands in for Space while recording
	if UI.mobile and Sand.recording and not Sand.jumpCool then
		Sand.jumpStart = os.clock()
		Sand.jumpCool = true
	end
end)

LocalPlayer.CharacterAdded:Connect(function()
	if unloaded then return end
	task.wait(0.5)
	bindCharacter()
	noclipSaved = {}
	AutoJump.last = 0
	-- a respawn mid-recording or mid-replay would otherwise leave the blur,
	-- tint and trail running on the new character
	if Sand.recording or Sand.playing then
		sandFinish(false)
	else
		Sand.busy = false
	end
	clearJumpBody()
	syncJumpSpeed()
	refreshAll()
end)
