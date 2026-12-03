# 涂鸦尖塔 2（Doodle Spire 2）完整策划与系统规格书

> 本文档为《涂鸦小莓大冒险》v2.0 全面升级规格书，在完整保留**极简稚拙日系萌系涂鸦画风与速写本 UI 美学**的基础上，构建完整的 5 职业、3 幕 4 生态、附魔、药水、商店、奇遇事件、先古者赐福、遗物与进阶爬塔 Roguelike 卡牌构筑体系。

---

## 一、核心规则与全局系统

### 1. 五大可选职业（全员为小莓不同涂鸦装扮）

| 职业 ID | 中文名 | 主题色 | 初始 HP | 初始遗物 | 专属战斗机制 | 初始卡组（10~11张） |
|---|---|---|---:|---|---|---|
| `crayon_knight` | 红蜡笔骑士 | `#FF6B81` | 80 | `berry_bandaid`（战后回血 6） | **力量 / 易伤 / 卖血 / 消耗 / 叠甲重击** | `ck_strike`×5, `ck_defend`×4, `ck_bash`×1 |
| `origami_ninja` | 折纸忍者 | `#52B788` | 70 | `pinwheel_charm`（首回合多抽 2 牌） | **剧毒 / 纸飞镖（衍生 0 费攻击）/ 弃牌循环 / 狡黠（Sly：被弃置时免费打出）** | `on_strike`×5, `on_defend`×5, `on_neutralize`×1, `on_survivor`×1 |
| `block_bot` | 积木机甲 | `#4EA8DE` | 75 | `doodle_battery`（战初充能 1 闪电球） | **3 个充能球槽（闪电 / 冰晶 / 暗影 / 能量）+ 专注（Focus）+ 爪击成长** | `bb_strike`×4, `bb_defend`×4, `bb_zap`×1, `bb_dualcast`×1 |
| `star_sovereign` | 星冠画师 | `#F4A261` | 75 | `crown_sticker`（战初星辰 +1） | **星辰（Stars，跨回合保留的次级资源）+ 锻笔（Forge：在手牌/卡组生成并永久强化「王冠巨笔」）** | `ss_strike`×4, `ss_defend`×4, `ss_star_tap`×1, `ss_forge_start`×1 |
| `ghost_puppeteer` | 幽灵手偶师 | `#9B72CF` | 66 | `puppet_ribbon`（战初召唤 8 HP 幽灵手） | **幽灵涂鸦手（Osty 独立随从，拥有自身血量并优先替主角吸收未格挡伤害，可受指令攻击与复活）+ 厄运（Doom：回合末若厄运≥敌方HP则直接斩杀）+ 灵光（Soul 0 费抽 2 消耗）** | `gp_strike`×4, `gp_defend`×4, `gp_poke_hand`×1, `gp_hex_mark`×1 |

### 2. 完整战斗机制与关键词
- **基础资源**：能量（默认 `3`，可被遗物/能力/药水/能量球增减）、抽牌（默认 `5`，手牌上限 `10`）、星辰（`stars`，跨回合保留，无上限）。
- **状态效果（单位通用）**：
  - `block`（格挡）：吸收攻击伤害，默认回合初清零（若有 `barricade` 壁垒或 `blur` 模糊则保留）。
  - `strength`（力量）：每次攻击伤害 `+N`（可为负）。
  - `dexterity`（敏捷）：每次由卡牌获得格挡 `+N`。
  - `focus`（专注）：闪电/冰晶/暗影球被动与激发数值 `+N`。
  - `vulnerable`（易伤）：受到攻击伤害 `×1.5` 向下取整，回合末 `-1`。
  - `weak`（虚弱）：造成攻击伤害 `×0.75` 向下取整，回合末 `-1`。
  - `frail`（脆弱）：卡牌获得格挡 `×0.75` 向下取整，回合末 `-1`。
  - `poison`（剧毒，敌方）：敌方回合初扣等同于层数的生命（无视格挡），随后层数 `-1`。
  - `doom`（厄运，敌方）：敌方回合末若 `doom >= hp`，立即斩杀该敌人！
  - `thorns`（荆棘）：受到攻击伤害时反伤攻击者 `N` 点。
  - `metallicize`（涂鸦硬壳）：回合末获得 `N` 点格挡。
  - `artifact`（涂鸦护膜）：抵消下 `N` 次负面状态施加。
  - `ritual`（连笔蓄力）：回合末力量 `+N`。
  - `plated_armor` / `blur` / `barricade` / `accuracy`（纸飞镖伤害 +N） / `envenom`（攻击造伤附毒 +N） / `noxious_fumes`（回合初全敌毒 +N） / `demon_form`（回合初力量 +N） / `feel_no_pain`（消耗牌时格挡 +N） / `dark_embrace`（消耗牌时抽 +N） / `juggernaut`（获得格挡时随机敌伤 +N） / `rupture`（卡牌自伤时力量 +N） / `corruption`（技能牌 0 费但消耗） / `echo_form`（每回合前 N 张牌打两次） / `double_tap`（下 N 张攻击打两次） / `star_regen`（回合初星辰 +N） / `soul_aura`（每打出消耗牌获得格挡/伤害） / `intangible`（无实体：所有伤害降至 1，回合末 -1）。
