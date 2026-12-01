# AQUA COIN DROP: JACKPOT TANK

巨大水槽コイン落とし＆アクアリウム（Roblox / Rojo）。共通ルールは `D:\RobloxProjects\CLAUDE.md`。

## 遊び方
1. CORAL REEF（メインの水槽）のすぐ前の床からスタート
2. 水槽のまわりを巻く**らせん階段**を歩いて登るか、地上のワープパッド（UP TO 〜）でデッキへ
   - 初めての人には、足元からパッドまで光る道しるべと「GO UP HERE」、デッキでは「CLICK THE WATER!」の案内が出る
3. デッキ右下で一度に投げる枚数（x1 / x3 / x5、最大 5 枚）を選び、水面をクリック / タップして投げ入れる
   - 1 日 10 回までは 1 枚につき投下コイン 1 枚（水槽のコスト倍率がかかる）。11 回目からは倍かかる（まとめて投げても 1 回）
4. 投げたあとはワープしない。デッキから眺めるか、らせん階段で歩いて降りるか、デッキの DOWN TO FLOOR パッドで降りる
   - 画面右に、沈んでいる自分のコインの「あと何 m・何秒」。着地 3 秒前からカウントダウンの音
5. コインはゆらゆら（sin 波）・水流リング・×2 分裂プリズムの影響を受けながら沈む。自分のコインはミントグリーンに見える
6. 底の皿（どの水槽も同じ形）
   - 中央の赤い皿（直径 = コイン 1.5 枚分）: その水槽の底に溜まっている全コイン（JACKPOT）を総取り。水槽が黄金に光るフィーバー＋限定称号
   - まわりを回る 3 枚のピンクの皿（直径 = コイン 2 枚分）: 決まった枚数（+30 / ROYAL PALACE は +60）
   - 外れたコインはその水槽の底に積み上がり、JACKPOT が増える。皿のすぐ近くなら「SO CLOSE!」
7. 獲得した景品コインで、交換所（PRIZE EXCHANGE）で魚・底のオブジェ・コスメと交換。魚とオブジェは入れる水槽を選べる

## 3 つの水槽（Config.Tanks）
| | CORAL REEF | DEEP SEA | ROYAL PALACE |
|---|---|---|---|
| 場所 | 中央 | 左奥 | 右奥 |
| 形 | 半径 45・高さ 300 | 細くて高い（半径 32・高さ 400） | 太くて低い（半径 58・高さ 170） |
| 見た目 | 明るい水色・沈没船と宝箱 | 暗い深海・光るサンゴとチューブワーム | 紫の床に金の枠・崩れた柱と王冠 |
| ギミック | リング 3・プリズム 2 | リング 5（速い）・プリズム 3 | リング 1・プリズム 1 |
| コスト | x1 | x1 | x2 |
| まわりの皿 | +30 | +30（速く回る） | +60 |
| 最初の JACKPOT | 200 | 200 | 500 |

## 音
- BGM: Suno（有料プラン）で作った曲「AquaCoinDrop Main BGM」（`rbxassetid://114321444413172`）をループ再生。
  ID は `Config.Audio.MainTrack`。音声は非公開アセットなので、ゲームを公開したら Creator Dashboard の曲の「権限」でこのゲームの使用を許可する
- `Config.Audio.MainTrack` を空にすると、代わりに `src/client/Music.luau` のプログラム演奏の BGM（テンポ 128・Ⅰ→Ⅴ→Ⅵm→Ⅳ）になる。
  デッキにいるとハイハット、自分のコインが沈んでいるとベースとメロディが加わる。フィーバー中はアルペジオが倍速。右上のボタンでオン・オフ
- 効果音: 水しぶき・ポチャン・シュワッ（リング）・ジャラジャラ（当たり）・ファンファーレ・チチチ（数字のカウントアップ）・カーソル音・カウントダウン
- 使う音は Roblox 同梱の `rbxasset://sounds/...` だけ（volume_slider / impact_water / impact_explosion_03 / action_jump_land / action_swim / action_footsteps_plastic）

