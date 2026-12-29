--!nonstrict
--[[
	Roburbia · Hub propio en español  (v17, independiente, fantasma + salida sin terminar)
	------------------------------------------------------------
	Este script YA NO carga JustiPlay ni depende de él.
	Ventana con la misma forma: barra lateral oscura con pestañas,
	tarjetas a la derecha, botones — ⛶ ✕ y círculo flotante al
	minimizar. Todo en español.

	Qué se revisó de JustiPlay: su loader es legible y detecta el
	juego por PlaceId/GameId, pero el módulo de Roburbia y su router
	de UI vienen ofuscados (.obf.luau), así que sus remotos internos
	no son visibles ni copiables. Por eso las automatizaciones de
	este hub son propias: buscan estaciones y ProximityPrompts del
	juego por nombre/texto, se teletransportan, los activan y se
	mantienen en movimiento (en Roburbia el reloj del turno se
	pausa si te quedas quieto).

	Para hacerlo exacto a nivel de remotos: usa la pestaña
	Diagnóstico dentro de Roburbia, copia el volcado y pásalo para
	ajustar cada trabajo a los remotos reales de tu servidor.
]]

local CONFIG = {
	Accent = Color3.fromRGB(255, 42, 42),
	Background = Color3.fromRGB(17, 17, 21),
	Sidebar = Color3.fromRGB(13, 13, 17),
	Card = Color3.fromRGB(36, 36, 44),
	Panel = Color3.fromRGB(28, 28, 36),
	Text = Color3.fromRGB(245, 245, 248),
	Muted = Color3.fromRGB(165, 168, 180),
	CloseLoadedGuis = false,
	ToggleKey = Enum.KeyCode.RightShift,
	Timeout = 15,
	Stagger = 2,
}

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local env = (getgenv and getgenv()) or _G
if env.__RoburbiaHubGui and env.__RoburbiaHubGui.Destroy then
	pcall(function() env.__RoburbiaHubGui:Destroy() end)
end

local function getGuiParent()
	local ok, hui = pcall(function() return (gethui and gethui()) or nil end)
	if ok and hui then return hui end
	local okCore = pcall(function()
		local probe = Instance.new("Frame")
		probe.Parent = CoreGui
		probe:Destroy()
	end)
	if okCore then return CoreGui end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local GuiParent = getGuiParent()

local function snapshotGuis()
	local set = {}
	for _, parent in ipairs({ GuiParent, LocalPlayer:FindFirstChild("PlayerGui") }) do
		if parent then
			for _, child in ipairs(parent:GetChildren()) do
				if child:IsA("ScreenGui") then set[child] = true end
			end
		end
	end
	return set
end

local guisBeforeLoad = snapshotGuis()
local loadedGuis = {}
local function refreshLoadedGuis()
	loadedGuis = {}
	for _, parent in ipairs({ GuiParent, LocalPlayer:FindFirstChild("PlayerGui") }) do
		if parent then
			for _, child in ipairs(parent:GetChildren()) do
				if child:IsA("ScreenGui") and not guisBeforeLoad[child] then
					table.insert(loadedGuis, child)
				end
			end
		end
	end
	return loadedGuis
end

local connections = {}
local function connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(connections, c)
	return c
end

local function create(className, props, parent)
	local obj = Instance.new(className)
	for k, v in pairs(props) do obj[k] = v end
	obj.Parent = parent
	return obj
end

local function corner(parent, radius)
	return create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(parent, color, transparency)
	return create("UIStroke", {
		Color = color, Thickness = 1, Transparency = transparency or 0.6,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function tween(obj, time, props)
	local t = TweenService:Create(obj, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function clampToScreen(frame)
	local viewport = Camera.ViewportSize
	local size = frame.AbsoluteSize
	local pos = frame.Position
	frame.Position = UDim2.fromOffset(
		math.clamp(pos.X.Offset, 0, math.max(0, viewport.X - size.X)),
		math.clamp(pos.Y.Offset, 0, math.max(0, viewport.Y - size.Y))
	)
end

local function makeDraggable(frame, handle, onClick)
	local dragging, dragStart, frameStart = false, nil, nil
	local moved, startedAt = 0, 0
	connect(handle.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startedAt = true, 0, os.clock()
			dragStart, frameStart = input.Position, frame.Position
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if not dragging then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local delta = input.Position - dragStart
		moved = math.max(moved, delta.Magnitude)
		frame.Position = UDim2.new(
			frameStart.X.Scale, frameStart.X.Offset + delta.X,
			frameStart.Y.Scale, frameStart.Y.Offset + delta.Y)
		clampToScreen(frame)
	end)
	connect(UserInputService.InputEnded, function(input)
		if not dragging then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then return end
		dragging = false
		if onClick and moved < 6 and (os.clock() - startedAt) < 0.45 then onClick() end
	end)
end

local gui = create("ScreenGui", {
	Name = "RoburbiaHubES",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 2147483647,
	ZIndexBehavior = Enum.ZIndexBehavior.Global,
}, nil)
pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
gui.Parent = GuiParent
env.__RoburbiaHubGui = gui
guisBeforeLoad[gui] = true

local viewport = Camera.ViewportSize
local WIN_W = math.clamp(viewport.X * 0.78, 520, 820)
local WIN_H = math.clamp(viewport.Y * 0.84, 360, 540)
local SIDEBAR_W = WIN_W > 640 and 196 or 148

local main = create("Frame", {
	Name = "Main",
	Size = UDim2.fromOffset(WIN_W, WIN_H),
	Position = UDim2.new(0.5, -WIN_W / 2, 0.5, -WIN_H / 2),
	BackgroundColor3 = CONFIG.Background,
	BorderSizePixel = 0,
	ClipsDescendants = true,
}, gui)
corner(main, 16)
stroke(main, Color3.fromRGB(52, 52, 62), 0.35)

local sidebar = create("Frame", {
	Name = "Sidebar",
	Size = UDim2.new(0, SIDEBAR_W, 1, 0),
	BackgroundColor3 = CONFIG.Sidebar,
	BorderSizePixel = 0,
}, main)

create("TextLabel", {
	Size = UDim2.new(1, -20, 0, 30),
	Position = UDim2.fromOffset(18, 14),
	BackgroundTransparency = 1,
	RichText = true,
	Text = '<font color="#FFFFFF"><b>ROBUR</b></font><font color="#FF2A2A"><b>BIA</b></font>',
	Font = Enum.Font.GothamBlack,
	TextSize = 19,
	TextXAlignment = Enum.TextXAlignment.Left,
}, sidebar)
create("TextLabel", {
	Size = UDim2.new(1, -20, 0, 18),
	Position = UDim2.fromOffset(18, 42),
	BackgroundTransparency = 1,
	Text = "tu hub en español · v17",
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = CONFIG.Muted,
	TextXAlignment = Enum.TextXAlignment.Left,
}, sidebar)

local tabList = create("ScrollingFrame", {
	Size = UDim2.new(1, -14, 1, -78),
	Position = UDim2.fromOffset(7, 70),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = CONFIG.Accent,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, sidebar)
create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, tabList)

local content = create("Frame", {
	Name = "Content",
	Size = UDim2.new(1, -SIDEBAR_W, 1, 0),
	Position = UDim2.fromOffset(SIDEBAR_W, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, main)

local function windowButton(text, offsetX, hoverColor)
	local btn = create("TextButton", {
		Size = UDim2.fromOffset(36, 32),
		Position = UDim2.new(1, offsetX, 0, 10),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = text,
		TextColor3 = CONFIG.Text,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		AutoButtonColor = false,
	}, main)
	corner(btn, 8)
	connect(btn.MouseEnter, function()
		btn.BackgroundTransparency = 0
		tween(btn, 0.15, { BackgroundColor3 = hoverColor })
	end)
	connect(btn.MouseLeave, function() btn.BackgroundTransparency = 1 end)
	return btn
end
local minimizeBtn = windowButton("—", -126, Color3.fromRGB(55, 55, 70))
local maximizeBtn = windowButton("⛶", -86, Color3.fromRGB(55, 55, 70))
local closeBtn = windowButton("✕", -46, Color3.fromRGB(200, 50, 60))

local dragBar = create("Frame", {
	Size = UDim2.new(1, -140, 0, 52),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, main)
makeDraggable(main, dragBar)
makeDraggable(main, sidebar)

local pages, tabButtons, pageOrder = {}, {}, {}
local function nextOrder(page)
	pageOrder[page] = (pageOrder[page] or 0) + 1
	return pageOrder[page]
end
local function selectPage(name)
	for pageName, page in pairs(pages) do page.Visible = pageName == name end
	for tabName, btn in pairs(tabButtons) do
		local active = tabName == name
		btn.BackgroundColor3 = active and CONFIG.Card or CONFIG.Sidebar
		btn.TextColor3 = active and CONFIG.Text or CONFIG.Muted
	end
end

local tabCount = 0
local function createPage(name, icon)
	tabCount += 1
	local btn = create("TextButton", {
		LayoutOrder = tabCount,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = CONFIG.Sidebar,
		BorderSizePixel = 0,
		Text = "  " .. icon .. "   " .. name,
		TextColor3 = CONFIG.Muted,
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutoButtonColor = false,
	}, tabList)
	corner(btn, 9)
	tabButtons[name] = btn
	connect(btn.MouseButton1Click, function() selectPage(name) end)
	local page = create("ScrollingFrame", {
		Name = "Page_" .. name,
		Size = UDim2.new(1, -24, 1, -66),
		Position = UDim2.fromOffset(12, 54),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = CONFIG.Accent,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, content)
	create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, page)
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 10),
	}, page)
	pages[name] = page
	pageOrder[page] = 0
	return page
end

local function addSeparator()
	tabCount += 1
	create("TextLabel", {
		LayoutOrder = tabCount,
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		Text = "  NUEVO · EXTRAS",
		TextColor3 = CONFIG.Accent,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, tabList)
end

local function addCard(page, title, body)
	local card = create("Frame", {
		LayoutOrder = nextOrder(page),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = CONFIG.Card,
		BorderSizePixel = 0,
	}, page)
	corner(card, 12)
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, card)
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16),
		PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12),
	}, card)
	if title then
		create("TextLabel", {
			LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			Text = title, TextColor3 = CONFIG.Text, Font = Enum.Font.GothamBold,
			TextSize = 16, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		}, card)
	end
	if body then
		create("TextLabel", {
			LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			Text = body, TextColor3 = CONFIG.Muted, Font = Enum.Font.Gotham,
			TextSize = 13, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		}, card)
	end
	return card
