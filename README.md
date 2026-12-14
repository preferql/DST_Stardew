# 饥荒 × 星露谷 | Don't Starve Together × Stardew Valley

**0.4.6 测试版** · [Steam 创意工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3849218185) · [GitHub 下载 / Releases](https://github.com/preferql/DST_Stardew/releases) · [English](#english)

从两根树枝开始经营农场。把收成放进收购箱，用赚到的金币向商人购买种子和物资，再用货运铁路和电网把农场接入自动化生产线。

## 安装与升级

推荐在 Steam 订阅。手动安装请打开上方 Releases，在 0.4.6 的 Assets 中下载 **dst_stardew_0_4_6-test.zip**。GitHub 自动生成的 Source code 包有额外的仓库目录，不能直接整包放入 mods。

1. 更新前备份世界，退出游戏和服务器。手动安装时将旧版移出 mods，再解压新版。
2. 确认文件路径为 `Don't Starve Together/mods/dst_stardew_0_1_0/modinfo.lua`。文件夹名沿用早期版本，实际版本以 modinfo.lua 为准。
3. 在世界的服务器模组中启用「饥荒 × 星露谷」。联机各端使用同一版本，避免同时启用本地版和工坊版。无需前置模组。请关闭开发者测试选项，避免使用改变堆叠上限的模组。

![电器预览](equipment.png)

## 第一天做什么

- 用 1 根树枝制作任务板。交 1 份采下的草开始主线，再交 1 根树枝领取 5 包种子。首个季节任务交 5 根胡萝卜可得基础农场图纸。
- 星露谷作物按季节生长，冬季暂停。普通生作物可喂鸟换种，宝石甜莓和上古水果除外。酿酒桶成品可用左键或空格收取。
- 同箱同类物品满 1 金才卖出。普通箱次晨结算，高级箱即时结算，成交零头跨日累计。任务板每天第一次手动刷新日常免费，之后每次 50 金。

## 从种植到自动化

| 系统 | 玩法 |
| --- | --- |
| 任务与商人 | 19 步主线、日常、季节任务和独立种植支线。MiniMax 出售星露谷种子。 |
| 采摘与运输 | 薄荷在「收集全部」模式下可取成品饮料、蓄电池和蜂蜜。用搬运火鸡和货运站连接仓库与收购箱。 |
| 发电与储能 | 高级避雷针受雷击一个游戏日后产出电池。每块可替代 10 块金块。太阳能板白天供 4 电、黄昏供 3 电。夜间仅补供缺口。 |

## English

Start with two Twigs. Build a Quest Board with one, give it the other for five seed packets, and submit Cut Grass to start the main quests. Turn in five Carrots for a Basic Farm blueprint. Grow seasonal crops, brew drinks, trade with merchants and automate deliveries with freight rail.

**Installation.** Subscribe on Steam or download **dst_stardew_0_4_6-test.zip** from the 0.4.6 release assets. Back up your world and stop the game or server before replacing an older manual installation. Extract the folder so the file path ends in `mods/dst_stardew_0_1_0/modinfo.lua`. Enable the server mod on your world. Use matching versions and only one installation. No dependencies. Avoid stack-size mods and leave developer tests off.

**Power and automation.** A lightning strike starts a one-day battery cycle. Each Battery powers a Steam Engine for ten days. Solar Panels supply 4 power during the day and 3 at dusk. Stored energy covers nighttime shortages only as needed. With Collect All enabled, Mint collects drinks, batteries and honey without provoking the hive.