- **充能球系统（Orbs）**：
  - 默认 3 槽位（上限 10）。满槽再充能时自动**激发（Evoke）**最左侧旧球并移除，再把新球放入最右侧。
  - **闪电球 `lightning`**：回合末随机敌人 `3 + focus` 伤；激发随机敌人 `8 + focus` 伤。
  - **冰晶球 `frost`**：回合末格挡 `2 + focus`；激发格挡 `5 + focus`。
  - **暗影球 `dark`**：初始蓄力 `6`，回合末蓄力 `+(6 + focus)`；激发对生命最低敌人造成当前蓄力伤害。
  - **能量球 `plasma`**：回合初能量 `+1`（不受专注影响）；激发立即能量 `+2`。
- **幽灵涂鸦手随从（Osty）**：
  - 随从独立显示在主角身旁（拥有独立血条与立绘 `osty_sprite.png`）。
  - `summon` 指令：若幽灵手未存活，以 `amount` 生命复活；若已存活，其生命与最大生命均 `+amount`。
  - 主角受到未格挡的敌人攻击伤害时，若幽灵手 `hp > 0`，伤害先由幽灵手承受（溢出再由主角承受）；若幽灵手归零则暂时休眠直到再次 `summon`。
  - `osty_attack` 指令：由幽灵手发起攻击（仅当幽灵手存活时触发，附带幽灵手独立/主角力量加成，演出为幽灵手前冲拍击）。
- **锻笔系统（Forge）**：
  - `forge` 指令：记录本场战斗累计锻造值 `forged_power += amount`；若本场尚未生成 `token_royal_brush`（王冠巨笔），立刻在手牌（满则弃牌堆）放入 1 张 `token_royal_brush`；随后手牌/抽牌堆/弃牌堆中所有 `token_royal_brush` 的基础伤害立即更新为 `forged_power`！
- **卡牌关键词**：
  - `exhaust`（消耗）、`ethereal`（虚无：回合末留在手牌则消耗）、`innate`（固有：首回合必在起手）、`retain`（保留：回合末不弃置）、`unplayable`（不可打出）、`sly`（狡黠：当被卡牌效果从手牌弃置时，免费自动打出一遍！）、`replay`（重演：打出时结算两次）、`x_cost`（消耗全部剩余能量按 X 次结算）、`star_cost`（额外消耗星辰）。

### 3. 涂鸦附魔系统（Enchantments，共 10 种）
附魔独立于升级（`+`），每张卡可携带 1 枚永久附魔印章（在奇遇事件、杂货铺或先古者处施加），卡面右侧显示小彩色印章徽记：
1. `sharp`（锋利）：攻击牌伤害 `+3`
2. `nimble`（灵巧）：技能牌格挡 `+3`
3. `swift`（迅捷）：每场战斗首次打出抽 `1` 牌
4. `steady`（定格）：赋予「保留」
5. `efficient`（省墨）：每场战斗首次打出费用 `-1`（最低 0）
6. `replay`（重演）：每场战斗首次打出额外结算一次
7. `slayer`（破颜）：攻击牌命中附加 `1` 层易伤
8. `glam`（闪耀）：攻击牌命中附加 `1` 层虚弱
9. `starlit`（星光）：打出获得 `1` 星辰（非星冠画师则获得 `2` 点格挡）
10. `loyal`（贴身）：赋予「固有」