end

local toggleSetters = {}
local S = {
	AutoDelivery = false, AutoFish = false, AutoCook = false,
	AutoFlorist = false, AutoToymaker = false, AutoMarket = false, GhostMarket = false,
	AutoPaint = false, AutoSell = false, AutoNanny = false,
	AntiFaint = false, AutoRecover = false, KeepMoving = true,
	NannyBudget = 500,
	AutoTrash = false, AutoVacuum = false, AutoLaundry = false,
	AutoGym = false, AutoPizza = false, Spy = false, SpyJobsOnly = false, SpyStrong = false,
	WalkSpeed = false, Speed = 32,
	Jump = false, JumpPower = 80,
	Fly = false, FlySpeed = 50,
	Noclip = false, InfJump = false, AntiAFK = false,
	Fullbright = false, Zoom = false, ESP = false,
	InstantPrompt = false, FpsBoost = false,
	AutoClaim = false, AutoBills = false, AutoGarden = false,
	AutoSnow = false, AutoNeeds = false, AutoServe = false,
}
local setStatusRef = function() end

local function addToggle(page, key, label, description, callback)
	local card = create("Frame", {
		LayoutOrder = nextOrder(page),
		Size = UDim2.new(1, 0, 0, description and 64 or 48),
		BackgroundColor3 = CONFIG.Card, BorderSizePixel = 0,
	}, page)
	corner(card, 12)
	create("TextLabel", {
		Size = UDim2.new(1, -92, 0, 24),
		Position = UDim2.fromOffset(16, description and 9 or 12),
		BackgroundTransparency = 1, Text = label, TextColor3 = CONFIG.Text,
		Font = Enum.Font.GothamBold, TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, card)
	if description then
		create("TextLabel", {
			Size = UDim2.new(1, -92, 0, 28),
			Position = UDim2.fromOffset(16, 31),
			BackgroundTransparency = 1, Text = description, TextColor3 = CONFIG.Muted,
			Font = Enum.Font.Gotham, TextSize = 12, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		}, card)
	end
	local pill = create("TextButton", {
		Size = UDim2.fromOffset(56, 28),
		Position = UDim2.new(1, -72, 0.5, -14),
		BackgroundColor3 = Color3.fromRGB(62, 62, 76), BorderSizePixel = 0,
		Text = "OFF", TextColor3 = CONFIG.Text, Font = Enum.Font.GothamBold,
		TextSize = 12, AutoButtonColor = false,
	}, card)
	corner(pill, 14)
	local function set(value, silent)
		S[key] = value and true or false
		pill.Text = S[key] and "ON" or "OFF"
		pill.BackgroundColor3 = S[key] and CONFIG.Accent or Color3.fromRGB(62, 62, 76)
		if callback then
			local ok, err = pcall(callback, S[key])
			if not ok and not silent then
				setStatusRef(label .. ": " .. tostring(err), Color3.fromRGB(255, 120, 120))
			end
		end
	end
	toggleSetters[key] = set
	connect(pill.MouseButton1Click, function() set(not S[key]) end)
	if S[key] then set(true, true) end
	return set
end

local function addButton(page, label, callback)
	local btn = create("TextButton", {
		LayoutOrder = nextOrder(page),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = CONFIG.Card, BorderSizePixel = 0,
		Text = label, TextColor3 = CONFIG.Text, Font = Enum.Font.Gotham,
		TextSize = 14, AutoButtonColor = false,
	}, page)
	corner(btn, 12)
	stroke(btn, CONFIG.Accent, 0.7)
	connect(btn.MouseButton1Click, function()
		local ok, err = pcall(callback)
		if not ok then setStatusRef(label .. ": " .. tostring(err), Color3.fromRGB(255, 120, 120)) end
	end)
	return btn
end

local function addSlider(page, key, label, min, max, step, callback)
	local card = create("Frame", {
		LayoutOrder = nextOrder(page),
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = CONFIG.Card, BorderSizePixel = 0,
	}, page)
	corner(card, 12)
	create("TextLabel", {
		Size = UDim2.new(1, -170, 1, 0), Position = UDim2.fromOffset(16, 0),
		BackgroundTransparency = 1, Text = label, TextColor3 = CONFIG.Text,
		Font = Enum.Font.Gotham, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
	}, card)
	local valueLabel = create("TextLabel", {
		Size = UDim2.fromOffset(52, 48), Position = UDim2.new(1, -162, 0, 0),
		BackgroundTransparency = 1, Text = tostring(S[key]),
		TextColor3 = CONFIG.Accent, Font = Enum.Font.GothamBold, TextSize = 14,
	}, card)
	local function smallBtn(text, x)
		local b = create("TextButton", {
			Size = UDim2.fromOffset(40, 30),
			Position = UDim2.new(1, x, 0.5, -15),
			BackgroundColor3 = Color3.fromRGB(62, 62, 76), BorderSizePixel = 0,
			Text = text, TextColor3 = CONFIG.Text, Font = Enum.Font.GothamBold,
			TextSize = 17, AutoButtonColor = false,
		}, card)
		corner(b, 9)
		return b
	end
	local function apply(delta)
		S[key] = math.clamp(S[key] + delta, min, max)
		valueLabel.Text = tostring(S[key])
		if callback then pcall(callback, S[key]) end
	end
	connect(smallBtn("−", -102).MouseButton1Click, function() apply(-step) end)
	connect(smallBtn("+", -54).MouseButton1Click, function() apply(step) end)
	toggleSetters[key] = function(value)
		S[key] = math.clamp(tonumber(value) or S[key], min, max)
		valueLabel.Text = tostring(S[key])
		if callback then pcall(callback, S[key]) end
	end
end

local circle = create("TextButton", {
	Name = "FloatingCircle",
	Size = UDim2.fromOffset(50, 50),
	Position = UDim2.new(1, -66, 0.62, 0),
	BackgroundColor3 = Color3.fromRGB(17, 17, 21),
	BorderSizePixel = 0, RichText = true,
	Text = '<font color="#FFFFFF"><b>R</b></font>',
	TextColor3 = CONFIG.Text, Font = Enum.Font.GothamBlack, TextSize = 24,
	AutoButtonColor = false, Visible = false,
}, gui)
corner(circle, 25)
stroke(circle, CONFIG.Accent, 0.15)

local minimized = false
local cleanupExtras = function() end

local function minimize()
	if minimized then return end
	minimized = true
	main.Visible = false
	circle.Visible = true
	clampToScreen(circle)
end
local function restore()
	if not minimized then return end
	minimized = false
	circle.Visible = false
	main.Visible = true
	clampToScreen(main)
end
local function closeAll()
	pcall(cleanupExtras)
	if CONFIG.CloseLoadedGuis then
		refreshLoadedGuis()
		for _, loaded in ipairs(loadedGuis) do
			if loaded ~= gui then pcall(function() loaded:Destroy() end) end
		end
	end
	for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
	if env.__RoburbiaHubGui == gui then env.__RoburbiaHubGui = nil end
	gui:Destroy()
end

connect(closeBtn.MouseButton1Click, closeAll)
connect(minimizeBtn.MouseButton1Click, minimize)
makeDraggable(circle, circle, restore)

local maximized, savedSize, savedPos = false, nil, nil
connect(maximizeBtn.MouseButton1Click, function()
	local vp = Camera.ViewportSize
	if not maximized then
		savedSize, savedPos = main.Size, main.Position
		main.Size = UDim2.fromOffset(vp.X * 0.96, vp.Y * 0.92)
		main.Position = UDim2.fromOffset(vp.X * 0.02, vp.Y * 0.04)
		maximized = true
	else
		main.Size, main.Position = savedSize, savedPos
		maximized = false
		clampToScreen(main)
	end
end)

connect(UserInputService.InputBegan, function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == CONFIG.ToggleKey then
		if minimized then restore() else minimize() end
	end
end)
connect(Camera:GetPropertyChangedSignal("ViewportSize"), function()
	clampToScreen(main)
	clampToScreen(circle)
end)

--// Páginas: trabajos de Roburbia (en español) + extras nuevos -------------
local pageInfo = createPage("Información", "ⓘ")
local pageDelivery = createPage("Entregas", "▣")
local pageFishing = createPage("Pesca", "≋")
local pageDiner = createPage("Cocinero", "Ψ")
local pageFlorist = createPage("Florista", "✿")
local pageToymaker = createPage("Juguetes", "▦")
local pageMarket = createPage("Mercado", "🛒")
local pagePainting = createPage("Pintura", "🎨")
local pageNanny = createPage("Niños y niñera", "🧸")
local pageSettings = createPage("Ajustes", "⚙")
addSeparator()
local pageMove = createPage("Movimiento", "➤")
local pageVisuals = createPage("Visuales", "◉")
local pageTravel = createPage("Viaje", "◎")
local pageAuto = createPage("Auto extra", "✦")
local pageHome = createPage("Casa y más", "⌂")
local pageSession = createPage("Sesión", "☰")
local pageDiag = createPage("Diagnóstico", "⌕")
local pageSpy = createPage("Espía de remotos", "◎")

-- Información / cargador
addCard(pageInfo, "Roburbia, tu hub en español",
	"Este script es propio y ya no depende de JustiPlay. Trae las mismas categorías de trabajo, "
	.. "en español, más las opciones nuevas que le faltaban. Arrastra desde arriba, minimiza con — "
	.. "para dejar solo el círculo flotante, y cierra todo con ✕.")
local statusCard = addCard(pageInfo, "Estado", "Listo. Activa un trabajo en su pestaña o un extra abajo.")
local statusLabel = statusCard:FindFirstChildOfClass("TextLabel")
-- El segundo label de la tarjeta es el cuerpo/estado
for _, obj in ipairs(statusCard:GetChildren()) do
	if obj:IsA("TextLabel") and obj.LayoutOrder == 2 then statusLabel = obj end
end
local function setStatus(text, color)
	if statusLabel then
		statusLabel.Text = text
		if color then statusLabel.TextColor3 = color end
	end
end
setStatusRef = setStatus

local barBack = create("Frame", {
	LayoutOrder = nextOrder(pageInfo),
	Size = UDim2.new(1, 0, 0, 8),
	BackgroundColor3 = CONFIG.Card, BorderSizePixel = 0,
}, pageInfo)
corner(barBack, 4)
local barFill = create("Frame", {
	Size = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = CONFIG.Accent, BorderSizePixel = 0,
}, barBack)
corner(barFill, 4)
local function setProgress(fraction)
	tween(barFill, 0.25, { Size = UDim2.new(math.clamp(fraction, 0, 1), 0, 1, 0) })
end

local loadBtn = create("TextButton", {
	LayoutOrder = nextOrder(pageInfo),
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundColor3 = CONFIG.Accent, BorderSizePixel = 0,
	Text = "Detener todas las automatizaciones", TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold, TextSize = 16, AutoButtonColor = false,
}, pageInfo)
corner(loadBtn, 12)

addCard(pageInfo, "Trabajos incluidos",
	"Entregas, pesca, cocina, florista, juguetes, mercado, pintura, venta, "
	.. "antidesmayo, recuperación y niñera, cada uno en su pestaña y en español.")
addCard(pageInfo, "Extras que agregamos",
	"Movimiento (velocidad, vuelo, noclip), visuales y ESP, teleports y server hop, "
	.. "reclamos/cuentas/jardín/nieve/necesidades por prompts, telemetría, "
	.. "configuración guardada, diagnóstico y detener todo. Está en las pestañas de abajo, en NUEVO · EXTRAS.")

local function getChar() return LocalPlayer.Character end
local function getRoot()
	local c = getChar()
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- Trabajos propios: motor por estaciones/prompts (ver AUTO_KEYWORDS)
local function findStation(names)
	local best, bestDist = nil, math.huge
	local root = getRoot()
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") then
			local name = string.lower(obj.Name)
			local full = string.lower(obj:GetFullName())
			for _, wanted in ipairs(names) do
				if string.find(name, wanted, 1, true) or string.find(full, wanted, 1, true) then
					local dist = root and (root.Position - obj.Position).Magnitude or 0
					if dist < bestDist then best, bestDist = obj, dist end
					break
				end
			end
		end
	end
	return best
end

local function goToStation(names, label)
	local root = getRoot()
	local station = findStation(names)
	if root and station then
		root.CFrame = CFrame.lookAt(station.Position + Vector3.new(0, 3, 6), station.Position)
		setStatus("Teleport a la zona de " .. label .. ".")
	else
		setStatus("No encontré una zona con ese nombre en este servidor. "
			.. "Usa Diagnóstico para ver los nombres reales.", Color3.fromRGB(255, 200, 120))
	end
end

local function jobPage(page, title, body, toggleKey, toggleLabel, toggleDesc, stationNames)
	addCard(page, title, body)
	addToggle(page, toggleKey, toggleLabel, toggleDesc)
	addButton(page, "Ir a la zona de trabajo", function()
		goToStation(stationNames, title)
	end)
	addToggle(page, "KeepMoving_" .. toggleKey, "Mantenerme en movimiento",
		"En Roburbia el reloj del turno se pausa si te quedas quieto.", function(on)
			S.KeepMoving = on
		end)
	-- El toggle de arriba comparte el mismo estado global
	S["KeepMoving_" .. toggleKey] = S.KeepMoving
	if toggleSetters["KeepMoving_" .. toggleKey] then
		toggleSetters["KeepMoving_" .. toggleKey](S.KeepMoving, true)
	end
end

jobPage(pageDelivery, "Entregas",
	"Reparto de paquetes: busca paquetes y destinos de entrega, se teletransporta y activa el prompt.",
	"AutoDelivery", "Entrega automática", "Paquetes, reparto y destinos.",
	{ "deliveredparcels", "deliveryfx", "delivery", "parcel" })
jobPage(pageFishing, "Pesca",
	"Pesca en el muelle o la orilla: busca prompts de pesca y los activa en bucle.",
	"AutoFish", "Pesca automática", "Lanzar, esperar y recoger.",
	{ "fishingspots", "fishing", "fish", "pesca" })
jobPage(pageDiner, "Cocinero del restaurante",
	"Cocina del restaurante: busca pedidos y estaciones de cocina y los activa.",
	"AutoCook", "Cocina automática", "Pedidos y estaciones de cocina.",
	{ "dinerjob", "dinerguests", "diner", "cook" })
jobPage(pageFlorist, "Florista",
	"Floristería: busca flores, ramos y pedidos del tablero y los completa.",
	"AutoFlorist", "Florista automático", "Flores, ramos y pedidos.",
	{ "floristjob", "glasshouse", "florist", "flower" })
jobPage(pageToymaker, "Fabricante de juguetes",
	"Taller de juguetes: busca producción, envoltura y entrega de juguetes.",
	"AutoToymaker", "Juguetes automáticos", "Producir, envolver y entregar.",
	{ "toyworkshopjob", "toyworkshop", "toy", "juguete" })
addCard(pageMarket, "Mercado",
	"Trabajo en la tienda: atender, devolver carritos y limpiar derrames.")
addToggle(pageMarket, "AutoMarket", "Mercado automático (real)",
	"Limpia manchas con el remoto real MarketJob: Tool Mop + Scrub por mancha. Inicia tu turno primero.")
addToggle(pageMarket, "AutoSell", "Venta automática", "Vender lo que lleves en la canasta o inventario.")
addButton(pageMarket, "Ir a la zona de trabajo", function()
	goToStation({ "marketjob", "marketshop", "market", "mercado" }, "Mercado")
end)
-- Relojes de turno exactos (del diagnóstico de Dany, 2026-12-28)
local function startShift(folderName, label)
	local root = getRoot()
	local folder = workspace:FindFirstChild(folderName)
	local prompt = folder and folder:FindFirstChild("TimeClockPrompt")
	prompt = prompt and prompt:FindFirstChildOfClass("ProximityPrompt")
	if not root or not prompt or not prompt.Parent:IsA("BasePart") then
		setStatus("No encontré el reloj de turno de " .. label .. " en este servidor.",
			Color3.fromRGB(255, 200, 120))
		return
	end
	local pos = prompt.Parent.Position
	root.CFrame = CFrame.lookAt(pos + Vector3.new(0, 3, 6), pos)
	task.wait(0.4)
	if type(fireproximityprompt) == "function" then
		pcall(fireproximityprompt, prompt)
	else
		pcall(function()
			prompt:InputHoldBegin()
			task.wait((prompt.HoldDuration or 0) + 0.15)
			prompt:InputHoldEnd()
		end)
	end
	setStatus("Turno iniciado en " .. label .. ". Activa su automático en esta pestaña.",
		Color3.fromRGB(130, 255, 170))
end
addButton(pageDiner, "Iniciar turno (Main Street Diner)", function()
	startShift("DinerJob", "el restaurante")
end)
addButton(pageMarket, "Iniciar turno (Main Street Market)", function()
	startShift("MarketJob", "el mercado")
end)
addButton(pageFlorist, "Iniciar turno (The Glasshouse)", function()
	startShift("FloristJob", "la floristería")
end)

jobPage(pagePainting, "Pintura",
	"Trabajos de pintar: busca lienzos y encargos de pintura y los activa.",
	"AutoPaint", "Pintura automática", "Lienzos y encargos de pintura.",
	{ "paint", "pintura", "canvas", "lienzo" })

addCard(pageNanny, "Niños y niñera",
	"Contrata, extiende o despide a tu niñera buscando su prompt en el mundo. "
	.. "Si el juego lo maneja solo por menú, usa Diagnóstico para capturar el remoto exacto.")
addToggle(pageNanny, "AutoNanny", "Cuidar niños automáticamente",
	"Busca prompts de cuidado, comida y descanso de los niños.")
addButton(pageNanny, "Contratar niñera ahora", function()
	goToStation({ "nannies", "nannycars", "nanny", "daycarestaff" }, "Niñera")
end)
addButton(pageNanny, "Extender niñera (+10 min)", function()
	goToStation({ "nannies", "nannycars", "nanny", "daycarestaff" }, "Niñera")
end)
addButton(pageNanny, "Despedir niñera", function()
	goToStation({ "nannies", "nannycars", "nanny", "daycarestaff" }, "Niñera")
end)

addCard(pageSettings, "Ajustes y presupuesto",
	"Protección de tu personaje y límite de gasto para la niñera.")
addToggle(pageSettings, "AntiFaint", "Antidesmayo",
	"Si tu salud baja mucho, se sienta a recuperar y avisa en Estado.")
addToggle(pageSettings, "AutoRecover", "Recuperación automática",
	"Usa comida de tu mochila y se sienta cuando tu salud está baja.")
addSlider(pageSettings, "NannyBudget", "Presupuesto niñera (monedas)", 0, 5000, 100)

--// Extras: movimiento -------------------------------------------------------
local function applySpeed()
	local hum = getHum()
	if hum then hum.WalkSpeed = S.WalkSpeed and S.Speed or 16 end
end
local function applyJump()
	local hum = getHum()
	if hum then
		hum.UseJumpPower = true
		hum.JumpPower = S.Jump and S.JumpPower or 50
	end
end

addToggle(pageMove, "WalkSpeed", "Velocidad al caminar", nil, applySpeed)
addSlider(pageMove, "Speed", "Velocidad", 16, 100, 4, applySpeed)
addToggle(pageMove, "Jump", "Salto potenciado", nil, applyJump)
addSlider(pageMove, "JumpPower", "Fuerza de salto", 50, 200, 10, applyJump)

local flyVel, flyGyro, flyConn
local function stopFly()
	if flyConn then flyConn:Disconnect() flyConn = nil end
	if flyVel then flyVel:Destroy() flyVel = nil end
	if flyGyro then flyGyro:Destroy() flyGyro = nil end
	local hum = getHum()
	if hum then hum.PlatformStand = false end
end
addToggle(pageMove, "Fly", "Volar", "WASD para moverte, Espacio sube y Ctrl baja.", function(on)
	stopFly()
	if not on then return end
	local root, hum = getRoot(), getHum()
	if not root or not hum then return end
	hum.PlatformStand = true
	flyVel = create("BodyVelocity", { MaxForce = Vector3.new(1e5, 1e5, 1e5), Velocity = Vector3.zero }, root)
	flyGyro = create("BodyGyro", { MaxTorque = Vector3.new(1e5, 1e5, 1e5), P = 10000 }, root)
	flyConn = RunService.RenderStepped:Connect(function()
		local r = getRoot()
		if not r or not flyVel then return end
		local cam = Camera.CFrame
		local move = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += cam.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= cam.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= cam.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += cam.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.yAxis end
		flyVel.Velocity = (move.Magnitude > 0 and move.Unit or Vector3.zero) * S.FlySpeed
		flyGyro.CFrame = cam
	end)
	table.insert(connections, flyConn)
end)
addSlider(pageMove, "FlySpeed", "Velocidad de vuelo", 20, 120, 10)

local noclipConn
addToggle(pageMove, "Noclip", "Atravesar paredes", "Noclip: pasas a través de objetos y paredes.", function(on)
	if noclipConn then noclipConn:Disconnect() noclipConn = nil end
	if not on then return end
	noclipConn = RunService.Stepped:Connect(function()
		local c = getChar()
		if c then
			for _, part in ipairs(c:GetDescendants()) do
				if part:IsA("BasePart") then part.CanCollide = false end
			end
		end
	end)
	table.insert(connections, noclipConn)
end)

addToggle(pageMove, "InfJump", "Salto infinito", nil)
connect(UserInputService.JumpRequest, function()
	if S.InfJump then
		local hum = getHum()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)

local antiAfkConn
addToggle(pageMove, "AntiAFK", "Anti-AFK", "Evita que Roblox te saque por inactividad.", function(on)
	if antiAfkConn then antiAfkConn:Disconnect() antiAfkConn = nil end
	if on then
		pcall(function()
			antiAfkConn = LocalPlayer.Idled:Connect(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new())
			end)
			table.insert(connections, antiAfkConn)
		end)
	end
end)

