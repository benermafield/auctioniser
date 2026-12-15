AuctioniserDB = {
	["schemaVersion"] = 1,
	["addonVersion"] = "fixture",
	["exportedAt"] = 1765800600,
	["characters"] = {
		["Korga-Duskmoor"] = {
			["name"] = "Korga",
			["realm"] = "Duskmoor",
			["faction"] = "Horde",
			["class"] = "SHAMAN",
			["level"] = 52,
			["money"] = 400000,
			["updatedAt"] = 1765800600,
			["locations"] = {
				["bags"] = {
					["updatedAt"] = 1765800600,
					["items"] = {
						{
							["itemKey"] = "3820",
							["count"] = 20,
							["bound"] = false,
						}, -- [1]
						{
							["itemKey"] = "6948",
							["count"] = 1,
							["bound"] = true,
						}, -- [2]
					},
				},
			},
			["auctions"] = {
				["updatedAt"] = 1765800000,
				["items"] = {
					{
						["itemKey"] = "3820",
						["count"] = 10,
						["buyout"] = 42000,
						["bid"] = 40000,
						["timeLeft"] = 3,
					}, -- [1]
				},
			},
		},
		-- A bank alt on the same realm and faction: what it holds counts towards "already held".
		["Zubi-Duskmoor"] = {
			["name"] = "Zubi",
			["realm"] = "Duskmoor",
			["faction"] = "Horde",
			["class"] = "WARRIOR",
			["level"] = 1,
			["money"] = 1200,
			["updatedAt"] = 1765700000,
			["locations"] = {
				["bank"] = {
					["updatedAt"] = 1765700000,
					["items"] = {
						{
							["itemKey"] = "3820",
							["count"] = 20,
							["bound"] = false,
						}, -- [1]
						{
							["itemKey"] = "2447",
							["count"] = 5,
							["bound"] = false,
						}, -- [2]
					},
				},
			},
		},
		-- Other faction on the same realm: never counted for Korga.
		["Pell-Duskmoor"] = {
			["name"] = "Pell",
			["realm"] = "Duskmoor",
			["faction"] = "Alliance",
			["class"] = "PRIEST",
			["level"] = 30,
			["money"] = 90000,
			["updatedAt"] = 1765700000,
			["locations"] = {
				["bags"] = {
					["updatedAt"] = 1765700000,
					["items"] = {
						{
							["itemKey"] = "785",
							["count"] = 200,
							["bound"] = false,
						}, -- [1]
					},
				},
			},
		},
	},
	["items"] = {
		["2447"] = {
			["name"] = "Peacebloom",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 10,
		},
		["765"] = {
			["name"] = "Silverleaf",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 5,
		},
		["785"] = {
			["name"] = "Mageroyal",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 25,
		},
		["3820"] = {
			["name"] = "Stranglekelp",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 20,
		},
		["2453"] = {
			["name"] = "Bruiseweed",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 10,
		},
		["3355"] = {
			["name"] = "Wild Steelbloom",
			["quality"] = 1,
		},
		["8831"] = {
			["name"] = "Purple Lotus",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 300,
		},
		["4306"] = {
			["name"] = "Silk Cloth",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 150,
		},
		["2449"] = {
			["name"] = "Earthroot",
			["quality"] = 1,
			["maxStack"] = 20,
			["vendorPrice"] = 5,
		},
		["6948"] = {
			["name"] = "Hearthstone",
			["quality"] = 1,
			["maxStack"] = 1,
		},
	},
	["market"] = {
		["auctionator"] = {
			-- Prices only, no Full Scan here.
			["Duskmoor-Horde"] = {
				["addonVersion"] = "fixture",
				["collectedAt"] = 1765800500,
				["scanDay0"] = 1420070400,
				["prices"] = {
					["3820"] = {
						["minBuyout"] = 4000,
						["ageDays"] = 0,
					},
				},
			},
			-- The goblin-town auction house (15% cut). No scanDay0 or collectedAt: history days are
			-- placed relative to the scan time.
			["Duskmoor-Neutral"] = {
				["listings"] = {
					["scannedAt"] = 1765800000,
					["auctions"] = 64,
					["items"] = {
						-- Only the cheapest levels were kept (12 in total): don't plan past the last kept one.
						["2447"] = {
							["ladder"] = "2000:10:1,2500:10:1,6000:5:1",
							["quantity"] = 90,
							["auctions"] = 12,
							["levels"] = 12,
							["sellers"] = 5,
							["history"] = "120:6000:200,119:6200:180,118:5800:220,117:6100:190,116:6000:210,115:5900:200,114:6300:170",
						},
						-- Swings wildly from day to day.
						["765"] = {
							["ladder"] = "1500:10:2,5000:10:1",
							["quantity"] = 20,
							["auctions"] = 3,
							["sellers"] = 2,
							["history"] = "120:3000:50,119:8000:40,118:2500:60,117:9000:30,116:4000:55,115:8500:35,114:3000:50,113:7000:40",
						},
						-- Two days of history: market value guessed from the listings.
						["785"] = {
							["ladder"] = "3000:5:1,9000:20:3,9500:20:2",
							["quantity"] = 45,
							["auctions"] = 6,
							["sellers"] = 3,
							["history"] = "120:5000:30,119:5200:25",
						},
						-- Plenty held already (bags, alt's bank, on the AH) and slow to sell.
						["3820"] = {
							["ladder"] = "2500:20:2,3800:10:1,4200:30:3",
							["quantity"] = 60,
							["auctions"] = 6,
							["sellers"] = 4,
							["own"] = 10,
							["history"] = "120:4000:100,119:4100:98,118:3900:101,117:4000:99,116:4050:100,115:3950:102,114:4000:100,113:4000:99",
						},
						-- No history in the scan: falls back to the price history below.
						["2453"] = {
							["ladder"] = "1000:15:1,3900:10:1",
							["quantity"] = 25,
							["auctions"] = 2,
							["sellers"] = 2,
						},
						-- Vendor price unknown, no listed quantities in the history.
						["3355"] = {
							["ladder"] = "7000:4:1,12100:6:2",
							["quantity"] = 10,
							["auctions"] = 3,
							["sellers"] = 2,
							["history"] = "120:12000,119:12500,118:11800,117:12200,116:12000",
						},
						-- Too much for a 40g character.
						["8831"] = {
							["ladder"] = "15000:20:4,31000:10:2",
							["quantity"] = 30,
							["auctions"] = 6,
							["sellers"] = 3,
							["history"] = "120:30000:30,119:29500:25,118:30500:35,117:30000:30,116:29800:28,115:30200:33,114:30000:30",
						},
						-- Below the vendor price: a vendor flip, too little profit for an AH flip.
						["4306"] = {
							["ladder"] = "100:20:2,400:40:5",
							["quantity"] = 60,
							["auctions"] = 7,
							["sellers"] = 5,
						},
						-- Only our own and bid-only auctions.
						["2449"] = {
							["quantity"] = 0,
							["auctions"] = 0,
							["own"] = 5,
						},
					},
				},
				["prices"] = {
					["2453"] = {
						["minBuyout"] = 4000,
						["ageDays"] = 0,
						["history"] = "120:4000:60,119:4100:55,118:3950:70,117:4000:50,116:4050:65",
					},
				},
			},
		},
	},
}
