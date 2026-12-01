--[[
	Monetization: Game Pass / Developer Product の定義。

	ID は Creator Dashboard（ゲーム → 収益化 → パス / 開発者製品）で作成して書き込む。
	id = 0 の商品は、本番では「Coming soon!」、Studio では購入のシミュレーションになる。
	価格を変えたときは priceLabel（ショップの表示）も合わせて書き換える。
]]

local Monetization = {
	-- 永続パス（一度買えばずっと有効）
	GamePasses = {
		DailyX2 = {
			id = 2107204413,
			name = "2x Daily Coins",
			description = "Double Drop Coins from daily login bonuses",
			priceLabel = "R$ 99",
		},
		AimGuide = {
			id = 2105248421,
			name = "Aim Guide",
			description = "See the predicted path of your coin on the deck",
			priceLabel = "R$ 149",
		},
	},

	-- 都度消費アイテム（何回でも買える）
	Products = {
		Tokens10 = {
			id = 3738028096,
			name = "10 Drop Coins",
			description = "+10 Drop Coins",
			priceLabel = "R$ 25",
			tokens = 10,
		},
		Tokens50 = {
			id = 3738028209,
			name = "50 Drop Coins",
			description = "+50 Drop Coins (best value)",
			priceLabel = "R$ 99",
			tokens = 50,
		},
		GoldCoin = {
			id = 3738028268,
			name = "Giant Gold Coin",
			description = "3x bigger coin - easier to land, 3x rewards",
			priceLabel = "R$ 49",
			goldCoins = 1,
		},
	},

	-- パスの効果量
	DailyPassMultiplier = 2,

	-- 店の並び順
	PassOrder = { "DailyX2", "AimGuide" },
	ProductOrder = { "Tokens10", "Tokens50", "GoldCoin" },
}

return Monetization
