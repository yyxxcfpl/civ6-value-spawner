# 数值生成器 · Civilization VI Mod

**Value Spawner (Gold / Per-turn Gold / Faith / Favor)** — 在《文明6》的游戏界面里输入一个数额，直接生成金币、每回合金币、信仰或外交点数。

> 适用于《文明6 风云变幻》(Gathering Storm) 规则集。支援简体中文与 English。
> 非官方 mod，与 Firaxis Games / 2K 无关。

---

## 功能

进游戏后，屏幕中央会自动出现「数值生成器」面板（右上角顶栏下方也有「数值生成」开关按钮）。

| 按钮 | 效果 |
| --- | --- |
| **金币 +N** | 一次性 +N 金币（可填负数反向扣减） |
| **回合金 = N** | 从下个回合开始，每回合开始时自动 +N 金币（再设一次会覆盖） |
| **信仰 +N** | 一次性 +N 信仰（可负数） |
| **外交点数 +N** | 一次性 +N 外交点数（可负数） |
| **回合金清零** | 停掉每回合自动到账的金币 |

细节：

- 数额随意输入，单次数值上限 10 亿（常量可改，见「自定义」）。
- 负数额 = 反向扣减（回合金除外）。
- 「回合金」是每回合开始时直接结算进金库，所以**不会**出现在顶栏那个「+X 金币/回合」收入数字里，但每回合钱确实会到账。数值存在玩家属性 `VS_GoldPerTurn` 里，跟着存档走。
- 「外交点数 +N」需要 **风云变幻** 规则集（外交点数只在该资料片中存在）；其它规则集下按钮会提示写入失败。
- 开了 mod 的对局是否会关闭成就：据社区反馈 Civ6 里使用 mod 一般不影响成就（和 Civ5 不同），但官方文档没有明确保证。
- 多人游戏**未验证**，建议单机自用。

---

## 安装

本 mod 以 **DLC 内容**形式加载，不需要在「额外内容」里勾选。

1. 下载本仓库（`Code → Download ZIP`，或 `git clone`）。
2. 把仓库里的 **`Civ6ValueSpawner`** 文件夹整个复制到游戏安装目录的 `DLC` 文件夹下：

   ```
   <Steam 库>\steamapps\common\Sid Meier's Civilization VI\DLC\Civ6ValueSpawner\
   ```

   放好后结构应是：

   ```
   DLC\Civ6ValueSpawner\Civ6ValueSpawner.modinfo
   DLC\Civ6ValueSpawner\Scripts\ValueSpawner_Gameplay.lua
   DLC\Civ6ValueSpawner\UI\ValueSpawner.xml
   DLC\Civ6ValueSpawner\UI\ValueSpawner.lua
   DLC\Civ6ValueSpawner\Text\VS_InGameText.xml
   DLC\Civ6ValueSpawner\Text\VS_PackageText.xml
   ```

   > `.modinfo` 必须正好在这个文件夹的第一层，不要多套一层目录。

3. 启动游戏，开始一局新游戏（或读取已有的存档）。

> **不要**再把同一份 mod 放进 `Documents\My Games\Sid Meier's Civilization VI\Mods\`，否则会加载两次（出现两个面板）。
>
> Steam 的「验证游戏文件完整性」可能会删掉这个自建文件夹，遇到的话重新复制一遍即可。

<details>
<summary>另一种装法：Mods 文件夹（需要在「额外内容」里勾选）</summary>

把 `Civ6ValueSpawner` 复制到 `Documents\My Games\Sid Meier's Civilization VI\Mods\`，启动游戏 → **额外内容** → 勾选「Value Spawner → 数值生成器」→ 重新开局。
</details>

---

## 使用

1. 进游戏后，面板会自动展开（屏幕中央）。若已收起，点右上角顶栏下方的「数值生成」。
2. 在输入框填数额（默认 100）。
3. 点对应的按钮。面板底部会显示结果，例如 `已生成：+100 金币`，顶部数值同步刷新。

