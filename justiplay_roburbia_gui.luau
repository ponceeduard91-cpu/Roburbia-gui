--!nonstrict
--[[
	JustiPlay Loader + GUI para Roburbia  (versión mejorada + extras)
	------------------------------------------------------------
	Base: el loader legacy de GitLab, que en realidad solo reenvía
	al loader de GitHub probando 3 espejos en paralelo (el primero
	que responde gana). Esa lógica se conserva y se mejora con:

	• GUI propio: botón X (cierra todo) y botón — (minimiza)
	• Al minimizar queda un círculo flotante; clic = restaurar
	• GUI y círculo arrastrables (mouse + táctil), con límite de pantalla
	  y detección clic vs. arrastre en el círculo
	• Siempre encima: padre en gethui()/CoreGui, DisplayOrder máximo,
	  IgnoreGuiInset y ZIndexBehavior.Global con ZIndex altos
	• Estado en vivo del loader, barra de progreso y botón Reintentar
	• Anti-duplicado: si ya está abierto, cierra la instancia anterior
	• Al cerrar con la X también destruye los GUI que haya creado
	  el script cargado (comparando antes/después de cargar)
	• Tecla RightShift para minimizar / restaurar
	• Animaciones suaves (TweenService) y limpieza de conexiones

	Nota honesta sobre el menú de pausa (ESC): ese menú es CoreGui
	de Roblox. Parentar en gethui()/CoreGui con DisplayOrder máximo
	es lo más arriba que un GUI puede quedar y en la mayoría de
	entornos se ve por encima de todo, pero ningún script puede
	garantizarlo al 100% en todos los casos.
]]

--// Configuración -----------------------------------------------------------
local CONFIG = {
	Title = "JustiPlay",
	Subtitle = "Roburbia",
	Accent = Color3.fromRGB(124, 92, 255),
	Background = Color3.fromRGB(18, 18, 24),
	Panel = Color3.fromRGB(28, 28, 38),
	Text = Color3.fromRGB(240, 240, 245),
	Muted = Color3.fromRGB(160, 160, 175),
	AutoLoad = true, -- cargar solo al abrir (false = esperar el botón)
	CloseLoadedGuis = true, -- la X también cierra lo que cargó el loader
	ToggleKey = Enum.KeyCode.RightShift,
	Timeout = 15, -- segundos máximos esperando un espejo
	Stagger = 2, -- segundos entre el lanzamiento de cada espejo
	Urls = {
		"https://raw.githubusercontent.com/justicript/justiplay/main/script/justiplay_loader.luau",
		"https://cdn.jsdelivr.net/gh/justicript/justiplay@main/script/justiplay_loader.luau",
		"https://justiplay-cdn.sigmundprivate.workers.dev/script/justiplay_loader.luau",
	},
}

--// Servicios ---------------------------------------------------------------
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

--// Anti-duplicado ----------------------------------------------------------
local env = (getgenv and getgenv()) or _G
if env.__JustiPlayGui and env.__JustiPlayGui.Destroy then
	pcall(function() env.__JustiPlayGui:Destroy() end)
end

--// Dónde parentar para quedar por encima de todo ---------------------------
local function getGuiParent()
	local ok, hui = pcall(function()
		return (gethui and gethui()) or nil
	end)
	if ok and hui then
		return hui
	end
	local okCore = pcall(function()
		local probe = Instance.new("Frame")
		probe.Parent = CoreGui
		probe:Destroy()
	end)
	if okCore then
		return CoreGui
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local GuiParent = getGuiParent()

-- Foto de los GUI que ya existían, para saber cuáles crea el loader
local function snapshotGuis()
	local set = {}
	for _, parent in ipairs({ GuiParent, LocalPlayer:FindFirstChild("PlayerGui") }) do
		if parent then
			for _, child in ipairs(parent:GetChildren()) do
				if child:IsA("ScreenGui") then
					set[child] = true
				end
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
end

--// Helpers -----------------------------------------------------------------
local connections = {}
local function connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(connections, c)
	return c
end

local function create(className, props, parent)
	local obj = Instance.new(className)
	for k, v in pairs(props) do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

