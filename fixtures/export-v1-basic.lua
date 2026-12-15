
AuctioniserDB = {
	["schemaVersion"] = 1,
	["addonVersion"] = "0.1.0",
	["exportedAt"] = 1765800000,
	["client"] = {
		["interfaceVersion"] = 0,
		["build"] = "fixture",
		["locale"] = "enGB",
	},
	["characters"] = {
		["Thandrel-Stonemere"] = {
			["name"] = "Thandrel",
			["realm"] = "Stonemere",
			["faction"] = "Alliance",
			["class"] = "MAGE",
			["level"] = 60,
			["money"] = 1234567,
			["updatedAt"] = 1765800000,
			["locations"] = {
				["bags"] = {
					["updatedAt"] = 1765800000,
					["items"] = {
						{
							["itemKey"] = "2589",
							["count"] = 20,
							["bound"] = false,
						}, -- [1]
						{
							["itemKey"] = "2589",
							["count"] = 7,
							["bound"] = false,
						}, -- [2]
						{
							["itemKey"] = "15215:1027",
							["count"] = 1,
							["bound"] = false,
						}, -- [3]
						{
							["itemKey"] = "6948",
							["count"] = 1,
							["bound"] = true,
						}, -- [4]
						{
							["itemKey"] = "14047",
							["count"] = 15,
							["bound"] = false,
						}, -- [5]
					},
				},
				["bank"] = {
					["updatedAt"] = 1765700000,
					["items"] = {
						{
							["itemKey"] = "14047",
							["count"] = 20,
							["bound"] = false,
						}, -- [1]
						{
							["itemKey"] = "8846",
							["count"] = 12,
							["bound"] = false,
						}, -- [2]
					},
				},
			},
			["auctions"] = {
				["updatedAt"] = 1765790000,
				["items"] = {
					{
						["itemKey"] = "8846",
						["count"] = 5,
						["buyout"] = 6000,
						["bid"] = 5000,
						["timeLeft"] = 3,
					}, -- [1]
				},
			},
		},
		["Mulebank-Stonemere"] = {
			["name"] = "Mulebank",
			["realm"] = "Stonemere",
			["faction"] = "Alliance",
			["class"] = "WARRIOR",
			["level"] = 5,
			["money"] = 5000,
			["updatedAt"] = 1765600000,
			["locations"] = {
				["bags"] = {
					["updatedAt"] = 1765600000,
					["items"] = {
					},
				},
				["bank"] = {
					["updatedAt"] = 1765600000,
					["items"] = {
						{
							["itemKey"] = "2589",
							["count"] = 20,
							["bound"] = false,
						}, -- [1]
						{
							["itemKey"] = "14047",
							["count"] = 20,
							["bound"] = false,
						}, -- [2]
					},
				},
				["mail"] = {
					["updatedAt"] = 1765600000,
					["items"] = {
						{
							["itemKey"] = "8846",
							["count"] = 3,
							["bound"] = false,
						}, -- [1]
					},
				},
			},
		},
	},
	["items"] = {
		["2589"] = {
			["name"] = "Linen Cloth",
			["quality"] = 1,
			["itemLevel"] = 5,
			["requiredLevel"] = 0,
			["classID"] = 7,
			["subclassID"] = 5,
			["maxStack"] = 20,
			["vendorPrice"] = 13,
			["bindType"] = 0,
			["icon"] = 132889,
		},
		["14047"] = {
			["name"] = "Runecloth",
			["quality"] = 1,
			["itemLevel"] = 50,
			["requiredLevel"] = 0,
			["classID"] = 7,
			["subclassID"] = 5,
			["maxStack"] = 20,
			["vendorPrice"] = 400,
			["bindType"] = 0,
			["icon"] = 132903,
		},
		["8846"] = {
			["name"] = "Gromsblood",
			["quality"] = 1,
			["itemLevel"] = 45,
			["requiredLevel"] = 0,
			["classID"] = 7,
			["subclassID"] = 9,
			["maxStack"] = 20,
			["vendorPrice"] = 250,
			["bindType"] = 0,
			["icon"] = 134197,
		},
		["15215:1027"] = {
			["name"] = "Mighty Rod of the Owl",
			["quality"] = 2,
			["itemLevel"] = 58,
			["requiredLevel"] = 53,
			["classID"] = 2,
			["subclassID"] = 19,
			["maxStack"] = 1,
			["vendorPrice"] = 9847,
			["bindType"] = 2,
			["icon"] = 135474,
		},
		["6948"] = {
			["name"] = "Hearthstone",
			["quality"] = 1,
			["itemLevel"] = 1,
			["requiredLevel"] = 0,
			["classID"] = 15,
			["subclassID"] = 0,
			["maxStack"] = 1,
			["bindType"] = 1,
			["icon"] = 134414,
		},
	},
	["market"] = {
		["auctioneer"] = {
			["Stonemere-Alliance"] = {
				["addonVersion"] = "fixture",
				["lastScanAt"] = 1765790000,
				["prices"] = {
					["2589"] = {
						["marketValue"] = 210,
						["seenCount"] = 340,
						["current"] = {
							["minBuyout"] = 180,
							["numAuctions"] = 12,
							["quantity"] = 240,
						},
					},
					["14047"] = {
						["marketValue"] = 1850,
						["seenCount"] = 1210,
						["current"] = {
							["minBuyout"] = 1795,
							["numAuctions"] = 40,
							["quantity"] = 800,
						},
					},
					["8846"] = {
						["marketValue"] = 1520,
						["seenCount"] = 95,
					},
					["15215:1027"] = {
						["marketValue"] = 145000,
						["seenCount"] = 4,
						["current"] = {
							["minBuyout"] = 139900,
							["numAuctions"] = 1,
							["quantity"] = 1,
						},
					},
				},
			},
		},
	},
}