改过脚本后要**完全退出游戏进程**再重新启动：内核脚本只在进程启动时加载一次（退回主菜单再开一局不会重载内核脚本，但界面脚本会重载）。

---

## 自定义

| 想改什么 | 改哪里 |
| --- | --- |
| 单次输入上限（默认 10 亿） | `Scripts\ValueSpawner_Gameplay.lua` 的 `MAX_ABS_AMOUNT`；`UI\ValueSpawner.lua` 的 `MAX_INPUT_AMOUNT` |
| 面板默认展开/收起 | `UI\ValueSpawner.lua` 的 `local m_panelOpen = true;` 改 `false` |
| 右上角开关按钮的位置 | `UI\ValueSpawner.xml` 的 `<GridButton ID="VS_ToggleButton" Anchor="R,T" Offset="-10,96" ...>`，改 `Offset` / `Anchor` |
| 文字 | `Text\VS_InGameText.xml`（中英双语） |

> ⚠️ **两个坑（改 mod 时必看）**
>
> 1. **`Civ6ValueSpawner.modinfo` 必须保持 CRLF 换行**。Civ6 解析 `<File>` 清单时按 CRLF 切行；用默认保存为 LF 的编辑器（如 VS Code 默认设置）改完，游戏会出现「mod 在列表里但所有文件清单为空、完全不工作」。仓库里的 `.gitattributes` 已经强制 `*.modinfo`、`*.xml`、`*.lua` 使用 CRLF。
> 2. **modinfo 里引用的每个文件都必须在 mod 级 `<Files>` 块里登记一遍**，否则日志会报 `Invalid file reference in action, did you forgot to add it in <Files>?`。

---

## 工作原理（给想改的人）

Civ6 有两套 Lua 运行环境，职责分开：

- **UI 上下文**（`AddUserInterfaces`）是只读沙箱：可以读数值、收输入，但 `ChangeGoldBalance` 之类的函数**不存在**（日志会显示 `attempt to call a nil value`）。
- **内核脚本**（`AddGameplayScripts`）才有权改游戏状态。

UI → 内核 没有通用的 `LuaEvents` 通道（实测 `LuaEvents` 只在 UI 各 context 之间生效）。本 mod 使用游戏自带的「引擎中介操作」——Firaxis 自己的 BlackDeath 剧本也是用同一套把弹窗里的选择送到内核的：

```lua
-- UI 侧
UI.RequestPlayerOperation(playerID, PlayerOperations.EXECUTE_SCRIPT, {
    OnStart = "VS_Execute",   -- 让引擎在内核里触发这个 GameEvent
    kind    = "GOLD",         -- GOLD / FAITH / FAVOR / GOLD_PER_TURN / QUERY
    amount  = 100,
    nonce   = 1,              -- 同请求两条事件通道都到时的去重
})

-- 内核侧
GameEvents.VS_Execute.Add(function(playerID, params) ... end)
-- 真正改数值：
--   player:GetTreasury():ChangeGoldBalance(delta)
--   player:GetReligion():ChangeFaithBalance(delta)
--   player:GetDiplomacy():ChangeFavor(delta)   （旧版本回退：player:ChangeFavor(delta)）
```

为了稳，界面会把同一请求同时发往自定义事件名 `VS_Execute` 和引擎已知事件 `EventPopupChoice`，内核两边都监听并用 `nonce` 去重，只会执行一次。内核改完数值后通过 `LuaEvents.VS_Sync(payload)` 回传，刷新面板。

回合金：数额写进玩家属性 `VS_GoldPerTurn`（随存档保存），内核监听 `GameEvents.PlayerTurnStarted`，每回合开始时直接 `ChangeGoldBalance(+N)`。

其它实现要点（Civ6 modding 的坑）：

