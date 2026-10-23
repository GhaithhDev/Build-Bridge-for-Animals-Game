--[[
	RebirthService

	A rebirth trades the player's Cash for a permanent pet income multiplier.
	Each one needs the player to be holding that rebirth's CashRequired
	(RebirthConfig), then resets Cash back to a new player's and counts up
	PlayerData.Rebirths. AnimalsService.GetAnimalMoneyPerSecond reads
	GetCashMultiplier, so the bonus applies everywhere pet income does.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local RebirthConfig = require(ReplicatedStorage.Shared.Configs.RebirthConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local Template = require(ServerScriptService.Server.Data.Template)
local CurrencyService -- injected in Start

local RebirthService = {}

function RebirthService.GetCashMultiplier(player: Player): number
	return RebirthConfig.GetMultiplier(DataManager.Get(player, "Rebirths") or 0)
end

local function OnRequestRebirth(player: Player): boolean
	if not DataManager.GetData(player) then
		return false
	end

	local rebirths = DataManager.Get(player, "Rebirths") or 0
	local nextTier = RebirthConfig.GetNext(rebirths)
	if not nextTier then
		Notify.Send(player, "error", "You've reached the max rebirth!")
		return false
	end

	local cash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
	if not BigNumber.IsGreaterOrEqual(cash, BigNumber.New(nextTier.CashRequired)) then
		Notify.Send(player, "error", `Reach ${NumberFormat.Format(nextTier.CashRequired)} Cash to rebirth!`)
		return false
	end

	DataManager.Set(player, "Rebirths", rebirths + 1)
	-- A copy, so the player's data never shares Template's own table.
	local startingCash = BigNumber.FromAny(Template.Cash)
	CurrencyService.Set(player, BigNumber.FromParts(startingCash.mantissa, startingCash.exponent))

	Notify.Send(player, "success", `Rebirthed! Pet Cash is now x{nextTier.Multiplier}`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

function RebirthService.Start(Services)
	CurrencyService = Services.CurrencyService

	Net:Handle(RemoteConfig.Rebirth.RequestRebirth.Name, OnRequestRebirth)
end

return RebirthService
