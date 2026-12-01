# AQUA COIN DROP: JACKPOT TANK

巨大水槽コイン落とし＆アクアリウム（Roblox / Rojo）。共通ルールは `D:\RobloxProjects\CLAUDE.md`。

## 遊び方
1. 地上のスポーン → 光る「UP TO DECK」パッド（または画面下の GO TO DECK）で水槽のてっぺんの投下デッキへ
2. 水面をクリック / タップすると、投下コインを 1 枚使ってその位置に投げ入れる
3. 0.5 秒後に地上の観覧エリアへ自動ワープし、カメラが自分のコインを追いかける
4. コインは約 15〜25 秒かけて、ゆらゆら（sin 波）・水流リング・×2 分裂プリズムの影響を受けながら沈む
5. 底を動く皿に入ると、底に沈んでいる全コイン（JACKPOT）を総取り
   - シルバー皿 ×1 / ゴールド皿 ×2（水槽が黄金に光るフィーバー）/ レインボー皿 ×5（ときどき出現、限定称号）
   - 外れたコインは底に積み上がり、JACKPOT が増える（初期 200 枚。総取りされたら 200 枚に戻る）
6. 獲得した景品コインで、ロビーの交換所（PRIZE EXCHANGE）で魚・底のオブジェ・コスメと交換

## ファイル構成
| 場所 | 役割 |
|---|---|
| `src/shared/Config.luau` | ゲームの数値すべて（水槽サイズ・皿・ギミック・景品の値段など） |
| `src/shared/Monetization.luau` | Game Pass / Developer Product の ID と表示 |
| `src/shared/TankSim.luau` | 皿・リング・プリズムの位置の式と、コイン軌道の計算（サーバー・クライアント共通） |
| `src/shared/Economy.luau` | デイリー・連続ログイン・転生・総取りの計算式 |
| `src/server/CoinService.luau` | 投下の確認・軌道計算・着地判定・ジャックポット・底のコインの山 |
| `src/server/AquariumService.luau` | 魚・オブジェ（全サーバー共通の DataStore）と貢献者ボード（OrderedDataStore） |
| `src/server/PlayerData.luau` | セーブ（セッションロック・自動セーブ・保存なしモード） |
| `src/server/MonetizationService.luau` | 課金（レシート記録で二重付与防止） |
| `src/server/WorldBuilder.luau` | 水槽・デッキ・パッド・看板・交換所をスクリプトで生成 |
| `src/client/TankView.luau` | 皿・リング・プリズム・沈むコインの描画（サーバー時刻で全員同期） |
| `src/client/AquariumView.luau` | 魚（尾びれアニメ＋名前）とオブジェの描画 |
| `src/client/AimController.luau` | デッキでの照準・投下・照準ガイドの予測線 |
| `src/client/CoinCam.luau` | 投げたあとの観戦カメラ |
| `src/client/Hud.luau` | 画面 UI すべて |

## 同期のしくみ
- 皿・リング・プリズムの位置はサーバー時刻（`workspace:GetServerTimeNow()`）だけで決まる式なので、通信なしで全員の画面がそろう
- コインの軌道は投げた瞬間にサーバーが着地まで計算して当たり外れを決め、0.2 秒ごとの位置リストを全員に送る
- 照準ガイド（Game Pass）持ちには次のコインの乱数の種を先に渡しておくので、予測線どおりに落ちる

## 投下コインの配布
- 初回 10 枚 / デイリー 10 枚 / 連続ログイン 3 日ごとに +20 枚（3・6・9 日目…）/ プレイ時間 5・15・30・60 分
- 転生: 累計投下回数が 30 ×（転生回数＋1）に届くと転生でき、無料配布の投下コインが永続 +20% ずつ増える

## 課金（ID は未設定 = 0）
- Developer Product: 投下コイン 10 枚 / 50 枚、超巨大ゴールドコイン（面積 3 倍・当たると全報酬 3 倍）
- Game Pass: デイリー配布 2 倍、照準ガイド（軌道予測）
- 作成したら ID を `src/shared/Monetization.luau` に書き込む。0 のままだと Studio ではシミュレーション、本番では「Coming soon!」

## 保存先（DataStore）
- `AquaCoinDrop_Player_v1`: プレイヤーごとのセーブ
- `AquaCoinDrop_Aquarium_v1` / キー `tank`: 水槽の魚（最大 30 匹・72 時間）とオブジェ（12 スロット・24 時間）
- `AquaCoinDrop_Contributors_v1`（OrderedDataStore）: 放流数ランキング
