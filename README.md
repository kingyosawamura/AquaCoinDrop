# AQUA COIN DROP: JACKPOT TANK

巨大水槽コイン落とし＆アクアリウム（Roblox / Rojo）。共通ルールは `D:\RobloxProjects\CLAUDE.md`。

## 遊び方
1. 水槽のすぐ前の床からスタート → 光る「UP TO DECK」パッド（または画面下の GO TO DECK）で水槽のてっぺんの投下デッキへ
   - 初めての人には、足元からパッドまで光る道しるべと「GO UP HERE」、デッキでは「CLICK THE WATER!」の案内が出る
2. デッキ右下で一度に投げる枚数（x1 / x3 / x5、最大 5 枚）を選び、水面をクリック / タップして投げ入れる
   - 1 日 10 回までは 1 枚につき投下コイン 1 枚。11 回目からは投下コインが倍かかる（まとめて投げても 1 回と数える）
3. 0.5 秒後に地上の観覧エリアへ自動ワープ（カメラは水槽の方を向き、そのあとは自由に動かせる）
   - 画面右に、沈んでいる自分のコインの「あと何 m・何秒」が出る
4. コインは約 15〜25 秒かけて、ゆらゆら（sin 波）・水流リング・×2 分裂プリズムの影響を受けながら沈む。ときどきキランと光る
5. 底の皿
   - 中央の皿（直径 = コイン 1.5 枚分）: 底に溜まっている全コイン（JACKPOT）を総取り。水槽が黄金に光るフィーバー＋限定称号
   - まわりを回る 3 枚の皿（直径 = コイン 2 枚分）: +30 枚
   - 外れたコインは底に積み上がり、JACKPOT が増える（初期 200 枚。総取りされたら 200 枚に戻る）。皿のすぐ近くなら「SO CLOSE!」
6. 獲得した景品コインで、交換所（PRIZE EXCHANGE）で魚・底のオブジェ・コスメと交換

## にぎやかさ・続けて遊ぶしかけ
- 来場者 NPC（8 人）が歩き回り、ときどきデッキから見た目だけのコインを投げる。ジャックポットが出るとバンザイする
  - 本物のプレイヤーのふりはさせない（名前なし・当たり判定や JACKPOT・ランキングに関わらない）
- 地上のボード: JACKPOT 枚数 / 歴代アクアリウム貢献者 / 最近のジャックポット（全サーバー）/ いちばん大きく当てた人（全サーバー）
- JACKPOT が増えるほど水槽が金色に明るくなり、500・1,000・2,000・5,000 枚でお知らせ
- 毎日のミッション（日付ごとに 3 つ。達成で投下コイン）と、魚の図鑑（全種類で称号「Aquarium Collector」）

## ファイル構成
| 場所 | 役割 |
|---|---|
| `src/shared/Config.luau` | ゲームの数値すべて（水槽・皿・ギミック・投入回数・景品・ミッション・NPC など） |
| `src/shared/Monetization.luau` | Game Pass / Developer Product の ID と表示 |
| `src/shared/TankSim.luau` | 皿・リング・プリズムの位置の式と、コイン軌道の計算（サーバー・クライアント共通） |
| `src/shared/Economy.luau` | デイリー・連続ログイン・転生・投入コスト・獲得枚数・今日のミッションの計算式 |
| `src/server/CoinService.luau` | 投下の確認・軌道計算・着地判定・ジャックポット・底のコインの山・NPC の見た目だけのコイン |
| `src/server/AquariumService.luau` | 魚・オブジェ（全サーバー共通の DataStore）と貢献者ボード（OrderedDataStore） |
| `src/server/Leaderboards.luau` | 最近のジャックポット（MessagingService）と、いちばん大きく当てた人（OrderedDataStore） |
| `src/server/Missions.luau` | 毎日のミッション |
| `src/server/NpcService.luau` | 来場者 NPC（パーツで作った R6 型の人形）と行動 |
| `src/server/PlayerData.luau` | セーブ（セッションロック・自動セーブ・保存なしモード） |
| `src/server/MonetizationService.luau` | 課金（レシート記録で二重付与防止） |
| `src/server/WorldBuilder.luau` | 水槽・ガラス・デッキ・パッド・看板・交換所・飾りをスクリプトで生成 |
| `src/client/TankView.luau` | 皿・リング・プリズム・沈むコイン・キラン・水槽の光の描画（サーバー時刻で全員同期） |
| `src/client/AquariumView.luau` | 魚（尾びれアニメ＋名前）とオブジェの描画 |
| `src/client/AimController.luau` | デッキでの照準・投下・照準ガイドの予測線 |
| `src/client/Guide.luau` | 初めての人への案内 |
| `src/client/NpcAnimator.luau` | NPC の手足の動き（Motor6D.Transform） |
| `src/client/Hud.luau` | 画面 UI すべて |
| `store_icons/` | ストア用アイコンとゲームアイコン（512x512 PNG。Python + Pillow で生成） |

## 同期のしくみ
- 皿・リング・プリズムの位置はサーバー時刻（`workspace:GetServerTimeNow()`）だけで決まる式なので、通信なしで全員の画面がそろう
- コインの軌道は投げた瞬間にサーバーが着地まで計算して当たり外れを決め、0.2 秒ごとの位置リストを全員に送る
- 照準ガイド（Game Pass）持ちには次のコインの乱数の種を先に渡しておくので、予測線どおりに落ちる（まとめて投げたときは 1 枚目）

## 投下コインの配布
- 初回 10 枚 / デイリー 10 枚 / 連続ログイン 3 日ごとに +20 枚（3・6・9 日目…）/ プレイ時間 5・15・30・60 分 / 毎日のミッション
- 転生: 累計投下枚数が 30 ×（転生回数＋1）に届くと転生でき、無料配布の投下コインが永続 +20% ずつ増える

## 課金（ID は未設定 = 0）
- Developer Product: 投下コイン 10 枚 / 50 枚、超巨大ゴールドコイン（面積 3 倍・当たると全報酬 3 倍）
- Game Pass: デイリー配布 2 倍、照準ガイド（軌道予測）
- 作成したら ID を `src/shared/Monetization.luau` に書き込む。0 のままだと Studio ではシミュレーション、本番では「Coming soon!」
- アイコン: `store_icons/product_tokens10.png` / `product_tokens50.png` / `product_giant_gold.png` / `pass_daily_x2.png` / `pass_aim_guide.png`、ゲームは `game_icon.png`

## 保存先（DataStore）
- `AquaCoinDrop_Player_v1`: プレイヤーごとのセーブ
- `AquaCoinDrop_Aquarium_v1` / キー `tank`: 水槽の魚（最大 30 匹・72 時間）とオブジェ（12 スロット・24 時間）
- `AquaCoinDrop_Contributors_v1`（OrderedDataStore）: 放流数ランキング
- `AquaCoinDrop_BestWin_v1`（OrderedDataStore）: 1 回で獲得した最大の景品コイン