connect(LocalPlayer.CharacterAdded, function()
	task.wait(0.5)
	applySpeed()
	applyJump()
	if S.Fly and toggleSetters.Fly then toggleSetters.Fly(true, true) end
end)

--// Extras: visuales ---------------------------------------------------------
local savedLighting = nil
addToggle(pageVisuals, "Fullbright", "Sin oscuridad ni niebla", "Fullbright para ver todo claro, también de noche.", function(on)
	if on then
		savedLighting = {
			Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
			FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows,
			Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
		}
		Lighting.Brightness = 2
		Lighting.ClockTime = 14
		Lighting.FogEnd = 100000
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(180, 180, 180)
		Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
	elseif savedLighting then
		for k, v in pairs(savedLighting) do Lighting[k] = v end
		savedLighting = nil
	end
end)

local savedZoom = nil
addToggle(pageVisuals, "Zoom", "Zoom de cámara extendido", nil, function(on)
	if on then
		savedZoom = LocalPlayer.CameraMaxZoomDistance
		LocalPlayer.CameraMaxZoomDistance = 1000
	elseif savedZoom then
		LocalPlayer.CameraMaxZoomDistance = savedZoom
	end
end)

local espObjects = {}
local function clearEsp()
	for obj in pairs(espObjects) do pcall(function() obj:Destroy() end) end
	table.clear(espObjects)