- Civ6 的 Lua 方言**不接受参数上的 `:function` 类型标注**（会报 `<name> expected before 'function'`）；为安全起见本 mod 不使用任何类型标注。
- `AddUserInterfaces` 的 XML 根节点是 `<Context>` 时会新建一个 UI context，**与 XML 同名的 `.lua`**（同目录）会被自动加载。
- 内核脚本内 `print()` 的输出以 `[ValueSpawner]` 开头，UI 脚本以 `[ValueSpawner/UI]` 开头，方便在 `Lua.log` 里过滤。

---

## 文件结构

```
Civ6ValueSpawner/                         ← 整个文件夹放进游戏的 DLC 目录
├─ Civ6ValueSpawner.modinfo               模组描述 / 加载项 / <Files> 清单
├─ Scripts/ValueSpawner_Gameplay.lua      内核：处理请求、改数值、回合金每回合结算
├─ UI/ValueSpawner.xml                    面板布局
├─ UI/ValueSpawner.lua                    面板逻辑：输入校验、发请求、刷新显示
├─ Text/VS_InGameText.xml                 界面文字（zh_Hans_CN + en_US）
└─ Text/VS_PackageText.xml                模组介绍文字（备用）
```

---

## 排错

日志位置（现代 Steam 版）：

```
C:\Users\<你>\AppData\Local\Firaxis Games\Sid Meier's Civilization VI\Logs\Lua.log
```

（旧的 `Documents\My Games\Sid Meier's Civilization VI\Logs\` 可能是不再更新的旧目录。）

搜 `ValueSpawner`，正常应能看到：

```
[ValueSpawner] 内核脚本已加载
GameEvents.VS_Execute 注册=true
[ValueSpawner/UI] 界面脚本已加载
[ValueSpawner/UI] UI ready
[ValueSpawner] 收到请求 kind=GOLD amount=100
[ValueSpawner] 回合金结算 +100
```

| 现象 | 大概率原因 |
| --- | --- |
| 面板不出现 | mod 没被加载：检查 DLC 路径 / Steam 是否把文件夹清掉了；看 `Modding.log` 里有没有 `Loading Mod - .../Civ6ValueSpawner/Civ6ValueSpawner.modinfo` |
| 有面板，点按钮后提示「没能把请求发给内核」或一直「等待内核结算」 | 内核还是旧版脚本：**完全退出游戏进程**再启动 |
| 日志 `No files were specified in the ... component` | modinfo 被存成了 LF 换行，或缺少 mod 级 `<Files>` 清单 |
| 日志 `Invalid file reference in action` | 引用的文件没在 `<Files>` 里登记 |
| 日志 `<name> expected near 'function'` | Lua 里用了 `:function` 类型标注 |
| 点了「外交点数」提示写入失败 | 当前不是风云变幻规则集，或不支持 `ChangeFavor` 的游戏版本 |

---

## 使用范围与声明

- 本 mod 是**非官方、免费、开源**的玩家作品，与 Firaxis Games、2K、Steam 没有任何关联，也未获其背书或授权。
- 仅供**单人游戏个人使用**。请勿在多人对局中用它在竞争中获取不公平优势，请勿用于任何商业用途（出售、付费墙、付费赞助解锁等）。
- 本仓库只包含我们自己编写的 Lua 脚本与文本文件：**不包含**任何 Firaxis / 2K 的美术、音频、数据文件，也不包含游戏本体。使用本 mod 需要你自己拥有的正版《文明6》。
- 本 mod 只通过游戏公开给 mod 的接口（`AddGameplayScripts`、`AddUserInterfaces`、`PlayerOperations.EXECUTE_SCRIPT`、`GameEvents` 等）改变运行中的数值，不修改游戏本体文件、不绕过任何 DRM。

## 许可

代码与文本以 [MIT License](LICENSE) 发布。运行需要玩家自有的正版《文明6》。

本 mod 为非官方作品，与 Firaxis Games、2K、Steam 均无关联。
