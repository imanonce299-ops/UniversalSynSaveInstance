--!strict

local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")

local toolbar = plugin:CreateToolbar("Instance Export")
local exportButton = toolbar:CreateButton(
	"ExportSelection",
	"Save the selected objects to a local Roblox model file",
	"",
	"Export Selection"
)
exportButton.ClickableWhenViewportHidden = true

local exportInProgress = false

local function suggestedFileName(selection: { Instance }): string
	if #selection ~= 1 then
		return "Roblox Selection"
	end

	local name = selection[1].Name:gsub('[<>:"/\\|?*%c]', "_")
	name = name:gsub("^%s+", ""):gsub("[%.%s]+$", "")
	if name == "" then
		return "Roblox Selection"
	end
	return name .. " Model"
end

local function exportSelection()
	if exportInProgress then
		return
	end
	if not RunService:IsEdit() then
		warn("Instance Export: Stop the playtest before exporting.")
		return
	end

	local selection = Selection:Get()
	if #selection == 0 then
		warn("Instance Export: Select an object in Explorer first.")
		return
	end

	exportInProgress = true
	local ok, saved = pcall(function()
		return plugin:PromptSaveSelectionAsync(suggestedFileName(selection))
	end)
	exportInProgress = false

	if not ok then
		warn("Instance Export: Could not save the selection: " .. tostring(saved))
	elseif saved then
		print("Instance Export: Saved the selection.")
	end
end

exportButton.Click:Connect(exportSelection)