### 4. 颜料药水系统（Potions，共 20 种）
顶部状态栏右侧显示药水架（默认 3 格，可被遗物扩展至 5 格）。战斗中点击即可饮用（单体药水支持选定敌人目标），非战斗界面可查看/丢弃，战后 40% 概率掉落（每失手一次递增 10%，掉落后重置），商店可购买：
- 烈焰颜料（单敌 20 伤）、盾牌墨水（+12 格挡）、大力蜡笔（+2 力量）、轻盈折纸（+2 敏捷）、专注彩水（+2 专注）、星光瓶（+3 星辰）、手偶胶水（召唤 12 幽灵手）、厄运墨汁（单敌 16 厄运）、剧毒颜料（单敌 6 毒）、气泡苏打（+2 能量）、灵感茶（抽 3 牌）、草莓仙子（致死时自动消耗并回复 30% HP）、牛奶回血瓶（回 12 HP）、无色盲盒（本战手牌加入 1 张 0 费随机无色卡）、升华画笔（本战手牌全部升级）、荆棘水彩（+4 荆棘）、金币颜料（+35 金币）、重绘药水（弃置任意/全部手牌并等量重抽）、复写印泥（下张牌打两次）、迷糊喷雾（全敌 3 虚弱+3 易伤）。

### 5. 遗物贴纸系统（Relics，共 45 枚）
- **5 枚职业初始贴纸**：`berry_bandaid`, `pinwheel_charm`, `doodle_battery`, `crown_sticker`, `puppet_ribbon`
- **12 枚普通贴纸**：`sticker_star`（首回合多抽 1）, `crayon_mini_box`（战初力量 +1）, `eraser_charm`（战初格挡 +6）, `strawberry_candy`（战后回 6）, `clover_stamp`（每打 4 牌格挡 +3）, `shiny_coin`（战后金币 +15%）, `sharp_pencil`（每场首张攻击 +4 伤）, `washi_roll`（战初敏捷 +1）, `mini_bell`（药水掉落率 +15%）, `paper_clip`（战初全敌 1 易伤）, `ink_dropper`（战初获得 1 护膜）, `sketch_pad`（休息回血 +10）
- **10 枚罕见贴纸**：`double_brush`（每打 3 张攻击力量 +1）, `origami_crane`（每打 3 张技能敏捷 +1）, `prism_ruler`（每回合首张能力抽 2）, `magic_eraser`（商店删牌便宜 25 金）, `star_jar`（每回合初星辰 +1）, `orb_rack`（充能球槽 +1）, `ghost_bell`（幽灵手每次召唤额外 +4 HP）, `venom_nib`（每施加剧毒额外 +1）, `lucky_dice`（战斗奖励卡牌选项变为 4 选 1）, `pocket_palette`（战初给随机 1 张手牌施加临时省墨）
- **8 枚稀有贴纸**：`golden_crayon`（每回合打满 6 牌能量 +1）, `rainbow_ribbon`（每 3 回合开始能量 +1 抽 1）, `phoenix_sticker`（免疫一次死亡并回 50% HP，一次性）, `tiny_anvil`（拾取时立即升级卡组随机 3 张牌）, `enchant_stamp`（拾取时为 1 张牌附魔「重演」）, `potion_belt`（药水栏位 +2）, `fossil_sketch`（每场战斗首次受击完全免伤）, `master_brush`（每回合第 1 张牌费减 1）
- **5 枚商店限定贴纸**：`vip_coupon`（商店全场 8 折）, `mirror_paper`（拾取时复制卡组中 1 张指定牌）, `color_wheel`（每回合结束保留最多 1 张手牌）, `clockwork_pen`（第 3 回合初对全敌造成 22 伤）, `sugar_jar`（拾取时最大生命 +14 并回满该值）
- **5 枚 Boss 贴纸（Act 1 / Act 2 Boss 战后 3 选 1）**：
  1. `boss_coffee_pot`（每回合能量 +1，但休息处无法回血）
  2. `boss_angry_pen`（每回合能量 +1，但所有敌人初始力量 +1）
  3. `boss_velvet_pad`（每回合能量 +1，但每回合最多打出 6 张牌）
  4. `boss_star_crown`（每回合能量 +1 且首回合星辰 +2，但战后卡牌奖励少 1 个选项）
  5. `boss_mega_backpack`（无副作用：最大生命 +10、每回合多抽 1 牌、药水栏位 +1）

