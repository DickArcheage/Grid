-- Grid - a resolution-aware screen alignment overlay for ArcheAge Classic.

local api = require("api")

local GridAddon = {
	name = "Grid",
	author = "Dick",
	version = "1.1",
	desc = "Grid to perfect your UI"
}

local SETTINGS_FILE = "Grid_settings.lua"
local settings
local overlay
local settingsWindow
local showGridCheckbox
local verticalLines = {}
local horizontalLines = {}
local lastWidth, lastHeight, lastScale
local updateTimer = 0
local UPDATE_INTERVAL = 500
local DIVISIONS = 20

local function getUIScale()
	local scale = api.Interface:GetUIScale()
	if type(scale) ~= "number" or scale <= 0 then return 1 end
	return scale
end

-- Keep the checkbox state in a small private addon data file. This avoids
-- depending on the shared addon_settings file during UI or addon reloads.
local function saveGridSetting()
	if settings == nil then return end
	pcall(function()
		api.File:Write(SETTINGS_FILE, { showGrid = settings.showGrid == true })
	end)
end

local function loadGridSetting()
	local ok, saved = pcall(function() return api.File:Read(SETTINGS_FILE) end)
	if ok and type(saved) == "table" and type(saved.showGrid) == "boolean" then
		settings.showGrid = saved.showGrid
	elseif type(settings.showGrid) ~= "boolean" then
		settings.showGrid = true
	end
	-- Seed the private save on first install and preserve a prior saved value.
	saveGridSetting()
end

local function screenUIUnits()
	local scale = getUIScale()
	local width = api.Interface:GetScreenWidth()
	local height = api.Interface:GetScreenHeight()
	if type(width) ~= "number" or width <= 0 then width = 1920 end
	if type(height) ~= "number" or height <= 0 then height = 1080 end
	return width / scale, height / scale, scale
end

local function makeLine(color, alpha)
	local line = overlay:CreateColorDrawable(color, color, color, alpha, "overlay")
	line:Show(true)
	return line
end

local function getLine(lineList, index)
	local line = lineList[index]
	if line == nil then
		line = makeLine(0.80, 0.34)
		lineList[index] = line
	end
	line:Show(true)
	return line
end

local function layoutGrid()
	if overlay == nil then return end
	local width, height, scale = screenUIUnits()
	local physicalWidth = api.Interface:GetScreenWidth()
	local physicalHeight = api.Interface:GetScreenHeight()
	if physicalWidth == lastWidth and physicalHeight == lastHeight and scale == lastScale then return end
	lastWidth, lastHeight, lastScale = physicalWidth, physicalHeight, scale

	-- Use one square cell size based on the shorter screen dimension. Center the
	-- whole-cell grid so every cell remains square at any aspect ratio. One-device-
	-- pixel strokes remain crisp at each UI scale.
	local thickness = 1 / scale
	local cellSize = math.min(width, height) / DIVISIONS
	local columns = math.max(1, math.floor(width / cellSize))
	local rows = math.max(1, math.floor(height / cellSize))
	local gridWidth, gridHeight = columns * cellSize, rows * cellSize
	local startX, startY = (width - gridWidth) / 2, (height - gridHeight) / 2
	overlay:SetExtent(width, height)

	for i = 1, columns - 1 do
		local major = (i == math.floor(columns / 2))
		local alpha = major and 0.62 or 0.34
		local vertical = getLine(verticalLines, i)
		vertical:SetExtent(thickness, gridHeight)
		vertical:RemoveAllAnchors()
		vertical:AddAnchor("TOPLEFT", overlay, startX + cellSize * i - thickness / 2, startY)
		vertical:SetColor(1, 1, 1, alpha)
	end
	for i = columns, #verticalLines do verticalLines[i]:Show(false) end

	for i = 1, rows - 1 do
		local major = (i == math.floor(rows / 2))
		local alpha = major and 0.62 or 0.34
		local horizontal = getLine(horizontalLines, i)
		horizontal:SetExtent(gridWidth, thickness)
		horizontal:RemoveAllAnchors()
		horizontal:AddAnchor("TOPLEFT", overlay, startX, startY + cellSize * i - thickness / 2)
		horizontal:SetColor(1, 1, 1, alpha)
	end
	for i = rows, #horizontalLines do horizontalLines[i]:Show(false) end
end

