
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
		["13468"] = {
			["name"] = "Black Lotus",
			["quality"] = 2,
			["itemLevel"] = 60,
			["classID"] = 7,
			["subclassID"] = 9,
			["maxStack"] = 20,
			["vendorPrice"] = 1000,
		},
		["12363"] = {
			["name"] = "Arcane Crystal",
			["quality"] = 2,
		},
		["4234"] = {
			["name"] = "Heavy Leather",
			["quality"] = 1,
			["classID"] = 7,
			["subclassID"] = 6,
			["maxStack"] = 20,
			["vendorPrice"] = 60,
		},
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
		["auctionator"] = {
			["Stonemere-Alliance"] = {
				["addonVersion"] = "fixture",
				["collectedAt"] = 1765799000,
				["scanDay0"] = 1420070400,
				-- An Auctionator Full Scan: every listing, summarised per item (cheapest first).
				["listings"] = {
					["scannedAt"] = 1765798700,
					["auctions"] = 106,
					["items"] = {
						["4234"] = {
							["ladder"] = "40:15:1,150:40:4",
							["quantity"] = 55,
							["auctions"] = 5,
							["sellers"] = 3,
						},
						["14047"] = {
							["ladder"] = "1450:20:1,1500:40:2,1600:20:1,1795:60:3,1800:100:5,1850:200:6",
							["quantity"] = 440,
							["auctions"] = 18,
							["sellers"] = 14,
							["history"] = "4001:1795:420,4000:1820:380,3999:1760:450,3998:1850:400,3997:1800:390,3996:1790:410,3995:1810:430,3994:1770:370,3993:1830:400,3992:1800:420",
						},
						["8846"] = {
							["ladder"] = "1100:30:3,1200:30:3,1480:40:6,1520:60:8,1600:80:9",
							["quantity"] = 240,
							["auctions"] = 29,
							["sellers"] = 12,
							["history"] = "4001:1500:120,4000:1520:90,3999:1480:150,3998:1550:100,3997:1490:130,3996:1510:95,3995:1470:140,3994:1530:110,3993:1500:125,3992:1490:105",
						},
						["2589"] = {
							["ladder"] = "100:100:5,120:200:8,190:200:10,200:300:12",
							["quantity"] = 800,
							["auctions"] = 35,
							["sellers"] = 18,
							["history"] = "4001:190:300,4000:200:420,3999:210:350,3998:195:280,3997:205:410,3996:200:330,3995:185:300,3994:200:380,3993:215:340,3992:200:360",
						},
						["13468"] = {
							["ladder"] = "62000:1:1,70000:2:2,96000:3:2,98000:5:3,105000:10:4",
							["quantity"] = 21,
							["auctions"] = 12,
							["sellers"] = 6,
							["history"] = "4001:96000:6,4000:94000:4,3999:98000:7,3998:92000:5,3997:95000:6,3996:97000:8,3995:93000:5,3994:95000:6",
						},
						["12363"] = {
							["ladder"] = "60000:2:2,88000:3:2,95000:6:3",
							["quantity"] = 11,
							["auctions"] = 7,
							["sellers"] = 4,
							["history"] = "4001:90000:9,4000:91000:12,3999:88000:8,3998:92000:11,3997:89000:10,3996:90000:9,3995:87000:13",
						},
					},
				},
				["prices"] = {
					["2589"] = {
						["minBuyout"] = 180,
						["ageDays"] = 0,
					},
					["14047"] = {
						["minBuyout"] = 1795,
						["ageDays"] = 1,
						["history"] = "4000:1795:420,3999:1820:380,3998:1760:450",
					},
					["8846"] = {
						["minBuyout"] = 1520,
						["ageDays"] = 6,
					},
					["15215:1027"] = {
						["minBuyout"] = 139900,
						["ageDays"] = 3,
						["exact"] = false,
					},
				},
			},
		},
	},
}