---

## 二、三幕四生态完整关卡结构

### 1. 幕数与生态流转
- **第一幕（Act 1）**：开局可选择（或随机）进入两条差异化生态路线：
  - **Act 1a：涂鸦密林（Overgrowth）** — 淡绿速写纸底调，草叶/蘑菇/折纸藤蔓敌人，关底 Boss「森林彩铅巨树」或「黑笔涂鸦魔王」。
  - **Act 1b：墨水地下港（Underdocks）** — 淡蓝水彩纸底调，墨水螃蟹/纸船海盗/铁锚骑士敌人，关底 Boss「墨汁章鱼船长」。
- **第二幕（Act 2）：折纸蜂巢（Hive）** — 暖蜜黄方格纸底调，纸折蜜蜂/胶带木乃伊/订书机守卫精英，关底 Boss「折纸蜂后」。
- **第三幕（Act 3）：金色画廊（Glory）** — 柔金绘本纸底调，画框骑士/棱镜傀儡/调色盘精英，关底 Boss「金色画廊大总管」。
- **进阶难度（Ascension 0–10）**：选人界面可自由调整 `A0` ~ `A10`（逐级提升敌人生命、敌人伤害、精英强度、减少 Boss 战后回血、提升商店价格、A10 开局加入 1 张「潦草」诅咒）。

### 2. 每幕 15 层网状分叉地图（StS 经典 DAG 算法）
- 纵向可平滑滚动（默认聚焦在当前可达层），宽 4~5 列，自动生成无交叉、至少 3 条主路径汇聚至第 15 层 Boss 的涂鸦虚线分叉图：
  - **第 1 层**：固定进入**先古者赐福（Ancient Blessing）**——由速写本先古画灵提供 3 选 1 强力开局赐福（如：随机稀有卡 / +100 金币 / 为 1 张牌附魔 / 换取稀有遗物 / 删 2 张初始牌 / 最大生命 +10），完成后进入第 1 层基础战斗节点。
  - **第 2~13 层**：按经典权重分布 `battle`、`event`（`?`）、`elite`（第 5 层起出现）、`shop`、`rest`；**第 8 层固定为 `treasure`（贴纸宝箱）**；确保无连续两个精英/商店/营火。
  - **第 14 层**：固定为 `rest`（战前休息茶会：回血 30% / 升级 1 张牌 / 若带特殊条件可选涂鸦附魔）。
  - **第 15 层**：固定为 `boss`（幕底 Boss，击败后进入 3 选 1 Boss 遗物界面并回复 75% 已损生命，无缝进入下一幕；击败第 3 幕 Boss 即大通关！）。

### 3. 完整节点界面
- **角色选择与进阶页（`character_select_screen.gd`）**：5 位小莓职业立绘卡片展示、初始数值/专属机制速览、第一幕生态切换（涂鸦密林 / 墨水地下港 / 随机）、进阶等级 `A0~A10` 调节器，点击立即出发。
- **先古者赐福页（`ancient_screen.gd`）**：展示 `npc_ancient.png` 与 3 个手绘赐福选项卡片（含明确数值/效果标签，零冗长废话）。
- **文具杂货铺（`shop_screen.gd`）**：展示 `npc_shopkeeper.png`，售卖 5 张本职业卡 + 2 张无色卡（其中 1 张 5 折贴纸）、3 枚遗物、3 瓶药水、**删牌服务**（75 金起每次 +25）、**附魔印章服务**（90 金给指定卡随机/指定附魔）。
- **未知奇遇事件页（`event_screen.gd`）**：18 个跨 3 幕手绘事件，涵盖附魔祭坛、删牌橡皮、升级铁砧、换血拿贴纸、卡牌复制、卡牌变形、药水摊、金币抽奖、精英伏击等，每项清晰标出收益与代价。
- **战后奖励页（`reward_screen.gd`）**：支持多项战利品列表（金币袋、药水瓶、被动贴纸、3 选 1 卡牌奖励，支持跳过；Boss 战后支持 3 选 1 Boss 遗物）。
- **卡牌与图鉴浮层（`deck_overlay.gd`）**：支持战斗内查看牌库/抽牌堆/弃牌堆/消耗堆，以及标题页按 5 职业 + 无色/诅咒/遗物/药水分标签浏览全部 200+ 图鉴！