## ファイル構成
| 場所 | 役割 |
|---|---|
| `src/shared/Config.luau` | ゲームの数値すべて（水槽・皿・ギミック・投入回数・景品・ミッション・NPC など） |
| `src/shared/Monetization.luau` | Game Pass / Developer Product の ID と表示 |
| `src/shared/TankSim.luau` | 水槽ごとの寸法（デッキ・階段・観覧位置）、皿・リング・プリズムの位置の式、コイン軌道の計算（サーバー・クライアント共通） |
| `src/shared/Economy.luau` | デイリー・連続ログイン・転生・投入コスト・獲得枚数・今日のミッションの計算式 |
| `src/server/CoinService.luau` | 投下の確認・軌道計算・着地判定・ジャックポット・底のコインの山・NPC の見た目だけのコイン |
| `src/server/AquariumService.luau` | 魚・オブジェ（全サーバー共通の DataStore）と貢献者ボード（OrderedDataStore） |
| `src/server/Leaderboards.luau` | 最近のジャックポット（MessagingService）と、いちばん大きく当てた人（OrderedDataStore） |
| `src/server/Missions.luau` | 毎日のミッション |
| `src/server/NpcService.luau` | 来場者 NPC（パーツで作った R6 型の人形）と行動 |
| `src/server/PlayerData.luau` | セーブ（セッションロック・自動セーブ・保存なしモード） |
| `src/server/MonetizationService.luau` | 課金（レシート記録で二重付与防止） |
| `src/server/WorldBuilder.luau` | 3 つの水槽・ガラス・デッキ・らせん階段・パッド・看板・交換所・飾りをスクリプトで生成（水槽ごとに AquaWorld.Tank1〜3） |
| `src/server/SeabedBuilder.luau` | 海底の飾り（テーマごと: reef / deep / royal） |
| `src/client/TankView.luau` | 皿・リング・プリズム・沈むコイン・キラン・水槽の光の描画（サーバー時刻で全員同期） |
| `src/client/AquariumView.luau` | 魚（尾びれアニメ＋名前）とオブジェの描画 |
| `src/client/AimController.luau` | デッキでの照準・投下・照準ガイドの予測線 |
| `src/client/Guide.luau` | 初めての人への案内 |
| `src/client/NpcAnimator.luau` | NPC の手足の動き（Motor6D.Transform） |
| `src/client/Music.luau` | BGM（プログラムで演奏） |
| `src/client/Hud.luau` | 画面 UI すべて |
| `store_icons/` | ストア用アイコンとゲームアイコン（512x512 PNG。Python + Pillow で生成） |

## 同期のしくみ
- 皿・リング・プリズムの位置はサーバー時刻（`workspace:GetServerTimeNow()`）だけで決まる式なので、通信なしで全員の画面がそろう
- コインの軌道は投げた瞬間にサーバーが着地まで計算して当たり外れを決め、0.2 秒ごとの位置リストを全員に送る
- 照準ガイド（Game Pass）持ちには次のコインの乱数の種を先に渡しておくので、予測線どおりに落ちる（まとめて投げたときは 1 枚目）

## 投下コインの配布
- 初回 10 枚 / デイリー 10 枚 / 連続ログイン 3 日ごとに +20 枚（3・6・9 日目…）/ プレイ時間 5・15・30・60 分 / 毎日のミッション
- 転生: 累計投下枚数が 30 ×（転生回数＋1）に届くと転生でき、無料配布の投下コインが永続 +20% ずつ増える

## 課金（Creator Dashboard で作成済み。ゲーム: Aqua Coin Drop / ユニバース 10780189638）
- Developer Product: 投下コイン 10 枚 / 50 枚、超巨大ゴールドコイン（面積 3 倍・当たると全報酬 3 倍）
- Game Pass: デイリー配布 2 倍、照準ガイド（軌道予測）
- ID は `src/shared/Monetization.luau`。値段は固定（「管理された価格設定」はオフ）なので、変えるときはダッシュボードと priceLabel の両方を直す
- id = 0 にすると、Studio ではシミュレーション、本番では「Coming soon!」
- アイコン: `store_icons/product_tokens10.png` / `product_tokens50.png` / `product_giant_gold.png` / `pass_daily_x2.png` / `pass_aim_guide.png`、ゲームは `game_icon.png`

## 保存先（DataStore）
- `AquaCoinDrop_Player_v1`: プレイヤーごとのセーブ
- `AquaCoinDrop_Aquarium_v1` / キー `tank`: 3 つの水槽の魚（水槽ごとに最大 30 匹・72 時間）とオブジェ（水槽ごとに 12 スロット・24 時間）
- `AquaCoinDrop_Contributors_v1`（OrderedDataStore）: 放流数ランキング
- `AquaCoinDrop_BestWin_v1`（OrderedDataStore）: 1 回で獲得した最大の景品コイン