local function createOverlay()
	overlay = api.Interface:CreateEmptyWindow("gridScreenOverlay", "UIParent")
	local width, height = screenUIUnits()
	overlay:SetExtent(width, height)
	overlay:AddAnchor("TOPLEFT", "UIParent", "TOPLEFT", 0, 0)
	pcall(function() overlay:Clickable(false) end)
	pcall(function() overlay:EnablePick(false) end)

	-- Lines are created on demand using the active screen geometry.
	overlay:Show(settings.showGrid)
	layoutGrid()
end

local function createCheckbox(parent)
	local checkbox = api.Interface:CreateWidget("checkbutton", "gridShowGridCheckbox", parent)
	checkbox:SetExtent(18, 17)
	checkbox:AddAnchor("TOPLEFT", parent, 40, 66)

	local function checkboxBackground(x, y)
		local drawable = checkbox:CreateImageDrawable("ui/button/check_button.dds", "background")
		drawable:SetExtent(18, 17)
		drawable:AddAnchor("CENTER", checkbox, 0, 0)
		drawable:SetCoords(x, y, 18, 17)
		return drawable
	end
	checkbox:SetNormalBackground(checkboxBackground(0, 0))
	checkbox:SetHighlightBackground(checkboxBackground(0, 0))
	checkbox:SetPushedBackground(checkboxBackground(0, 0))
	checkbox:SetDisabledBackground(checkboxBackground(0, 17))
	checkbox:SetCheckedBackground(checkboxBackground(18, 0))
	checkbox:SetDisabledCheckedBackground(checkboxBackground(18, 17))

	local label = parent:CreateChildWidget("label", "gridShowGridLabel", 0, true)
	label:SetText("Show Grid")
	label:AddAnchor("LEFT", checkbox, "RIGHT", 8, 0)
	label.style:SetFontSize(13)
	label.style:SetColor(0, 0, 0, 1)
	label.style:SetAlign(ALIGN.LEFT)
	return checkbox
end

local function applyGridVisibility(visible)
	settings.showGrid = visible and true or false
	if overlay ~= nil then overlay:Show(settings.showGrid) end
	saveGridSetting()
	api.Log:Info(settings.showGrid and "Grid: Enabled" or "Grid: Disabled")
end

local function createSettingsWindow()
	settingsWindow = api.Interface:CreateWindow("gridSettings", "Grid Settings")
	settingsWindow:SetExtent(300, 125)
	settingsWindow:AddAnchor("CENTER", "UIParent", 0, 0)
	settingsWindow:Show(false)

	showGridCheckbox = createCheckbox(settingsWindow)
	showGridCheckbox:SetChecked(settings.showGrid)
	function showGridCheckbox:OnCheckChanged()
		applyGridVisibility(self:GetChecked())
	end
	showGridCheckbox:SetHandler("OnCheckChanged", showGridCheckbox.OnCheckChanged)
end

local function onSettingToggle()
	if settingsWindow == nil then return end
	showGridCheckbox:SetChecked(settings.showGrid)
	settingsWindow:Show(not settingsWindow:IsVisible())
end

local function onUpdate(dt)
	updateTimer = updateTimer + (tonumber(dt) or 0)
	if updateTimer < UPDATE_INTERVAL then return end
	updateTimer = 0
	layoutGrid()
end

local function onLoad()
	settings = api.GetSettings("grid")
	loadGridSetting()
	createOverlay()
	createSettingsWindow()
	api.On("UPDATE", onUpdate)
	api.On("UI_RELOADED", function()
		lastWidth, lastHeight, lastScale = nil, nil, nil
		layoutGrid()
	end)
end

local function onUnload()
	api.On("UPDATE", function() return end)
	saveGridSetting()
	if settingsWindow ~= nil then
		pcall(function() settingsWindow:Show(false) end)
		pcall(function() api.Interface:Free(settingsWindow) end)
		settingsWindow = nil
		showGridCheckbox = nil
	end
	if overlay ~= nil then
		pcall(function() overlay:Show(false) end)
		pcall(function() api.Interface:Free(overlay) end)
		overlay = nil
	end
	verticalLines = {}
	horizontalLines = {}
end

GridAddon.OnLoad = onLoad
GridAddon.OnUnload = onUnload
GridAddon.OnSettingToggle = onSettingToggle

return GridAddon