end
addToggle(pageVisuals, "ESP", "Ver jugadores a través de paredes",
	"ESP con nombre y distancia de cada jugador.", function(on)
	clearEsp()
	if not on then return end
	task.spawn(function()
		while S.ESP and gui.Parent do
			local root = getRoot()
			for _, player in ipairs(Players:GetPlayers()) do
				if player ~= LocalPlayer and player.Character then
					local head = player.Character:FindFirstChild("Head")
					local proot = player.Character:FindFirstChild("HumanoidRootPart")
					if head and proot and not player.Character:FindFirstChild("RoburbiaESP") then
						local hl = create("Highlight", {
							Name = "RoburbiaESP", FillColor = CONFIG.Accent,
							FillTransparency = 0.65, OutlineColor = Color3.new(1, 1, 1),
							DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
						}, player.Character)
						espObjects[hl] = true
						local bill = create("BillboardGui", {
							Name = "RoburbiaESPLabel", Size = UDim2.fromOffset(160, 36),
							StudsOffset = Vector3.new(0, 2.6, 0), AlwaysOnTop = true,
						}, head)
						espObjects[bill] = true
						create("TextLabel", {
							Name = "Label", Size = UDim2.new(1, 0, 1, 0),
							BackgroundTransparency = 1, Text = player.DisplayName,
							TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.4,
							Font = Enum.Font.GothamBold, TextSize = 13,
						}, bill)
					end
					if root and proot and head then
						local bill = head:FindFirstChild("RoburbiaESPLabel")
						local label = bill and bill:FindFirstChild("Label")
						if label then
							label.Text = string.format("%s · %dm", player.DisplayName,
								math.floor((root.Position - proot.Position).Magnitude))
						end
					end
				end
			end
			task.wait(0.5)
		end
		clearEsp()
	end)
end)

local promptOriginals, promptConn = {}, nil
local function applyInstantPrompt(prompt)
	if promptOriginals[prompt] == nil then promptOriginals[prompt] = prompt.HoldDuration end
	prompt.HoldDuration = 0
end
addToggle(pageVisuals, "InstantPrompt", "Interacción instantánea",
	"Los prompts de mantener presionado se activan al instante.", function(on)
	if promptConn then promptConn:Disconnect() promptConn = nil end
	if on then
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("ProximityPrompt") then applyInstantPrompt(obj) end
		end
		promptConn = workspace.DescendantAdded:Connect(function(obj)
			if obj:IsA("ProximityPrompt") then applyInstantPrompt(obj) end
		end)
		table.insert(connections, promptConn)
	else
		for prompt, hold in pairs(promptOriginals) do
			if prompt.Parent then prompt.HoldDuration = hold end
		end
		table.clear(promptOriginals)
	end
end)

local savedQuality = nil
addToggle(pageVisuals, "FpsBoost", "Modo FPS", "Menos sombras y calidad para que corra más fluido.", function(on)
	local settings = UserSettings():GetService("UserGameSettings")
	if on then
		savedQuality = settings.SavedQualityLevel
		pcall(function() settings.SavedQualityLevel = Enum.SavedQualityLevel.QualityLevel1 end)
		Lighting.GlobalShadows = false
	else
		if savedQuality then pcall(function() settings.SavedQualityLevel = savedQuality end) end
		Lighting.GlobalShadows = true
	end
end)

--// Extras: viaje ------------------------------------------------------------
local savedCFrame = nil
addButton(pageTravel, "Guardar mi posición", function()
	local root = getRoot()
	if root then
		savedCFrame = root.CFrame
		setStatus("Posición guardada.", Color3.fromRGB(130, 255, 170))
	end
end)
addButton(pageTravel, "Teleport a mi posición guardada", function()
	local root = getRoot()
	if root and savedCFrame then root.CFrame = savedCFrame end
end)
addButton(pageTravel, "Viaje suave a mi posición", function()
	local root = getRoot()
	if root and savedCFrame then
		local dist = (root.Position - savedCFrame.Position).Magnitude
		tween(root, math.clamp(dist / 50, 0.5, 12), { CFrame = savedCFrame })
	end
end)
addButton(pageTravel, "Teleport al spawn", function()
	local root = getRoot()
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation", true)
	if root and spawn then root.CFrame = spawn.CFrame + Vector3.new(0, 4, 0) end
end)
local playerIndex = 0
addButton(pageTravel, "Teleport al siguiente jugador", function()
	local others = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
			table.insert(others, p)
		end
	end
	if #others == 0 then return end
	playerIndex = playerIndex % #others + 1
	local target = others[playerIndex]
	local root = getRoot()
	if root then
		root.CFrame = target.Character.HumanoidRootPart.CFrame * CFrame.new(0, 0, 4)
		setStatus("Teleport a " .. target.DisplayName)
	end
end)
addButton(pageTravel, "Reiniciar personaje (volver a casa)", function()
	local hum = getHum()
	if hum then hum.Health = 0 end
end)
addButton(pageTravel, "Rejoin (mismo servidor)", function()
	TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
end)
addButton(pageTravel, "Server hop (otro servidor)", function()
	TeleportService:Teleport(game.PlaceId, LocalPlayer)
end)