local function corner(parent, radius)
	return create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(parent, color, transparency)
	return create("UIStroke", {
		Color = color,
		Thickness = 1,
		Transparency = transparency or 0.6,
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
	local x = math.clamp(pos.X.Offset, 0, math.max(0, viewport.X - size.X))
	local y = math.clamp(pos.Y.Offset, 0, math.max(0, viewport.Y - size.Y))
	frame.Position = UDim2.fromOffset(x, y)
end

-- Arrastre genérico. Si se pasa onClick, distingue clic de arrastre.
local function makeDraggable(frame, handle, onClick)
	local dragging = false
	local dragStart, frameStart
	local moved = 0
	local startedAt = 0

	connect(handle.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = 0
			startedAt = os.clock()
			dragStart = input.Position
			frameStart = frame.Position
		end
	end)

	connect(UserInputService.InputChanged, function(input)
		if not dragging then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local delta = input.Position - dragStart
		moved = math.max(moved, delta.Magnitude)
		frame.Position = UDim2.new(
			frameStart.X.Scale, frameStart.X.Offset + delta.X,
			frameStart.Y.Scale, frameStart.Y.Offset + delta.Y
		)
		clampToScreen(frame)
	end)

	connect(UserInputService.InputEnded, function(input)
		if not dragging then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		dragging = false
		-- Fue un clic, no un arrastre
		if onClick and moved < 6 and (os.clock() - startedAt) < 0.45 then
			onClick()
		end
	end)
end

--// ScreenGui: lo más arriba posible ---------------------------------------
local gui = create("ScreenGui", {
	Name = "JustiPlayLoaderGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true, -- ignora la barra superior de Roblox
	DisplayOrder = 2147483647, -- máximo: por encima de cualquier otro GUI
	ZIndexBehavior = Enum.ZIndexBehavior.Global,
}, nil)

pcall(function()
	if syn and syn.protect_gui then
		syn.protect_gui(gui)
	end
end)
gui.Parent = GuiParent
env.__JustiPlayGui = gui

--// Ventana principal -------------------------------------------------------
local main = create("Frame", {
	Name = "Main",
	Size = UDim2.fromOffset(420, 300),
	Position = UDim2.new(0.5, -210, 0.5, -150),
	BackgroundColor3 = CONFIG.Background,
	BorderSizePixel = 0,
	ClipsDescendants = true,
}, gui)
corner(main, 14)
stroke(main, CONFIG.Accent, 0.35)

-- Barra de título (zona de arrastre)
local titleBar = create("Frame", {
	Name = "TitleBar",
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundColor3 = CONFIG.Panel,
	BorderSizePixel = 0,
}, main)
corner(titleBar, 14)
-- Tapa las esquinas redondeadas de abajo de la barra
create("Frame", {
	Size = UDim2.new(1, 0, 0, 14),
	Position = UDim2.new(0, 0, 1, -14),
	BackgroundColor3 = CONFIG.Panel,
	BorderSizePixel = 0,
}, titleBar)

create("TextLabel", {
	Size = UDim2.new(1, -110, 1, 0),
	Position = UDim2.fromOffset(16, 0),
	BackgroundTransparency = 1,
	Text = CONFIG.Title .. "  ·  " .. CONFIG.Subtitle,
	TextColor3 = CONFIG.Text,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

-- Botones de ventana: minimizar (—) y cerrar (X), arriba a la derecha
local function windowButton(text, offsetX, hoverColor)
	local btn = create("TextButton", {
		Size = UDim2.fromOffset(34, 30),
		Position = UDim2.new(1, offsetX, 0, 8),
		BackgroundColor3 = CONFIG.Panel,
		BorderSizePixel = 0,
		Text = text,
		TextColor3 = CONFIG.Text,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		AutoButtonColor = false,
	}, titleBar)
	corner(btn, 8)
	connect(btn.MouseEnter, function() tween(btn, 0.15, { BackgroundColor3 = hoverColor }) end)
	connect(btn.MouseLeave, function() tween(btn, 0.15, { BackgroundColor3 = CONFIG.Panel }) end)
	return btn
end

local minimizeBtn = windowButton("—", -84, Color3.fromRGB(55, 55, 70))
local closeBtn = windowButton("✕", -44, Color3.fromRGB(200, 50, 60))

-- Cuerpo
local statusLabel = create("TextLabel", {
	Size = UDim2.new(1, -32, 0, 52),
	Position = UDim2.fromOffset(16, 62),
	BackgroundTransparency = 1,
	Text = "Listo para cargar.",
	TextColor3 = CONFIG.Muted,
	Font = Enum.Font.Gotham,
	TextSize = 14,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, main)

-- Barra de progreso
local barBack = create("Frame", {
	Size = UDim2.new(1, -32, 0, 8),
	Position = UDim2.fromOffset(16, 122),
	BackgroundColor3 = CONFIG.Panel,
	BorderSizePixel = 0,
}, main)
corner(barBack, 4)

local barFill = create("Frame", {
	Size = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = CONFIG.Accent,
	BorderSizePixel = 0,
}, barBack)
corner(barFill, 4)

local function setProgress(fraction)
	tween(barFill, 0.25, { Size = UDim2.new(math.clamp(fraction, 0, 1), 0, 1, 0) })
end

local function setStatus(text, color)
	statusLabel.Text = text
	if color then
		statusLabel.TextColor3 = color
	end
end

-- Botón principal
local loadBtn = create("TextButton", {
	Size = UDim2.new(1, -164, 0, 44),
	Position = UDim2.fromOffset(16, 150),
	BackgroundColor3 = CONFIG.Accent,
	BorderSizePixel = 0,
	Text = "Cargar",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	AutoButtonColor = false,
}, main)
corner(loadBtn, 10)
connect(loadBtn.MouseEnter, function()
	tween(loadBtn, 0.15, { BackgroundColor3 = CONFIG.Accent:Lerp(Color3.new(1, 1, 1), 0.12) })
end)
connect(loadBtn.MouseLeave, function()
	tween(loadBtn, 0.15, { BackgroundColor3 = CONFIG.Accent })
end)

create("TextLabel", {
	Size = UDim2.new(1, -32, 0, 40),
	Position = UDim2.fromOffset(16, 206),
	BackgroundTransparency = 1,
	Text = "Arrastra desde la barra de título · — minimiza a un círculo · RightShift oculta/muestra · Extras + abre lo que JustiPlay no trae",
	TextColor3 = CONFIG.Muted,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, main)

--// Círculo flotante (estado minimizado) ------------------------------------
local circle = create("TextButton", {
	Name = "FloatingCircle",
	Size = UDim2.fromOffset(58, 58),
	Position = UDim2.new(1, -82, 0.5, -29),
	BackgroundColor3 = CONFIG.Accent,
	BorderSizePixel = 0,
	Text = "J",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBlack,
	TextSize = 26,
	AutoButtonColor = false,
	Visible = false,
}, gui)
corner(circle, 29) -- radio = mitad del tamaño: círculo perfecto
stroke(circle, Color3.new(1, 1, 1), 0.45)

-- Pulso suave para que se note que está vivo
task.spawn(function()
	while gui.Parent do
		if circle.Visible then
			tween(circle, 0.9, { Size = UDim2.fromOffset(62, 62) })
			task.wait(0.95)
			tween(circle, 0.9, { Size = UDim2.fromOffset(58, 58) })
			task.wait(0.95)
		else
			task.wait(0.4)
		end
	end
end)

-- Todo con ZIndex altísimo para quedar por encima de cualquier menú
for _, obj in ipairs(gui:GetDescendants()) do
	if obj:IsA("GuiObject") then
		obj.ZIndex = 100000
	end
end
main.ZIndex = 100000
circle.ZIndex = 100001

--// Minimizar / restaurar / cerrar ------------------------------------------
local minimized = false
local extrasPanel = nil
local extrasWasVisible = false
local cleanupExtras = function() end

local function minimize()
	if minimized then return end
	minimized = true
	-- El círculo aparece donde estaba la ventana, para no perderlo
	local mainPos = main.AbsolutePosition
	circle.Position = UDim2.fromOffset(mainPos.X + main.AbsoluteSize.X - 58, mainPos.Y)
	clampToScreen(circle)
	extrasWasVisible = extrasPanel and extrasPanel.Visible or false
	if extrasPanel then extrasPanel.Visible = false end
	main.Visible = false
	circle.Visible = true
end

local function restore()
	if not minimized then return end
	minimized = false
	circle.Visible = false
	main.Visible = true
	if extrasPanel and extrasWasVisible then extrasPanel.Visible = true end
	clampToScreen(main)
end

local function closeAll()
	pcall(cleanupExtras)
	-- Cierra también los GUI que haya creado el script cargado
	if CONFIG.CloseLoadedGuis then
		refreshLoadedGuis()
		for _, loaded in ipairs(loadedGuis) do
			if loaded ~= gui then
				pcall(function() loaded:Destroy() end)
			end
		end
	end
	for _, c in ipairs(connections) do
		pcall(function() c:Disconnect() end)
	end
	if env.__JustiPlayGui == gui then
		env.__JustiPlayGui = nil
	end
	gui:Destroy()
end

connect(closeBtn.MouseButton1Click, closeAll)
connect(minimizeBtn.MouseButton1Click, minimize)

makeDraggable(main, titleBar)
makeDraggable(circle, circle, restore) -- arrastrar mueve; clic restaura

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


--// Extras para Roburbia: lo que JustiPlay no trae -------------------------
-- JustiPlay en Roburbia ya trae: Auto Cook, Auto Delivery, Auto Market,
-- Auto Sell, Auto Fish, Auto Florist, Auto Paint, Auto Toymaker,
-- Anti-Faint y Auto Recover. Esto agrega lo que otros hubs sí traen y
-- ese no: movimiento, visuales/ESP, viaje, telemetría, reclamos,
-- jardín/nieve/necesidades por prompts, anti-AFK, FPS, config guardada
-- y Stop All. Los "Auto por prompts" son experimentales: buscan
-- ProximityPrompts por palabras clave porque el módulo original de
-- Roburbia viene ofuscado y sus remotos internos no son visibles.

local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")

local S = {
	WalkSpeed = false, Speed = 32,
	Jump = false, JumpPower = 80,
	Fly = false, FlySpeed = 50,
	Noclip = false, InfJump = false, AntiAFK = false,
	Fullbright = false, Zoom = false, ESP = false,
	InstantPrompt = false, FpsBoost = false,
	AutoClaim = false, AutoBills = false, AutoGarden = false,
	AutoSnow = false, AutoNeeds = false, AutoServe = false,
}

local function getChar() return LocalPlayer.Character end
local function getRoot()
	local c = getChar()
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- Botón para abrir/cerrar el panel de extras
local extrasBtn = create("TextButton", {
	Size = UDim2.fromOffset(124, 44),
	Position = UDim2.new(1, -140, 0, 150),
	BackgroundColor3 = CONFIG.Panel,
	BorderSizePixel = 0,
	Text = "Extras +",
	TextColor3 = CONFIG.Text,
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	AutoButtonColor = false,
}, main)
corner(extrasBtn, 10)
stroke(extrasBtn, CONFIG.Accent, 0.4)

extrasPanel = create("Frame", {
	Name = "RoburbiaExtras",
	Size = UDim2.fromOffset(360, 540),
	Position = UDim2.new(0.5, 220, 0.5, -270),
	BackgroundColor3 = CONFIG.Background,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Visible = false,
}, gui)
corner(extrasPanel, 14)
stroke(extrasPanel, CONFIG.Accent, 0.35)

local extrasTitle = create("Frame", {
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundColor3 = CONFIG.Panel,
	BorderSizePixel = 0,
}, extrasPanel)
corner(extrasTitle, 14)
create("Frame", {
	Size = UDim2.new(1, 0, 0, 14),
	Position = UDim2.new(0, 0, 1, -14),
	BackgroundColor3 = CONFIG.Panel,
	BorderSizePixel = 0,
}, extrasTitle)
create("TextLabel", {
	Size = UDim2.new(1, -60, 1, 0),
	Position = UDim2.fromOffset(16, 0),
	BackgroundTransparency = 1,
	Text = "Extras · Roburbia",
	TextColor3 = CONFIG.Text,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
}, extrasTitle)

local extrasClose = create("TextButton", {
	Size = UDim2.fromOffset(34, 30),
	Position = UDim2.new(1, -44, 0, 8),
	BackgroundColor3 = CONFIG.Panel,
	BorderSizePixel = 0,
	Text = "—",
	TextColor3 = CONFIG.Text,
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	AutoButtonColor = false,
}, extrasTitle)
corner(extrasClose, 8)
connect(extrasClose.MouseButton1Click, function() extrasPanel.Visible = false end)
connect(extrasBtn.MouseButton1Click, function()
	extrasPanel.Visible = not extrasPanel.Visible
	if extrasPanel.Visible then clampToScreen(extrasPanel) end
end)
makeDraggable(extrasPanel, extrasTitle)

local telemetry = create("TextLabel", {
	Size = UDim2.new(1, -32, 0, 34),
	Position = UDim2.fromOffset(16, 54),
	BackgroundTransparency = 1,
	Text = "Telemetría: buscando datos…",
	TextColor3 = CONFIG.Muted,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, extrasPanel)

local scroll = create("ScrollingFrame", {
	Size = UDim2.new(1, -20, 1, -104),
	Position = UDim2.fromOffset(10, 94),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = CONFIG.Accent,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, extrasPanel)
create("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, scroll)
create("UIPadding", {
	PaddingLeft = UDim.new(0, 6),
	PaddingRight = UDim.new(0, 10),
	PaddingTop = UDim.new(0, 4),
	PaddingBottom = UDim.new(0, 8),
}, scroll)

local layoutOrder = 0
local toggleSetters = {}

local function addSection(text)
	layoutOrder += 1
	create("TextLabel", {
		LayoutOrder = layoutOrder,
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = CONFIG.Accent,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, scroll)
end

local function addToggle(key, label, callback)
	layoutOrder += 1
	local btn = create("TextButton", {
		LayoutOrder = layoutOrder,
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = CONFIG.Panel,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, scroll)
	corner(btn, 9)
	local nameLabel = create("TextLabel", {
		Size = UDim2.new(1, -76, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		BackgroundTransparency = 1,
		Text = label,
		TextColor3 = CONFIG.Text,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, btn)
	local stateLabel = create("TextLabel", {
		Size = UDim2.fromOffset(52, 24),
		Position = UDim2.new(1, -62, 0.5, -12),
		BackgroundColor3 = Color3.fromRGB(55, 55, 70),
		BorderSizePixel = 0,
		Text = "OFF",
		TextColor3 = CONFIG.Text,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
	}, btn)
	corner(stateLabel, 12)

	local function set(value, silent)
		S[key] = value and true or false
		stateLabel.Text = S[key] and "ON" or "OFF"
		stateLabel.BackgroundColor3 = S[key] and CONFIG.Accent or Color3.fromRGB(55, 55, 70)
		if callback then
			local ok, err = pcall(callback, S[key])
			if not ok and not silent then
				setStatus(label .. ": " .. tostring(err), Color3.fromRGB(255, 120, 120))
			end
		end
	end
	toggleSetters[key] = set
	connect(btn.MouseButton1Click, function() set(not S[key]) end)
	return set
end

local function addButton(label, callback)
	layoutOrder += 1
	local btn = create("TextButton", {
		LayoutOrder = layoutOrder,
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = CONFIG.Panel,
		BorderSizePixel = 0,
		Text = label,
		TextColor3 = CONFIG.Text,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		AutoButtonColor = false,
	}, scroll)
	corner(btn, 9)
	stroke(btn, CONFIG.Accent, 0.65)
	connect(btn.MouseButton1Click, function()
		local ok, err = pcall(callback)
		if not ok then
			setStatus(label .. ": " .. tostring(err), Color3.fromRGB(255, 120, 120))
		end
	end)
	return btn
end

local function addSlider(key, label, min, max, step, callback)
	layoutOrder += 1
	local row = create("Frame", {
		LayoutOrder = layoutOrder,
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = CONFIG.Panel,
		BorderSizePixel = 0,
	}, scroll)
	corner(row, 9)
	create("TextLabel", {
		Size = UDim2.new(1, -150, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		BackgroundTransparency = 1,
		Text = label,
		TextColor3 = CONFIG.Text,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	local valueLabel = create("TextLabel", {
		Size = UDim2.fromOffset(52, 1 * 38),
		Position = UDim2.new(1, -146, 0, 0),
		BackgroundTransparency = 1,
		Text = tostring(S[key]),
		TextColor3 = CONFIG.Accent,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
	}, row)
	local function smallBtn(text, x)
		local b = create("TextButton", {
			Size = UDim2.fromOffset(38, 28),
			Position = UDim2.new(1, x, 0.5, -14),
			BackgroundColor3 = Color3.fromRGB(55, 55, 70),
			BorderSizePixel = 0,
			Text = text,
			TextColor3 = CONFIG.Text,
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			AutoButtonColor = false,
		}, row)
		corner(b, 8)
		return b
	end
	local function apply(delta)
		S[key] = math.clamp(S[key] + delta, min, max)
		valueLabel.Text = tostring(S[key])
		if callback then pcall(callback, S[key]) end
	end
	connect(smallBtn("−", -90).MouseButton1Click, function() apply(-step) end)
	connect(smallBtn("+", -46).MouseButton1Click, function() apply(step) end)
	toggleSetters[key] = function(value)
		S[key] = math.clamp(tonumber(value) or S[key], min, max)
		valueLabel.Text = tostring(S[key])
		if callback then pcall(callback, S[key]) end
	end
end

-- Movimiento ---------------------------------------------------------------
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

addSection("MOVIMIENTO")
addToggle("WalkSpeed", "Velocidad al caminar", applySpeed)
addSlider("Speed", "Velocidad", 16, 100, 4, applySpeed)
addToggle("Jump", "Salto potenciado", applyJump)
addSlider("JumpPower", "Fuerza de salto", 50, 200, 10, applyJump)

local flyVel, flyGyro, flyConn
local function stopFly()
	if flyConn then flyConn:Disconnect() flyConn = nil end
	if flyVel then flyVel:Destroy() flyVel = nil end
	if flyGyro then flyGyro:Destroy() flyGyro = nil end
	local hum = getHum()
	if hum then hum.PlatformStand = false end
end
addToggle("Fly", "Volar (WASD + Espacio/Ctrl)", function(on)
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
addSlider("FlySpeed", "Velocidad de vuelo", 20, 120, 10)

local noclipConn
addToggle("Noclip", "Atravesar paredes (noclip)", function(on)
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

addToggle("InfJump", "Salto infinito")
connect(UserInputService.JumpRequest, function()
	if S.InfJump then
		local hum = getHum()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)

local antiAfkConn
addToggle("AntiAFK", "Anti-AFK", function(on)
	if antiAfkConn then antiAfkConn:Disconnect() antiAfkConn = nil end
	if on then
		pcall(function()
			local vu = VirtualUser
			antiAfkConn = LocalPlayer.Idled:Connect(function()
				vu:CaptureController()
				vu:ClickButton2(Vector2.new())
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

-- Visuales -----------------------------------------------------------------
addSection("VISUALES")
local savedLighting = nil
addToggle("Fullbright", "Fullbright (sin oscuridad/niebla)", function(on)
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
addToggle("Zoom", "Zoom de cámara extendido", function(on)
	if on then
		savedZoom = LocalPlayer.CameraMaxZoomDistance
		LocalPlayer.CameraMaxZoomDistance = 1000
	elseif savedZoom then
		LocalPlayer.CameraMaxZoomDistance = savedZoom
	end
end)

local espObjects = {}
local function clearEsp()
	for obj in pairs(espObjects) do
		pcall(function() obj:Destroy() end)
	end
	table.clear(espObjects)
end
addToggle("ESP", "ESP jugadores (nombre + distancia)", function(on)
	clearEsp()
	if not on then return end
	task.spawn(function()
		while S.ESP and gui.Parent do
			local root = getRoot()
			for _, player in ipairs(Players:GetPlayers()) do
				if player ~= LocalPlayer and player.Character then
					local head = player.Character:FindFirstChild("Head")
					local proot = player.Character:FindFirstChild("HumanoidRootPart")
					if head and proot and not player.Character:FindFirstChild("JustiPlayESP") then
						local hl = create("Highlight", {
							Name = "JustiPlayESP",
							FillColor = CONFIG.Accent,
							FillTransparency = 0.65,
							OutlineColor = Color3.new(1, 1, 1),
							DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
						}, player.Character)
						espObjects[hl] = true
						local bill = create("BillboardGui", {
							Name = "JustiPlayESPLabel",
							Size = UDim2.fromOffset(160, 36),
							StudsOffset = Vector3.new(0, 2.6, 0),
							AlwaysOnTop = true,
						}, head)
						espObjects[bill] = true
						create("TextLabel", {
							Name = "Label",
							Size = UDim2.new(1, 0, 1, 0),
							BackgroundTransparency = 1,
							Text = player.DisplayName,
							TextColor3 = Color3.new(1, 1, 1),
							TextStrokeTransparency = 0.4,
							Font = Enum.Font.GothamBold,
							TextSize = 13,
						}, bill)
					end
					if root and proot then
						local bill = head and head:FindFirstChild("JustiPlayESPLabel")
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

local promptOriginals = {}
local promptConn
local function applyInstantPrompt(prompt)
	if promptOriginals[prompt] == nil then
		promptOriginals[prompt] = prompt.HoldDuration
	end
	prompt.HoldDuration = 0
end
addToggle("InstantPrompt", "Interacción instantánea (prompts)", function(on)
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
addToggle("FpsBoost", "Modo FPS (menos sombras/calidad)", function(on)
	local settings = UserSettings():GetService("UserGameSettings")
	if on then
		savedQuality = settings.SavedQualityLevel
		pcall(function() settings.SavedQualityLevel = Enum.SavedQualityLevel.QualityLevel1 end)
		Lighting.GlobalShadows = false
	else
		if savedQuality then
			pcall(function() settings.SavedQualityLevel = savedQuality end)
		end
		Lighting.GlobalShadows = true
	end
end)

-- Viaje --------------------------------------------------------------------
addSection("VIAJE")
local savedCFrame = nil
addButton("Guardar mi posición", function()
	local root = getRoot()
	if root then
		savedCFrame = root.CFrame
		setStatus("Posición guardada.", Color3.fromRGB(130, 255, 170))
	end
end)
addButton("Teleport a mi posición guardada", function()
	local root = getRoot()
	if root and savedCFrame then root.CFrame = savedCFrame end
end)
addButton("Viaje suave (tween) a mi posición", function()
	local root = getRoot()
	if root and savedCFrame then
		local dist = (root.Position - savedCFrame.Position).Magnitude
		tween(root, math.clamp(dist / 50, 0.5, 12), { CFrame = savedCFrame })
	end
end)
addButton("Teleport al spawn", function()
	local root = getRoot()
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation", true)
	if root and spawn then root.CFrame = spawn.CFrame + Vector3.new(0, 4, 0) end
end)
local playerIndex = 0
addButton("Teleport al siguiente jugador", function()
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
addButton("Volver a casa / reset suave", function()
	local hum = getHum()
	if hum then hum.Health = 0 end
end)
addButton("Rejoin (mismo servidor)", function()
	TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
end)
addButton("Server hop (otro servidor)", function()
	TeleportService:Teleport(game.PlaceId, LocalPlayer)
end)

-- Auto por prompts (experimental) ------------------------------------------
addSection("AUTO EXTRA · EXPERIMENTAL")
create("TextLabel", {
	LayoutOrder = layoutOrder + 1,
	Size = UDim2.new(1, 0, 0, 30),
	BackgroundTransparency = 1,
	Text = "Busca prompts por palabras clave y los activa. Si no encuentra el texto exacto del juego, no hará nada.",
	TextColor3 = CONFIG.Muted,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
}, scroll)
layoutOrder += 1

addToggle("AutoClaim", "Auto reclamar (diario/regalos/pase)")
addToggle("AutoBills", "Auto pagar cuentas (bills)")
addToggle("AutoGarden", "Auto jardín (cosechar/regar/plantar)")
addToggle("AutoSnow", "Auto palear nieve")
addToggle("AutoNeeds", "Auto necesidades (comer/dormir/baño)")
addToggle("AutoServe", "Auto servir pedidos (diner)")

local AUTO_KEYWORDS = {
	AutoClaim = { "claim", "daily", "gift", "reward", "bonus", "reclamar", "regalo" },
	AutoBills = { "bill", "pay", "cuenta", "pagar" },
	AutoGarden = { "harvest", "water", "plant", "till", "cosechar", "regar", "plantar" },
	AutoSnow = { "shovel", "snow", "nieve", "palear" },
	AutoNeeds = { "eat", "sleep", "shower", "bath", "toilet", "comer", "dormir", "ducha" },
	AutoServe = { "serve", "deliver order", "tip", "servir", "entregar pedido" },
}
local promptCooldown = {}

local function promptText(prompt)
	return string.lower((prompt.ActionText or "") .. " " .. (prompt.ObjectText or "") .. " " .. prompt.Name)
end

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

		local best, bestDist = nil, math.huge
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("ProximityPrompt") and obj.Enabled and obj.Parent and obj.Parent:IsA("BasePart") then
				if (promptCooldown[obj] or 0) > os.clock() then continue end
				local text = promptText(obj)
				local matches = false
				for _, words in ipairs(active) do
					for _, word in ipairs(words) do
						if string.find(text, word, 1, true) then matches = true break end
					end
					if matches then break end
				end
				if matches then
					local dist = (root.Position - obj.Parent.Position).Magnitude
					if dist < bestDist and dist < 400 then
						best, bestDist = obj, dist
					end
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

-- Sesión -------------------------------------------------------------------
addSection("SESIÓN")
addButton("Detener todos los extras", function()
	for key, setter in pairs(toggleSetters) do
		if type(S[key]) == "boolean" and S[key] then setter(false, true) end
	end
	setStatus("Extras detenidos.")
end)

local CONFIG_FILE = "justiplay_roburbia_extras.json"
addButton("Guardar configuración", function()
	if type(writefile) ~= "function" then
		setStatus("Este entorno no permite guardar archivos.", Color3.fromRGB(255, 120, 120))
		return
	end
	writefile(CONFIG_FILE, HttpService:JSONEncode(S))
	setStatus("Configuración guardada.", Color3.fromRGB(130, 255, 170))
end)
addButton("Cargar configuración guardada", function()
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

-- Telemetría genérica: leaderstats / atributos / valores conocidos
task.spawn(function()
	local wanted = { "coins", "money", "cash", "level", "xp", "hunger", "energy", "hygiene", "bladder", "fun", "comfort", "mood" }
	while gui.Parent do
		local found = {}
		local function scan(container)
			if not container then return end
			for _, obj in ipairs(container:GetDescendants()) do
				if obj:IsA("ValueBase") then
					local name = string.lower(obj.Name)
					for _, w in ipairs(wanted) do
						if string.find(name, w, 1, true) then
							table.insert(found, obj.Name .. ": " .. tostring(obj.Value))
							break
						end
					end
				end
			end
			for name, value in pairs(container:GetAttributes()) do
				local lower = string.lower(name)
				for _, w in ipairs(wanted) do
					if string.find(lower, w, 1, true) then
						table.insert(found, name .. ": " .. tostring(value))
						break
					end
				end
			end
		end
		scan(LocalPlayer:FindFirstChild("leaderstats"))
		scan(LocalPlayer)
		if #found > 0 then
			telemetry.Text = "Telemetría · " .. table.concat(found, "  ·  ", 1, math.min(#found, 6))
		else
			telemetry.Text = "Telemetría: el juego no expone monedas/nivel/necesidades con nombres detectables."
		end
		task.wait(2)
	end
end)

for _, obj in ipairs(extrasPanel:GetDescendants()) do
	if obj:IsA("GuiObject") then obj.ZIndex = 100000 end
end
extrasPanel.ZIndex = 100000
extrasBtn.ZIndex = 100000

cleanupExtras = function()
	for key, setter in pairs(toggleSetters) do
		if type(S[key]) == "boolean" and S[key] then
			pcall(setter, false, true)
		end
	end
	stopFly()
	clearEsp()
end


--// Loader: misma idea que el original, con estado y errores claros --------
local loading = false

local function fetchWinner()
	local winner, winnerUrl = nil, nil
	local launched, finished = 0, 0
	local t0 = os.clock()

	while not winner and (os.clock() - t0) < CONFIG.Timeout do
		if launched < #CONFIG.Urls
			and (launched == 0 or finished >= launched or (os.clock() - t0) >= launched * CONFIG.Stagger) then
			launched += 1
			local url = CONFIG.Urls[launched]
			local index = launched
			setStatus(string.format("Probando espejo %d de %d…", index, #CONFIG.Urls))
			setProgress(0.15 + 0.55 * (index / #CONFIG.Urls))
			task.spawn(function()
				local ok, source = pcall(function()
					return game:HttpGet(url)
				end)
				if ok and type(source) == "string" and #source > 200
					and not string.find(string.lower(string.sub(source, 1, 256)), "rate limit", 1, true) then
					if not winner then
						winner, winnerUrl = source, url
					end
				end
				finished += 1
			end)
		end
		if launched >= #CONFIG.Urls and finished >= launched then
			break
		end
		task.wait(0.05)
	end

	return winner, winnerUrl
end

local function load()
	if loading then return end
	loading = true
	loadBtn.Text = "Cargando…"
	loadBtn.Active = false
	setProgress(0.1)
	guisBeforeLoad = snapshotGuis()

	local source, url = fetchWinner()

	if not source then
		loading = false
		loadBtn.Text = "Reintentar"
		loadBtn.Active = true
		setProgress(0)
		setStatus("No respondió ningún espejo en " .. CONFIG.Timeout .. " s. Revisa tu conexión y reintenta.",
			Color3.fromRGB(255, 120, 120))
		return
	end

	setStatus("Descargado. Ejecutando…")
	setProgress(0.85)

	local chunk, compileErr = loadstring(source)
	if not chunk then
		loading = false
		loadBtn.Text = "Reintentar"
		loadBtn.Active = true
		setProgress(0)
		setStatus("El código descargado no compiló: " .. tostring(compileErr),
			Color3.fromRGB(255, 120, 120))
		return
	end

	local ok, runErr = pcall(chunk)
	loading = false
	loadBtn.Active = true

	if not ok then
		loadBtn.Text = "Reintentar"
		setProgress(0)
		setStatus("Error al ejecutar: " .. tostring(runErr), Color3.fromRGB(255, 120, 120))
		return
	end

	refreshLoadedGuis()
	loadBtn.Text = "Cargar de nuevo"
	setProgress(1)
	setStatus("¡Listo! Cargado correctamente. Me minimizo al círculo; la X cierra todo.",
		Color3.fromRGB(130, 255, 170))
	task.wait(1.1)
	if gui.Parent then
		minimize()
	end
end

connect(loadBtn.MouseButton1Click, function()
	task.spawn(load)
end)

if CONFIG.AutoLoad then
	task.delay(0.5, load)
end
