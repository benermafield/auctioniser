-- Hand-written fixture: a second WoW account (different SavedVariables file).
-- Contains an older copy of Thandrel (should lose to export-v1-basic.lua when merged)
-- and a character on another realm.
AuctioniserDB = {
	["schemaVersion"] = 1,
	["addonVersion"] = "0.1.0",
	["exportedAt"] = 1765500000,
	["characters"] = {
		["Thandrel-Stonemere"] = {
			["name"] = "Thandrel",
			["realm"] = "Stonemere",
			["faction"] = "Alliance",
			["class"] = "MAGE",
			["level"] = 58,
			["money"] = 900000,
			["updatedAt"] = 1765500000,
			["locations"] = {
				["bags"] = {
					["updatedAt"] = 1765500000,
					["items"] = {
						{
							["itemKey"] = "2589",
							["count"] = 3,
							["bound"] = false,
						}, -- [1]
					},
				},
			},
		},
		["Vexa-Ashfall"] = {
			["name"] = "Vexa",
			["realm"] = "Ashfall",
			["faction"] = "Horde",
			["class"] = "ROGUE",
			["level"] = 42,
			["money"] = 250000,
			["updatedAt"] = 1765500000,
			["locations"] = {
				["bags"] = {
					["updatedAt"] = 1765500000,
					["items"] = {
						{
							["itemKey"] = "4338",
							["count"] = 18,
							["bound"] = false,
						}, -- [1]
					},
				},
			},
		},
	},
	["items"] = {
		["4338"] = {
			["name"] = "Mageweave Cloth",
			["quality"] = 1,
			["itemLevel"] = 40,
			["requiredLevel"] = 0,
			["classID"] = 7,
			["subclassID"] = 5,
			["maxStack"] = 20,
			["vendorPrice"] = 250,
			["bindType"] = 0,
		},
		["2589"] = {
			["name"] = "Linen Cloth (old name)",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 13,
		},
	},
	["market"] = {
		["auctioneer"] = {
			["Ashfall-Horde"] = {
				["lastScanAt"] = 1765490000,
				["prices"] = {
					["4338"] = {
						["marketValue"] = 1100,
						["seenCount"] = 300,
					},
				},
			},
		},
	},
}