---

## 三、卡池总览与数据驱动架构

### 1. 统一数据表拆分（`data/` 目录）
为便于维护与扩展，采用清晰的模块化 JSON：
- `data/classes.json`：5 职业定义（初始 HP、立绘、初始遗物、初始卡组、主题色、机制标签）
- `data/cards_crayon_knight.json`（36 张）
- `data/cards_origami_ninja.json`（36 张）
- `data/cards_block_bot.json`（36 张）
- `data/cards_star_sovereign.json`（36 张）
- `data/cards_ghost_puppeteer.json`（36 张）
- `data/cards_shared.json`（12 无色 + 5 衍生 Token + 6 状态 + 5 诅咒 = 28 张）
- `data/relics.json`（45 枚贴纸 + 6 组先古者赐福池）
- `data/potions.json`（20 种颜料药水）
- `data/enchantments.json`（10 种附魔）
- `data/enemies.json`（21 种敌人/精英/Boss 与 4 大生态 Act 1a / 1b / 2 / 3 遭遇池）
- `data/events.json`（18 个奇遇事件）

### 2. 统一原子效果指令（`CombatManager` 全指令支持）
每张卡牌/药水/敌人意图均由标准 `effects` 数组驱动，支持以下原子操作（`op`），确保全部 208 张卡 100% 真实生效无占位空卡：
- 伤害类：`damage`（支持 `hits`, `aoe`, `random`, `if_vulnerable_bonus`, `scale_strength`, `block_as_damage`, `per_card_played`, `per_strike`, `per_exhaust`, `per_orb`, `claw_scale`, `lifesteal`, `kill_max_hp`, `x_times`, `spend_stars`）
- 格挡/回复/自伤：`block`, `heal`, `lose_hp`, `gain_max_hp`
- 资源与过牌：`energy`, `draw`, `next_draw`, `stars`, `forge`, `gain_gold`
- 牌堆操控：`discard_random`, `discard_hand`, `exhaust_random`, `exhaust_hand`, `add_card`（加入手牌/抽牌堆/弃牌堆，支持 `upgraded`, `temp_zero_cost`, `count`）, `upgrade_hand`
- 充能球：`channel`（`lightning`/`frost`/`dark`/`plasma`）, `evoke`（支持 `times`, `keep`）, `orb_slot`
- 幽灵随从：`summon`（召唤/强化幽灵手 HP）, `osty_attack`（幽灵手攻击，支持 `hits`, `aoe`, `use_osty_hp`）
- 状态与能力：`strength`, `temp_strength`, `double_strength`, `dexterity`, `focus`, `vulnerable`, `weak`, `frail`, `poison`, `multiply_poison`, `doom`, `thorns`, `metallicize`, `artifact`, `ritual`, `blur`, `barricade`, `intangible`, `accuracy`, `envenom`, `noxious_fumes`, `demon_form`, `feel_no_pain`, `dark_embrace`, `juggernaut`, `rupture`, `corruption`, `echo_form`, `double_tap`, `star_regen`, `end_block`, `turn_energy`, `next_energy`
- 敌人特殊指令：`add_status_card`（往玩家抽/弃牌堆塞状态牌）, `split_or_summon`, `heal_self`, `steal_gold`

---

## 四、视觉与纯净界面红线
1. **严格保留原有涂鸦画风**：暖米白速写本纸底（各幕微调柔和纸面色调）、炭黑粗描边、硬偏移阴影、全手绘矢量图标（`doodle_icons.gd`）。
2. **零冗余说明文字**：界面、卡图、立绘绝不出现大段教学气泡、操作说明长文或 Debug 标注；仅展示清晰简洁的数值、图标、短卡名与精炼效果短句。
3. **流畅交互**：保留并增强手牌扇形排布、拖拽虚线瞄准 + 点击选目标双模式，新增顶部药水快捷点击、星辰徽章、充能球环绕显示、幽灵手独立随从位与血条、附魔印章徽记。