--// Extras: auto por prompts -------------------------------------------------
addCard(pageAuto, "Auto extra · experimental",
	"Busca prompts por palabras clave y los activa. Si el juego usa otros textos, "
	.. "puede que alguno no dispare y haya que ajustar las palabras.")
addToggle(pageAuto, "AutoClaim", "Auto reclamar", "Diario, regalos, recompensas y pase.")
addToggle(pageAuto, "AutoBills", "Auto pagar cuentas", "Paga las cuentas de la casa cuando aparezcan.")
addToggle(pageAuto, "AutoGarden", "Auto jardín", "Cosechar, regar, plantar y preparar la tierra.")
addToggle(pageAuto, "AutoSnow", "Auto palear nieve", "Palear montones de nieve de invierno.")
addToggle(pageAuto, "AutoNeeds", "Auto necesidades", "Comer, dormir, ducha y baño cuando se pueda.")
addToggle(pageAuto, "AutoServe", "Auto servir pedidos", "Servir pedidos y entregar en el restaurante.")

local AUTO_KEYWORDS = {
	AutoDelivery = { "deliver", "delivery", "parcel", "package", "entregar", "paquete", "reparto" },
	AutoFish = { "fish", "fishing", "cast", "reel", "pescar", "pesca" },
	AutoCook = { "cook", "flip", "stove", "oven", "cocinar", "cocina" },
	AutoFlorist = { "flower", "bouquet", "florist", "flor", "ramo" },
	AutoToymaker = { "toy", "wrap", "workshop", "juguete", "envolver" },
	AutoPaint = { "paint", "canvas", "pintar", "lienzo" },
	AutoSell = { "sell", "vender", "venta" },
	AutoNanny = { "nanny", "baby", "toddler", "niñera", "bebe", "niño" },
	AutoTrash = { "trash", "garbage", "basura", "tirar" },
	AutoVacuum = { "vacuum", "mop", "aspirar", "trapear" },
	AutoLaundry = { "laundry", "wash", "iron", "lavar", "planchar" },
	AutoGym = { "gym", "workout", "exercise", "gimnasio", "ejercicio" },
	AutoPizza = { "pizza", "bakery", "bread", "panaderia", "pan" },
	AutoClaim = { "claim", "daily", "gift", "reward", "bonus", "reclamar", "regalo" },
	AutoBills = { "bill", "pay", "cuenta", "pagar" },
	AutoGarden = { "harvest", "water", "plant", "till", "cosechar", "regar", "plantar" },
	AutoSnow = { "shovel", "snow", "nieve", "palear" },
	AutoNeeds = { "eat", "sleep", "shower", "bath", "toilet", "comer", "dormir", "ducha" },
	AutoServe = { "serve", "deliver order", "tip", "servir", "entregar pedido" },
}
local promptCooldown = {}
task.spawn(function()
	while gui.Parent do
		task.wait(1.4)
		local active = {}
		for key, words in pairs(AUTO_KEYWORDS) do
			if S[key] then table.insert(active, words) end
		end
		if #active == 0 then continue end
		local root = getRoot()
		if not root then continue end
		-- El reloj del turno se pausa quieto: muévete un poco entre acciones
		if S.KeepMoving then
			local hum = getHum()
			if hum then
				local tNow = os.clock()
				hum:Move(Vector3.new(math.sin(tNow * 2), 0, math.cos(tNow * 2)), false)
			end
		end
		local best, bestDist = nil, math.huge
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("ProximityPrompt") and obj.Enabled and obj.Parent and obj.Parent:IsA("BasePart") then
				if (promptCooldown[obj] or 0) > os.clock() then continue end
				local text = string.lower((obj.ActionText or "") .. " " .. (obj.ObjectText or "") .. " " .. obj.Name)
				local matches = false
				for _, words in ipairs(active) do
					for _, word in ipairs(words) do
						if string.find(text, word, 1, true) then matches = true break end
					end
					if matches then break end
				end
				if matches then
					local dist = (root.Position - obj.Parent.Position).Magnitude
					if dist < bestDist and dist < 400 then best, bestDist = obj, dist end
				end
			end
		end
		if best then
			promptCooldown[best] = os.clock() + 6
			local target = best.Parent.Position
			if bestDist > 9 then
				root.CFrame = CFrame.lookAt(target + Vector3.new(0, 3, 5), target)
				task.wait(0.35)
			end
			if type(fireproximityprompt) == "function" then
				pcall(fireproximityprompt, best)
			else
				pcall(function()
					best:InputHoldBegin()
					task.wait((best.HoldDuration or 0) + 0.15)
					best:InputHoldEnd()
				end)
			end
		end
	end
end)


--// Mercado real (capturado con el espía, 2026-12-28) -----------------------
-- El funcional usa: MarketJob.Remote:FireServer("Tool","Carry",tiempo,nil),
-- ("Tool","Mop",tiempo,CFrame), ("Tool","Fetch",tiempo,nil), ("Release")
-- y ("Scrub", idMancha, mascara) repetido. Aquí va lo mismo, propio.
local function marketRemote()
	local folder = rs:FindFirstChild("MarketJob")
	return folder and folder:FindFirstChild("Remote")
end
local function marketTime()
	local ok, now = pcall(function() return workspace:GetServerTimeNow() end)
	return ok and now or os.time()
end
local function findMarketSpills()
	local spills = {}
	for _, obj in ipairs(workspace:GetDescendants()) do
		local id = obj:GetAttribute("Id") or obj:GetAttribute("StainId")
			or obj:GetAttribute("SpillId") or obj:GetAttribute("Index")
		local lname = string.lower(obj.Name)
		if type(id) == "number"
			or string.find(lname, "spill", 1, true)
			or string.find(lname, "stain", 1, true) then
			local part = obj:IsA("BasePart") and obj
				or obj:FindFirstChildWhichIsA("BasePart", true)
			if part then
				table.insert(spills, {
					id = type(id) == "number" and id or tonumber(string.match(obj.Name, "%d+")),
					part = part,
					name = obj.Name,
				})
			end
		end
	end
	return spills
end
task.spawn(function()
	local masks = { 4095, 511, 127, 2048, 1024, 512, 256, 128, 64 }
	while gui.Parent do
		task.wait(0.6)
		if not S.AutoMarket then continue end
		local remote = marketRemote()
		local root = getRoot()
		if not remote or not root then continue end
		local spills = findMarketSpills()
		if #spills == 0 then
			-- Sin manchas visibles en el cliente: barrido de ids.
			-- En la captura las manchas eran 68, 69 y 71, ids seguidos
			-- del servidor, así que se prueba el rango completo.
			pcall(function()
				remote:FireServer("Tool", "Carry", marketTime(), nil)
				remote:FireServer("Tool", "Mop", marketTime(), root.CFrame)
			end)
			for id = 1, 160 do
				if not S.AutoMarket or not gui.Parent then break end
				pcall(function() remote:FireServer("Scrub", id, 4095) end)
				task.wait(0.05)
			end
			task.wait(1.5)
			continue
		end
		for _, spill in ipairs(spills) do
			if not S.AutoMarket or not gui.Parent then break end
			local target = spill.part.Position
			if (root.Position - target).Magnitude > 7 then
				root.CFrame = CFrame.lookAt(target + Vector3.new(0, 3, 4), target)
				task.wait(0.3)
			end
			pcall(function()
				remote:FireServer("Tool", "Carry", marketTime(), nil)
				remote:FireServer("Tool", "Mop", marketTime(), root.CFrame)
			end)
			if spill.id then
				for _, mask in ipairs(masks) do
					if not S.AutoMarket then break end
					pcall(function() remote:FireServer("Scrub", spill.id, mask) end)
					task.wait(0.12)
				end
			end
			task.wait(0.4)
		end
	end
end)

addToggle(pageMarket, "GhostMarket", "Modo fantasma (prueba, desde casa)",
	"Manda la limpieza del mercado estés donde estés y vigila tus ganancias. "
	.. "Si el servidor revisa tu ubicación, no pagará; si no revisa, paga sin ir.")
task.spawn(function()
	local lastEarnings = nil
	while gui.Parent do
		task.wait(0.5)
		if not S.GhostMarket then
			lastEarnings = nil
			continue
		end
		local remote = marketRemote()
		local root = getRoot()
		if not remote or not root then continue end
		local earnings = LocalPlayer:GetAttribute("JobShiftEarnings")
		if type(earnings) == "number" then
			if lastEarnings and earnings > lastEarnings then
				setStatus("¡Fantasma pagando! Ganancias del turno: $" .. earnings,
					Color3.fromRGB(130, 255, 170))
			end
			lastEarnings = earnings
		end
		pcall(function()
			remote:FireServer("Tool", "Carry", marketTime(), nil)
			remote:FireServer("Tool", "Mop", marketTime(), root.CFrame)
			local level = rs:FindFirstChild("LevelSystem")
			local active = level and level:FindFirstChild("Remotes")
				and level.Remotes:FindFirstChild("Active")
			if active then active:FireServer() end
		end)
		for id = 1, 160 do
			if not S.GhostMarket or not gui.Parent then break end
			pcall(function() remote:FireServer("Scrub", id, 4095) end)
			task.wait(0.05)
		end
		task.wait(1)
	end
end)


addButton(pageMarket, "Salir sin terminar turno (teleport)", function()
	local root = getRoot()
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation", true)
	if root and spawn then
		root.CFrame = spawn.CFrame + Vector3.new(0, 4, 0)
	end
	task.delay(1.5, function()
		local shift = LocalPlayer:GetAttribute("JobShift")
		if shift and shift ~= "" then
			setStatus("Sigues en turno (" .. tostring(shift) .. ") fuera del mercado. "
				.. "Activa Modo fantasma.", Color3.fromRGB(130, 255, 170))
		else
			setStatus("El juego te terminó el turno al salir. El fantasma así no va; "
				.. "habrá que capturar cómo se inicia el turno por remoto.",
				Color3.fromRGB(255, 180, 120))
		end
	end)
end)

addButton(pageMarket, "Volcar objetos del mercado al registro", function()
	table.insert(spyLog, { line = "MARCA  volcado de objetos spill/stain/cart/mop en workspace", count = 1 })
	local n = 0
	for _, obj in ipairs(workspace:GetDescendants()) do
		local lname = string.lower(obj.Name)
		if string.find(lname, "spill", 1, true) or string.find(lname, "stain", 1, true)
			or string.find(lname, "cart", 1, true) or string.find(lname, "mop", 1, true)
			or string.find(lname, "market", 1, true) then
			n += 1
			if n > 250 then break end
			local attrs = {}
			for k, v in pairs(obj:GetAttributes()) do
				table.insert(attrs, k .. "=" .. tostring(v))
			end
			local pos = ""
			if obj:IsA("BasePart") then pos = " pos=" .. tostring(obj.Position) end
			table.insert(spyLog, {
				line = obj:GetFullName() .. " [" .. obj.ClassName .. "]" .. pos
					.. (#attrs > 0 and (" attrs: " .. table.concat(attrs, ", ")) or ""),
				count = 1,
			})
		end
	end
	table.insert(spyLog, { line = "MARCA  fin del volcado, objetos: " .. n, count = 1 })
	setStatus("Objetos del mercado en el registro: expórtalo desde Espía de remotos.",
		Color3.fromRGB(130, 255, 170))
end)

--// Casa y más (sistemas reales vistos en el diagnóstico) -------------------
addCard(pageHome, "Casa y más",
	"Sistemas que sí existen en Roburbia según tu diagnóstico: basura, aspiradora, "
	.. "lavandería/planchado, gimnasio y pizza. Buscan su prompt y lo activan.")
addToggle(pageHome, "AutoTrash", "Auto basura", "Sacar y tirar la basura de casa.")
addToggle(pageHome, "AutoVacuum", "Auto aspiradora", "Aspirar y trapear pisos.")
addToggle(pageHome, "AutoLaundry", "Auto lavandería", "Lavar, secar y planchar ropa.")
addToggle(pageHome, "AutoGym", "Auto gimnasio", "Ejercicios del gimnasio Ironleaf.")
addToggle(pageHome, "AutoPizza", "Auto pizza y panadería", "Pedidos de pizza y mostrador de panadería.")

--// Extras: sesión -----------------------------------------------------------
local telemetryCard = addCard(pageSession, "Telemetría", "Buscando datos…")
local telemetryLabel = nil
for _, obj in ipairs(telemetryCard:GetChildren()) do
	if obj:IsA("TextLabel") and obj.LayoutOrder == 2 then telemetryLabel = obj end
end
task.spawn(function()
	while gui.Parent do
		local function attr(name)
			local v = LocalPlayer:GetAttribute(name)
			return v == nil and "—" or tostring(v)
		end
		local lines = {
			"Monedas: " .. attr("EconomyBalance")
				.. "  ·  Nivel: " .. attr("PlayerLevel")
				.. "  ·  XP: " .. attr("PlayerXP"),
			"Hambre " .. attr("Need_Hunger")
				.. " · Energía " .. attr("Need_Energy")
				.. " · Higiene " .. attr("Need_Hygiene")
				.. " · Baño " .. attr("Need_Bladder"),
			"Diversión " .. attr("Need_Fun")
				.. " · Comodidad " .. attr("Need_Comfort")
				.. " · Ánimo " .. attr("SimMood") .. " (" .. attr("SimMoodLabel") .. ")",
			"Jardín: listas " .. attr("GardenReady")
				.. " · sedientas " .. attr("GardenThirsty")
				.. " · plantadas " .. attr("GardenPlanted")
				.. " · canasta " .. attr("GardenBasket"),
		}
		local baby = LocalPlayer:GetAttribute("BabyState")
		if type(baby) == "string" and baby ~= "" then
			local name = string.match(baby, '"Name":"([^"]+)"') or "Bebé"
			local hunger = string.match(baby, '"Hunger":(%d+)') or "—"
			local sleep = string.match(baby, '"Sleep":(%d+)') or "—"
			local hygiene = string.match(baby, '"Hygiene":(%d+)') or "—"
			local attention = string.match(baby, '"Attention":(%d+)') or "—"
			table.insert(lines, name .. ": hambre " .. hunger
				.. " · sueño " .. sleep .. " · higiene " .. hygiene
				.. " · atención " .. attention)
		end
		if telemetryLabel then
			telemetryLabel.Text = table.concat(lines, "\n")
		end
		task.wait(2)
	end
end)

addButton(pageSession, "Detener todos los extras", function()
	for key, setter in pairs(toggleSetters) do
		if type(S[key]) == "boolean" and S[key] then setter(false, true) end
	end
	setStatus("Extras detenidos.")
end)
local CONFIG_FILE = "roburbia_hub_config.json"
addButton(pageSession, "Guardar configuración", function()
	if type(writefile) ~= "function" then
		setStatus("Este entorno no permite guardar archivos.", Color3.fromRGB(255, 120, 120))
		return
	end
	writefile(CONFIG_FILE, HttpService:JSONEncode(S))
	setStatus("Configuración guardada.", Color3.fromRGB(130, 255, 170))
end)
addButton(pageSession, "Cargar configuración guardada", function()
	if type(readfile) ~= "function" or type(isfile) ~= "function" or not isfile(CONFIG_FILE) then
		setStatus("No hay configuración guardada.", Color3.fromRGB(255, 120, 120))
		return
	end
	local data = HttpService:JSONDecode(readfile(CONFIG_FILE))
	for key, value in pairs(data) do
		if toggleSetters[key] then toggleSetters[key](value, true) end
	end
	setStatus("Configuración cargada.", Color3.fromRGB(130, 255, 170))
end)

cleanupExtras = function()
	for key, setter in pairs(toggleSetters) do
		if type(S[key]) == "boolean" and S[key] then
			pcall(setter, false, true)
		end
	end
	stopFly()
	clearEsp()
end

--// Diagnóstico: volcado de remotos, prompts y valores ----------------------
local diagCard = addCard(pageDiag, "Diagnóstico de Roburbia",
	"Esto lee TU servidor en vivo: remotos, prompts con su texto y posición, "
	.. "y valores de tu jugador. Con ese volcado se ajusta cada trabajo a los "
	.. "remotos exactos, sin adivinar.")
local diagLabel = nil
for _, obj in ipairs(diagCard:GetChildren()) do
	if obj:IsA("TextLabel") and obj.LayoutOrder == 2 then diagLabel = obj end
end

local function buildDump()
	local lines = {}
	table.insert(lines, "== ROBURBIA DUMP ==")
	table.insert(lines, "PlaceId=" .. tostring(game.PlaceId) .. " GameId=" .. tostring(game.GameId))
	table.insert(lines, "")
	table.insert(lines, "-- Remotos (ReplicatedStorage) --")
	local rs = game:GetService("ReplicatedStorage")
	local remoteCount = 0
	for _, obj in ipairs(rs:GetDescendants()) do
		if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
			remoteCount += 1
			table.insert(lines, obj.ClassName .. "  " .. obj:GetFullName())
		end
	end
	table.insert(lines, "Total remotos: " .. remoteCount)
	table.insert(lines, "")
	table.insert(lines, "-- ProximityPrompts (workspace) --")
	local promptCount = 0
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("ProximityPrompt") then
			promptCount += 1
			local pos = obj.Parent and obj.Parent:IsA("BasePart") and obj.Parent.Position or Vector3.zero
			table.insert(lines, string.format("Prompt  Action=%q Object=%q  %s  pos=%s",
				obj.ActionText or "", obj.ObjectText or "", obj:GetFullName(), tostring(pos)))
			if promptCount >= 300 then
				table.insert(lines, "... (cortado en 300 prompts)")
				break
			end
		end
	end
	table.insert(lines, "Total prompts mostrados: " .. promptCount)
	table.insert(lines, "")
	table.insert(lines, "-- Valores del jugador (sin ruido de GUI) --")
	local leaderstats = LocalPlayer:FindFirstChild("leaderstats")
	if leaderstats then
		for _, obj in ipairs(leaderstats:GetDescendants()) do
			if obj:IsA("ValueBase") then
				table.insert(lines, obj.ClassName .. "  " .. obj:GetFullName() .. " = " .. tostring(obj.Value))
			end
		end
	end
	for name, value in pairs(LocalPlayer:GetAttributes()) do
		table.insert(lines, "PlayerAttribute  " .. name .. " = " .. tostring(value))
	end
	local char = LocalPlayer.Character
	if char then
		for name, value in pairs(char:GetAttributes()) do
			table.insert(lines, "CharAttribute  " .. name .. " = " .. tostring(value))
		end
	end
	table.insert(lines, "")
	table.insert(lines, "-- Mochila y herramientas --")
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if backpack then
		for _, tool in ipairs(backpack:GetChildren()) do
			table.insert(lines, tool.ClassName .. "  " .. tool.Name)
		end
	end
	if char then
		for _, tool in ipairs(char:GetChildren()) do
			if tool:IsA("Tool") then table.insert(lines, "Equipada  " .. tool.Name) end
		end
	end
	table.insert(lines, "")
	table.insert(lines, "-- ClickDetectors (workspace) --")
	local clickCount = 0
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("ClickDetector") then
			clickCount += 1
			table.insert(lines, "Click  " .. obj:GetFullName())
			if clickCount >= 200 then break end
		end
	end
	table.insert(lines, "Total ClickDetectors mostrados: " .. clickCount)
	table.insert(lines, "")
	table.insert(lines, "-- Botones visibles de la GUI del juego --")
	local seenButtons = {}
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if playerGui then
		for _, obj in ipairs(playerGui:GetDescendants()) do
			if (obj:IsA("TextButton") or obj:IsA("TextLabel")) and obj.Visible
				and obj.Text and obj.Text ~= "" and #obj.Text < 80 then
				if not seenButtons[obj.Text] then
					seenButtons[obj.Text] = true
					table.insert(lines, "GUI  " .. obj.Text)
				end
			end
		end
	end
	table.insert(lines, "")
	table.insert(lines, "-- Workspace (primer nivel) --")
	for _, obj in ipairs(workspace:GetChildren()) do
		table.insert(lines, obj.ClassName .. "  " .. obj.Name)
	end
	return table.concat(lines, "\n")
end

addButton(pageDiag, "Copiar diagnóstico al portapapeles", function()
	local dump = buildDump()
	if type(setclipboard) == "function" then
		setclipboard(dump)
		if diagLabel then diagLabel.Text = "Diagnóstico copiado (" .. #dump .. " caracteres). Pégamelo en el chat." end
		setStatus("Diagnóstico copiado. Pégamelo en el chat.", Color3.fromRGB(130, 255, 170))
	else
		if diagLabel then diagLabel.Text = "Tu executor no tiene setclipboard. Usa Guardar diagnóstico." end
	end
end)
addButton(pageDiag, "Guardar diagnóstico en archivo", function()
	local dump = buildDump()
	if type(writefile) == "function" then
		writefile("roburbia_dump.txt", dump)
		if diagLabel then diagLabel.Text = "Guardado como roburbia_dump.txt (" .. #dump .. " caracteres)." end
		setStatus("Diagnóstico guardado en roburbia_dump.txt", Color3.fromRGB(130, 255, 170))
	else
		if diagLabel then diagLabel.Text = "Tu executor no permite guardar archivos." end
	end
end)
addButton(pageDiag, "Ver resumen rápido aquí", function()
	local rs = game:GetService("ReplicatedStorage")
	local remotes, prompts = 0, 0
	for _, obj in ipairs(rs:GetDescendants()) do
		if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then remotes += 1 end
	end
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("ProximityPrompt") then prompts += 1 end
	end
	if diagLabel then
		diagLabel.Text = string.format("PlaceId %s · %d remotos · %d prompts en este servidor.",
			tostring(game.PlaceId), remotes, prompts)
	end
end)

--// Espía de remotos ---------------------------------------------------------
-- Registra cada FireServer/InvokeServer que TU cliente manda mientras está
-- activo. Sirve para capturar los argumentos exactos de cada trabajo:
-- actívalo, haz la acción a mano una vez, copia el registro y pásalo.
local spyLog = {}
local function serializeArg(value, depth)
	depth = depth or 0
	local kind = typeof(value)
	if kind == "string" then return string.format("%q", value) end
	if kind == "number" or kind == "boolean" then return tostring(value) end
	if kind == "Instance" then return "<" .. value:GetFullName() .. ">" end
	if kind == "table" and depth < 2 then
		local keys = {}
		for k in pairs(value) do table.insert(keys, k) end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		local parts = {}
		for _, k in ipairs(keys) do
			table.insert(parts, tostring(k) .. "=" .. serializeArg(value[k], depth + 1))
			if #parts >= 12 then break end
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return "<" .. kind .. " " .. tostring(value) .. ">"
end

local spyHooked = false
local SPY_JOB_SYSTEMS = {
	"FloristJob", "DinerJob", "MarketJob", "ToyWorkshop", "FishingSystem",
	"PaintingSystem", "EconomySystem", "NannySystem", "DaycareSystem",
	"GardenSystem", "TrashSystem", "VacuumSystem", "LaundrySystem",
	"IroningSystem", "HomeMop", "CookingSystem", "PizzaSystem",
	"BakeryCounter", "GymSystem", "IronleafGym", "StarterGift",
	"CommunityGift", "NeedsPass", "InventorySystem", "LifeSystem",
}
local function logMarker(text)
	table.insert(spyLog, { line = "MARCA  " .. text, count = 1, at = os.clock() })
	if #spyLog > 500 then table.remove(spyLog, 1) end
end

local function logRemoteCall(self, method, ...)
	if typeof(self) ~= "Instance" then return end
	local fullName = self:GetFullName()
	if S.SpyJobsOnly then
		local relevant = false
		for _, system in ipairs(SPY_JOB_SYSTEMS) do
			if string.find(fullName, system, 1, true) then
				relevant = true
				break
			end
		end
		if not relevant then return end
	end
	local args = { ... }
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = serializeArg(args[i])
	end
	local line = string.format("%s  %s(%s)", fullName, method, table.concat(parts, ", "))
	-- La misma llamada puede llegar dos veces seguidas (método seguro +
	-- método fuerte): si es idéntica y casi al mismo instante, es una sola.
	-- Un auto-farm que repite de verdad se agrupa con contador.
	local now = os.clock()
	local last = spyLog[#spyLog]
	if last and last.line == line and last.at and (now - last.at) < 0.05 then
		return
	elseif last and last.line == line then
		last.count += 1
		last.at = now
	else
		table.insert(spyLog, { line = line, count = 1, at = now })
		if #spyLog > 500 then table.remove(spyLog, 1) end
	end
end

-- Método seguro: se engancha SOLO FireServer/InvokeServer de los remotos,
-- nunca __namecall (eso rompía las interacciones en algunos executors).
-- El registro va en pcall: si algo falla al anotar, la llamada del juego
-- sigue pasando intacta.
local function hookSpy()
	if spyHooked then return true end
	if type(hookfunction) ~= "function" then return false end
	local rs = game:GetService("ReplicatedStorage")
	local sampleEvent, sampleFunction
	for _, obj in ipairs(rs:GetDescendants()) do
		if not sampleEvent and obj:IsA("RemoteEvent") then sampleEvent = obj end
		if not sampleFunction and obj:IsA("RemoteFunction") then sampleFunction = obj end
		if sampleEvent and sampleFunction then break end
	end
	if not sampleEvent and not sampleFunction then return false end

	if sampleEvent then
		local originalFire = sampleEvent.FireServer
		local wrapper = function(self, ...)
			if S.Spy and typeof(self) == "Instance" and self:IsA("RemoteEvent") then
				-- Sin filtro checkcaller: también captura lo que manda
				-- otro script funcional mientras trabaja.
				pcall(logRemoteCall, self, "FireServer", ...)
			end
			return originalFire(self, ...)
		end
		if type(newcclosure) == "function" then wrapper = newcclosure(wrapper) end
		hookfunction(originalFire, wrapper)
	end
	if sampleFunction then
		local originalInvoke = sampleFunction.InvokeServer
		local wrapper = function(self, ...)
			if S.Spy and typeof(self) == "Instance" and self:IsA("RemoteFunction") then
				pcall(logRemoteCall, self, "InvokeServer", ...)
			end
			return originalInvoke(self, ...)
		end
		if type(newcclosure) == "function" then wrapper = newcclosure(wrapper) end
		hookfunction(originalInvoke, wrapper)
	end
	-- Además escucha lo que el SERVIDOR manda de vuelta en los remotos
	-- de trabajos: eso revela tareas, pagos y estados aunque la llamada
	-- del cliente no se alcance a ver.
	local serverListeners = 0
	for _, obj in ipairs(rs:GetDescendants()) do
		if obj:IsA("RemoteEvent") then
			local fullName = obj:GetFullName()
			local relevant = false
			for _, system in ipairs(SPY_JOB_SYSTEMS) do
				if string.find(fullName, system, 1, true) then
					relevant = true
					break
				end
			end
			if relevant then
				serverListeners += 1
				local remote = obj
				connect(remote.OnClientEvent, function(...)
					if S.Spy then
						pcall(logRemoteCall, remote, "OnClientEvent (servidor -> ti)", ...)
					end
				end)
			end
		end
	end
	spyHooked = true
	logMarker(string.format(
		"método seguro enganchado (hookfunction ok, %d escuchas del servidor)",
		serverListeners))
	return true
end

-- Método fuerte: __namecall mínimo. Es el que sí ve las llamadas del
-- otro script, pero en algunos executors rompe interacciones; por eso
-- va aparte, apagado por defecto. Si el juego se traba, reentra al
-- servidor para limpiarlo.
local spyStrongHooked = false
local function hookSpyStrong()
	if spyStrongHooked then return true end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false
	end
	local oldNamecall
	local handler = function(self, ...)
		local method = getnamecallmethod()
		if S.Spy and S.SpyStrong
			and (method == "FireServer" or method == "InvokeServer") then
			pcall(logRemoteCall, self, method, ...)
		end
		return oldNamecall(self, ...)
	end
	if type(newcclosure) == "function" then handler = newcclosure(handler) end
	oldNamecall = hookmetamethod(game, "__namecall", handler)
	spyStrongHooked = true
	logMarker("método fuerte enganchado (__namecall ok)")
	return true
end

local spyCard = addCard(pageSpy, "Espía de remotos",
	"Truco bueno: ejecuta también el script funcional. 1) Activa el espía aquí. "
	.. "2) En el otro script activa UN solo auto (ej. limpiar en el mercado) y déjalo "
	.. "trabajar 20-30 segundos. 3) Apaga ese auto, copia el registro y pégamelo. "
	.. "Así capturo exactamente qué manda mientras trabaja y te lo implemento aquí.")
local spyLabel = nil
for _, obj in ipairs(spyCard:GetChildren()) do
	if obj:IsA("TextLabel") and obj.LayoutOrder == 2 then spyLabel = obj end
end

-- Registro visible en pantalla: si el portapapeles falla, se puede
-- leer o capturar en foto directamente desde aquí.
local spyBox = create("TextBox", {
	LayoutOrder = nextOrder(pageSpy),
	Size = UDim2.new(1, 0, 0, 190),
	BackgroundColor3 = CONFIG.Card,
	BorderSizePixel = 0,
	Text = "Registro vacío. Activa Espiar remotos y deja trabajar al otro script.",
	TextColor3 = CONFIG.Text,
	Font = Enum.Font.Code,
	TextSize = 11,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	ClearTextOnFocus = false,
	TextEditable = false,
}, pageSpy)
corner(spyBox, 12)
create("UIPadding", {
	PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
	PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
}, spyBox)

local function spyText()
	if #spyLog == 0 then
		return "Registro vacío. Activa Espiar remotos y deja trabajar al otro script."
	end
	local lines = { "== ROBURBIA REMOTE SPY ==" }
	for _, entry in ipairs(spyLog) do
		if entry.count > 1 then
			table.insert(lines, entry.line .. "  x" .. entry.count)
		else
			table.insert(lines, entry.line)
		end
	end
	return table.concat(lines, "\n")
end
task.spawn(function()
	while gui.Parent do
		if pageSpy.Visible then spyBox.Text = spyText() end
		task.wait(1)
	end
end)
addToggle(pageSpy, "Spy", "Espiar remotos", "Registra lo que tu cliente manda al servidor.", function(on)
	if on and not hookSpy() then
		if spyLabel then
			spyLabel.Text = "Tu executor no soporta hookfunction, así que el espía no puede engancharse."
		end
		setStatus("El espía no está soportado en este executor.", Color3.fromRGB(255, 120, 120))
	elseif on then
		logMarker("espía activado; esperando llamadas del otro script")
		setStatus("Espía activo. Me minimizo para no taparte el juego: haz una acción del trabajo a mano y luego toca el círculo R para copiar el registro.",
			Color3.fromRGB(130, 255, 170))
		task.delay(0.8, function()
			if gui.Parent then minimize() end
		end)
	end
end)
addToggle(pageSpy, "SpyJobsOnly", "Solo remotos de trabajos",
	"Déjalo APAGADO en la primera captura: así nada queda filtrado si el otro script usa un remoto genérico.")
addToggle(pageSpy, "SpyStrong", "Método fuerte (captura al otro script)",
	"Actívalo junto con Espiar remotos. Si el juego se traba y solo puedes caminar, reentra al servidor.",
	function(on)
		if on then
			if not hookSpy() or not hookSpyStrong() then
				if spyLabel then
					spyLabel.Text = "Tu executor no soporta el método fuerte."
				end
				setStatus("Método fuerte no soportado en este executor.",
					Color3.fromRGB(255, 120, 120))
			else
				setStatus("Método fuerte activo. Me minimizo: deja trabajar al otro script.",
					Color3.fromRGB(130, 255, 170))
				task.delay(0.8, function()
					if gui.Parent then minimize() end
				end)
			end
		end
	end)
addButton(pageSpy, "Probar registro (línea de prueba)", function()
	table.insert(spyLog, { line = "PRUEBA  el registro y la exportación funcionan", count = 1 })
	spyBox.Text = spyText()
	if spyLabel then
		spyLabel.Text = "Línea de prueba agregada. Si la ves en la caja, el registro funciona; "
			.. "lo que falta es capturar llamadas reales."
	end
end)
addButton(pageSpy, "Copiar registro del espía", function()
	if #spyLog == 0 then
		if spyLabel then spyLabel.Text = "Registro vacío: activa el espía y haz una acción primero." end
		return
	end
	local text = spyText()
	spyBox.Text = text
	if type(setclipboard) == "function" then setclipboard(text) end
	if type(writefile) == "function" then writefile("roburbia_spy.txt", text) end
	if spyLabel then
		spyLabel.Text = "Registro copiado: " .. #spyLog .. " llamadas. Pégamelo en el chat."
	end
	setStatus("Registro del espía copiado (" .. #spyLog .. " llamadas).", Color3.fromRGB(130, 255, 170))
end)
addButton(pageSpy, "Exportar registro (crear enlace)", function()
	if #spyLog == 0 then
		if spyLabel then spyLabel.Text = "Registro vacío: activa el espía y deja trabajar al otro script primero." end
		return
	end
	local text = spyText()
	if type(writefile) == "function" then
		pcall(writefile, "roburbia_spy.txt", text)
	end
	local httpRequest = request or http_request
		or (syn and syn.request) or (fluxus and fluxus.request)
	if type(httpRequest) ~= "function" then
		if spyLabel then
			spyLabel.Text = "Tu executor no tiene request para subirlo. "
				.. "Quedó guardado como roburbia_spy.txt y visible en la caja de arriba."
		end
		spyBox.Text = text
		return
	end
	if spyLabel then spyLabel.Text = "Subiendo registro…" end
	task.spawn(function()
		local body = "content=" .. HttpService:UrlEncode(text)
			.. "&format=url&expiry_days=1"
		local ok, response = pcall(httpRequest, {
			Url = "https://dpaste.org/api/",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/x-www-form-urlencoded" },
			Body = body,
		})
		local link = nil
		if ok and type(response) == "table" and type(response.Body) == "string" then
			link = string.match(response.Body, "https?://%S+")
		end
		if link then
			if type(setclipboard) == "function" then pcall(setclipboard, link) end
			spyBox.Text = "Enlace del registro (copiado, pégalo en el chat):\n" .. link
				.. "\n\n" .. text
			if spyLabel then
				spyLabel.Text = "¡Exportado! Enlace copiado: pégamelo en el chat. "
					.. "El enlace vence en 1 día y solo lo ve quien tenga el enlace."
			end
			setStatus("Registro exportado. Pégame el enlace en el chat.",
				Color3.fromRGB(130, 255, 170))
		else
			spyBox.Text = text
			if spyLabel then
				spyLabel.Text = "No se pudo subir (sin conexión o servicio caído). "
					.. "El registro quedó en la caja de arriba y en roburbia_spy.txt."
			end
			setStatus("No se pudo exportar el registro.", Color3.fromRGB(255, 120, 120))
		end
	end)
end)
addButton(pageSpy, "Limpiar registro", function()
	table.clear(spyLog)
	spyBox.Text = spyText()
	if spyLabel then spyLabel.Text = "Registro limpio. Activa el espía y deja trabajar al otro script." end
end)

-- Antidesmayo / recuperación
task.spawn(function()
	while gui.Parent do
		task.wait(1)
		local hum = getHum()
		local energy = tonumber(LocalPlayer:GetAttribute("Need_Energy")) or 100
		local hunger = tonumber(LocalPlayer:GetAttribute("Need_Hunger")) or 100
		if S.AntiFaint and (energy < 20 or hunger < 20) then
			setStatus("Necesidad crítica: energía " .. tostring(energy)
				.. ", hambre " .. tostring(hunger) .. ". Come o duerme pronto.",
				Color3.fromRGB(255, 120, 120))
		end
		if hum and hum.Health > 0 and hum.Health < hum.MaxHealth * 0.35 then
			if S.AntiFaint then
				hum.Sit = true
				setStatus("Salud baja: sentado para recuperar (antidesmayo).",
					Color3.fromRGB(255, 200, 120))
			end
			if S.AutoRecover then
				local backpack = LocalPlayer:FindFirstChild("Backpack")
				if backpack then
					for _, tool in ipairs(backpack:GetChildren()) do
						local name = string.lower(tool.Name)
						if tool:IsA("Tool") and (string.find(name, "food", 1, true)
							or string.find(name, "eat", 1, true)
							or string.find(name, "snack", 1, true)
							or string.find(name, "comida", 1, true)) then
							hum:EquipTool(tool)
							task.wait(0.3)
							pcall(function() tool:Activate() end)
							break
						end
					end
				end
				hum.Sit = true
			end
		end
	end
end)

-- Botón principal de Información: detener todo
connect(loadBtn.MouseButton1Click, function()
	for key, setter in pairs(toggleSetters) do
		if type(S[key]) == "boolean" and S[key] then setter(false, true) end
	end
	setProgress(0)
	setStatus("Todas las automatizaciones detenidas.")
end)

selectPage("Información")
setProgress(1)
for _, obj in ipairs(gui:GetDescendants()) do
	if obj:IsA("GuiObject") then obj.ZIndex = 100000 end
end
main.ZIndex = 100000
circle.ZIndex = 100001
minimizeBtn.ZIndex = 100002
maximizeBtn.ZIndex = 100002
closeBtn.ZIndex = 100002
