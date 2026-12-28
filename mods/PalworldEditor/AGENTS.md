# PalworldEditor

## 项目概览

一个面向 **Palworld 1.0** 的 **UE4SS C++ mod** 工程（C++23 / CMake / Ninja）。当前 mod 名为
`PalworldEditor`（版本 1.7.0），构建产物是 `PalworldEditor.dll`。兼容基线为 Palworld 1.0；
正文中出现的 1.0.1 等补丁号说明仅作历史行为记录，不表示声明支持多个补丁版本。

该 mod 通过 UE4SS GUI 提供物品浏览与修改、背包数量修改，数字键当前高亮、下一次按 E 会召唤的队伍
帕鲁主动/被动技能编辑（含被动分类与四词条预设）、属性编辑、Alpha/Lucky/觉醒形态修改、队伍复活、
远程终端，以及默认关闭的爪钩无冷却、捕获限制覆盖、终端复活计时移除、标记点传送和仅面向单人/
本地房主的同公会跨据点制作与建造材料共享。mod 本体通过 `/Script/Pal.*`
函数路径和 Palworld 类型进行反射调用，因此是 Palworld 专用实现；只有框架公共组件适合扩展其他 mod。

Palworld 1.0 需要 UE4SS 的 **experimental（实验版）**运行时（Steam 创意工坊里的
"UE4SS Experimental (Palworld)" + PalSchema，含 `MemberVariableLayout.ini`，或兼容的 GitHub
release）。F10 游戏控制台不可用，所有交互都通过 UE4SS GUI 中的 `PalworldEditor` 页签和浮动窗口
完成。

## 环境搭建及构建与验证

### 前置依赖

- **Visual Studio 2022**（最新版），勾选 *"使用 C++ 的桌面开发"*（Desktop development with C++）
  工作负载——提供 MSVC（`cl.exe`）和 Ninja。C++23 通过 `/std:c++latest` 启用，因此需要较新的
  VS 2022；
- **CMake ≥ 3.26**，在 PATH 中；
- **Git**，在 PATH 中（供 `scripts/setup.ps1` 使用）；
- **Rust stable（`cargo` / `rustc`）**。虽然 preset 关闭 `UE4SS_VERSION_CHECK` 且不构建独立 UVTD
  程序，当前 RE-UE4SS 的 `UE4SS` target 仍会构建 Rust 实现的 PatternSleuth 依赖。

所有构建命令都必须在 **MSVC 环境**中运行——即 "x64 Native Tools Command Prompt for VS 2022" 或
VS Developer PowerShell——以保证 `cl.exe` 和 `ninja` 在 PATH 中。

### 常用命令

需要 PowerShell 7。推荐通过脚本加载 VS x64 环境；直接执行 CMake 时仍需自行准备开发者环境。

```powershell
pwsh scripts/setup.ps1                        # 首次获取 UE4SS 和递归子模块
pwsh scripts/setup.ps1 -Update                # 显式更新到上游 main
pwsh scripts/build.ps1 -Test                  # MSVC，build/msvc；构建两个 DLL 并运行测试
# 完全退出游戏后复制两个 DLL
pwsh scripts/deploy.ps1 -InstallDirectory 'F:/Games/Palworld'
```

已有可用 UE4SS 安装时，只替换 UE4SS.dll 与 PalworldEditor main.dll，不更新代理、布局/签名、
配置或其他 mod。首次安装运行时和游戏适配由兼容发行包或创意工坊完成。自定义加载路径必须通过
-RuntimeDirectory 指定实际工作目录，详见 [README 更新与部署参数](../../game-configs/Palworld/README.md#更新与部署参数)。
升级后使用新的 -BuildDirectory，并在部署时传入相同目录。子模块跟随父提交，禁止独立 --remote 更新。
普通配置/构建/部署不更新 UE4SS；不要删除旧构建产物。deploy-ue4ss 是 deploy 的兼容别名。
游戏运行时 DLL 被固定到进程退出，必须完全退出游戏后部署。

### 验证一次改动

提交前至少执行：

```powershell
cmake --build --preset ninja-msvc-x64 --target format-check PalworldEditor PalworldEditorTests PalworldEditorCommonTests PalworldEditorModLifecycleTests PalworldEditorBaseResourceSharingTests PalworldEditorRemotePalboxTests PalworldEditorCaptureOverrideTests PalworldEditorReviveTimerTests PalworldEditorFishingBoostTests PalworldEditorWaypointTeleportTests
ctest --test-dir build/msvc --output-on-failure
git diff --check
```

九个纯 C++ 测试 target/CTest 覆盖不依赖 Unreal 的参数方向判定、卸载清理调度、物品目录、技能目录、技能编辑
服务、配置、资源池、能力判断、恢复账本、远程终端、捕获覆盖、复活计时、钓鱼圣手账本与标记传送决策和生命周期逻辑。
反射调用、ImGui 和 Palworld 存档效果仍需游戏内端到端验证。

构建并部署后启动 Palworld 1.0。UE4SS 控制台应出现 `PalworldEditor loaded (v1.7.0)`；打开
UE4SS GUI 的 `PalworldEditor` 页签后应能看到浮动窗口。至少验证：物品扫描与本地化标签、背包读取、
数字键高亮队伍帕鲁后点击"选择当前帕鲁"、切换高亮目标时保持锁定但暂停写入、启动后自动加载完整技能
目录、点击"刷新技能列表"不崩溃、两个技能下拉框都可选择、主动/被动名称跟随游戏语言、已装备主动技能
数值可映射为标签、被动技能新增/替换/删除且可按类别筛选并着色、分类完成前仅"全部"可选而分类后五个
类别可切换、两个四词条预设只在点击"应用预设"后执行且可差量写入/失败回滚，以及主动技能装备/替换/
清空。属性编辑还应验证四项帕鲁之魂强化均可在 0–20（包括两个边界）内独立修改；浓缩 0 星和运行时
最大星级、雄性/雌性均可独立写入并在重读后保持，伙伴技能等级随浓缩 Rank 更新；工作适应性只强化物种
原有方向，以绝对永久附加值编辑并由独立按钮和安全域提交，合计等级只读显示。点击应用前不写入、不消耗
帕鲁之魂，重新召唤或重开详情页后值仍保持；任一字段不可访问或写后重读不一致时必须整笔拒绝或回滚。
形态的"正在场上"判断必须比较本地 Holder `TryGetSpawnedOtomoHandle` 与选中 Handle，不得使用可能
残留的 Actor。场景中保留一只野生帕鲁时，编辑目标仍必须是下一次按 E 会召唤的队伍帕鲁。若 mod 未
加载，检查安装路径、`dlls/main.dll` 命名，以及 `enabled.txt`/`mods.txt`。还应重复退出世界/重进
存档，确认加载期间请求被清空、原目标仅保留显示、重新选择前无法写入，并且 LoadMap 不再崩溃。还应
确认无论是否已确认目标，空闲等待至少 10 秒都不再解析队伍 Holder；数字键切换不会静默改变锁定目标，
提交修改时会立即重查并拒绝错误目标。远程终端还应验证：圈内判定以世界设置 `BaseCampAreaRange`
（视觉建造圈）为准，不使用随据点等级膨胀的据点模型 `AreaRange`；战斗中禁用读取
`APalCharacter::bIsBattleMode` 属性；`Push` 返回全零 GUID 时先报"已请求打开"并在 600ms 确认窗口内
随界面出现转为成功、超时才记失败（两种路径各验证一次，且都不得停用域）；单机全基地仍可正常选中
（公会过滤不应误排除自有基地）。资源共享还应验证：默认关闭且不跨进程持久化；关闭时工厂/建造
界面性能与未启用资源功能一致；开启后反复打开工厂和建造菜单不再持续卡顿，另一据点箱子中的材料变化
能由原生容器引用直接反映到预览；首次打开建筑菜单时图标即可选择，无需先打开炉子；制作最大数量与
真实可制作数量一致且不会把同一箱子计算两次；制作/建造能消费同公会另一已加载据点的普通箱子材料；
材料不足时不扣除；关闭开关与 LoadMap 后恢复原版行为；食物箱、运输、自动生产和箱子 UI 不共享；
修理明确显示不可用；同一世界内关闭后重新开启时自动重新建立持久登记图；移动、瞄准、打开/关闭菜单
和空闲等待期间目录尝试次数不得增长，日志不得出现联合反复恢复/重建；首次按 B 打开建造菜单应立即
可建造，无需先打开任意制作设施；从菜单进入放置预览、连续放置和提交扣料期间登记边数保持稳定。
新建/拆除/流送普通箱子后只出现一次结构事件驱动的目录校准，新增/删除边按帧预算逐步收敛，不能把
已注入边再次识别为原生来源；关闭、LoadMap 和重新进入存档后所有本 Mod 登记边都被恢复。不要与
IntegratedStorage、UBIM Lite、BlueprintResearch 等修改相同资源路径的 mod 同时测试。

捕获覆盖还应验证：默认关闭且关闭时没有捕获 Hook；开启后普通帕鲁仍可正常捕获，Boss/不可捕获目标
能够进入捕获流程，启用强制成功率后实际捕获成功；解锁与强制两个开关相互独立——仅强制时普通帕鲁
必捕且 Boss/不可捕获目标仍按原版拒绝（含对 NPC 投球仅跳过、无字段写入），只关其一功能不整体失效；
一次投球结束、关闭开关、LoadMap 和热卸载时原字段均被恢复且 Hook 被注销。由于 `SetupInternal` 与
最终捕获判定的实际时序无法由 dump 证明，必须在游戏内确认瞬时事务覆盖窗口确实包含游戏读取点；若
无效，不得仅凭静态构建宣称功能完成。

复活计时移除还应验证：默认关闭且关闭时零写入；开启后终端倒地帕鲁立即复活（PalBoxReviveTime=0）；
关闭开关、切图与热卸载后原值恢复且重读一致；设置实例被世界重建时恢复按"无需恢复"处理而不是报错；
目标暂不可用时等待重试，字段缺失时本世界安全停用。

钓鱼圣手还应验证：默认关闭且关闭时零写入；开启后咬钩等待归零、捕获进度一次即满（无小游戏直接
钓起）；关闭开关恢复四个字段原值且重读一致——仅恢复当前值仍等于本功能覆盖值的字段（激活期间
被游戏或其他 mod 改过的字段不得用陈旧快照覆盖）；目标子系统不可用时按 2 秒节流重试、连续 15
次后进入 waiting 停止尝试（重新切换开关或切图后重试），不得逐帧扫描对象注册表；切图后新世界
使用原生值（账本不跨世界）；热卸载时按瞬态恢复（目标已销毁视为无需恢复）；字段布局漂移时本
世界安全停用且开关不可再写入。目标发现必须保留 UE4SS 父类链匹配以支持 FishingSystemClass 配置的
Blueprint 派生类，并排除 CDO/archetype；有世界锚时只接受唯一同世界候选，无锚时只接受唯一有效候选，
候选缺失或歧义按暂不可用处理，不得用 UObject InternalIndex 猜测世界归属。

标记传送还应验证：地图放置至少两个自定义标记后按 F7 传送至水平距离最近的一个（直接落点、无黑屏
过渡）；到达点为标记原始坐标加 ArrivalHeightOffset（默认 0 = 标记地面高度；非零偏移须单独实测）；传送不删除、不修改任何标记（曾实现"传送后自动删除标记"，但地图控件图标 TMap 在活跃 Slate 状态下结构移除多次实测崩溃、收起后重开地图又重建，需求已整体移除；到达标记会霸占最近选择，连续传送需在地图中手动删除或远离该标记）；
地面高度经 LineTraceSingle（通道 0）校正，标记 Z 不可靠、追踪未命中时拒绝传送而不是落图下方；目标区块按世界流送异步加载——远距目标（>100m）首追踪可能命中未加载占位高度，须走"先行到达最佳已知高度 + 1.2s 后静默校正"两段式（近距直接落地；不再空投，常见远距场景第一跳即落地零降落），验证远/近两种距离各一次；贴地校正的目标高度与跳过比较基线都必须携带触发时的 ArrivalHeightOffset（非零偏移经远距传送 + 校正后保持不变；首追踪即正确时不得执行二次放置）；每次放置（近距直落/远距空投/贴地校正）后必须调用 SetNoFallDamageHeightLastJumpedLocation 重置下落起点（游戏按 LastJumpedLocation 与落点差值结算坠落伤害，K2_TeleportTo 的角色路径重置对此无效、实测仍受伤）；传送统一用无扫掠 SetActorLocation；引擎拒绝不可达目标时给出提示；骑乘/地牢/战斗门控按配置拦截，
门控状态不可读取时按拦截处理（fail-closed）；无标记、世界未同步时给出对应提示；
LoadMap 后域停用解除；结构不兼容时本世界安全停用。传送原语为 `AActor:K2_SetActorLocation`（bSweep=false 无扫掠精确放置，落点由地面追踪+离地间隙保证）；`K2_TeleportTo` 带路径扫掠，玩家到目标直线穿山时会在阻挡点停下放入地形（实测首次入地、二次正常），不得回退；
`PalSyncTeleportComponent:SyncTeleport` 为有状态序列原语，从 EngineTick 前置
相位调用即使参数/归属/守卫全对齐参考实现仍三次实测内部 -1 崩溃，本 mod 不得回退使用。

还应从桌面连续冷启动游戏多次，确认进入主界面前不会调用技能目录反射导致崩溃；进入存档、Common
主背包就绪后目录应自动加载当前语言名称，手动刷新仍能正常工作。实际帧时间改善必须在游戏内测量。
还应在分别启用捕获覆盖、爪钩覆盖、无限堆叠与资源共享后执行 UE4SS 热重载：卸载线程有界等待
EngineTick 在游戏线程恢复覆盖并注销业务 Hook；立即执行一次，失败后每 2 秒重试，总尝试次数（含
首次）最多 5 次，成功后立即停止，耗尽次数后不得继续反射轮询。Hook 注销失败（`UnregisterHook`/
`UnregisterCallback` 返回 false 或抛出）不得被当作成功：回调门先行钝化后，失败绑定保留在登记器中
（含仍注册的回调 id）供重试，按瞬态清理失败处理——阻止本次销毁但不永久锁存，某次重试清空注册表
后即恢复销毁资格；残留判定必须以 `unregister_all()` 的非零返回值为准（它同时涵盖绑定与脚本
分发器滞留，`empty()` 只查绑定数组看不见后者）；滞留的钝化脚本分发器在重新注册前必须先完成注销，
运行期重新启用时若滞留绑定仍清不空则按域安全停用处理，不得当作"已注册"静默放行。清理失败区分瞬态与永久：账本型
失败（爪钩/堆叠/复活计时/资源共享）与反射异常为瞬态，按上述日程重试；捕获事务恢复失败为永久
（pending 事务已丢弃、无法挽回），立即锁存并让等待线程马上得到失败结论，但重试日程为其余瞬态
失败域继续。等待结果三态——成功（销毁实例）、判定失败（存在不可恢复损失**或尝试次数耗尽**）与
超时（10 秒内未得出结论）均放弃销毁，保留实例与已固定 DLL
到进程退出，不得在清理未完成时释放对象；日志必须区分判定失败与超时，且判定失败内部区分
"不可恢复损失"与"尝试耗尽"两种成因（处置相同，仅诊断粒度）；重试总预算必须完整落在
10 秒等待窗口内（dllmain 有 static_assert 固化）。卸载请求发出后，保留的 LoadMap 回调必须立即
钝化，GUI tab 也不得再渲染或提交请求，不得让失败后遗留的旧实例重新进入世界生命周期。日志不得
出现非游戏线程 `ProcessEvent`、残留回调、死锁或访问已卸载 DLL。析构中的
`RuntimeCallbackGate::deactivate_and_wait()` 只是排空在途全局回调（保护实例生命周期），与卸载
线程 `wait_for_unload_cleanup` 的清理等待是两个不同的等待，不得混淆或合并。由于 UE4SS 将失效
的全局回调闭包交给独立 GC 线程延迟销毁，而 `CppMod` 会立即 `FreeLibrary`，本 Mod 在构造时固定
自身 DLL 到进程退出；热重载只重建实例与 Hook，不承诺重新映射已替换的 DLL 文件。进程退出路径
不以热重载结果替代验证。

## 项目架构

根工程按游戏配置加载 UE4SS 和 mod。公共 CMake 约定见 [框架说明](../../README.md)。

**UE4SS 的三元组（triplet）构建系统 + Ninja。** RE-UE4SS 定义了它自己的构建 "triplet"
（`Game__Shipping__Win64`、`CasePreserving__Dev__Win64`……），由它们驱动编译宏定义（`UE_GAME`、
`UE_BUILD_SHIPPING`、`PLATFORM_WINDOWS` 等）的组合——只有当 `$<CONFIG>` 等于某个 triplet 时这些
宏才会生效。Ninja 是单配置（single-config）生成器，所以 preset **显式设置**
`CMAKE_BUILD_TYPE=Game__Shipping__Win64`（即 UE4SS 的默认值）。**必须显式设置**：RE-UE4SS 拉取的
imgui 依赖里，其 examples 含有 `if(NOT CMAKE_BUILD_TYPE) set(CMAKE_BUILD_TYPE Debug ... FORCE)`；
若不显式指定，这个默认就会"赢"，使 `$<CONFIG>` 变成 `Debug` 而不匹配任何 triplet，UE4SS 的关键
宏不会被定义，编译会失败。这就是输出 DLL 落在 `build/msvc/Game__Shipping__Win64/bin/` 的原因。

**Mod 入口点契约**（`mods/PalworldEditor/src/mod/dllmain.cpp`）：`PalworldEditorMod` 继承
`RC::CppUserModBase`，设置元数据并重写 `on_update`、`on_unreal_init`；`on_update()` 保持为空，
`on_unreal_init()` 注册 EngineTick 与 LoadMap 前/后回调；DLL 导出 `start_mod()`（构造实例）和
`uninstall_mod()`（销毁实例）。日志用 `RC::Output::send<LogLevel::Verbose>(STR("...{ }...\n"))`
（底层是 `std::format`；`STR()` 会选择正确的字符宽度）。全局 EngineTick/LoadMap Hook 只在
`on_unreal_init()` 注册；资源 UFunction Hook 仅在共享开启且世界可访问时按需解析并注册，关闭共享
或 LoadMap 前立即注销。对象查找、反射读写和 `ProcessEvent` 只允许在 EngineTick/对应 UFunction
游戏线程回调内执行。

**三层分层。** ① 纯值领域层（`inc/` 下 `*_editor.hpp`、`*_service.hpp`、`*_catalog.hpp`、
`*_state.hpp` 等）：只依赖标准库，承载值、快照、请求、队列、校验、账本、帧预算等全部决策逻辑；
② 游戏线程适配层（`src/` 下 `pal_*.cpp`、`*_gateway.cpp`）：在 EngineTick 或对应 UFunction 回调
内做反射查找与读写；③ UI 层（`src/mod/editor_ui.cpp` 与各业务模块 `src/*/*_ui.cpp`）：ImGui 回调只做展示与输入。

**线程模型。** ImGui 回调与游戏线程之间只传递标准库快照、互斥锁保护的请求参数和原子请求标志。
所有 UObject 指针都视为非拥有句柄；跨帧状态不得持有 UObject 指针或 Unreal 数组地址，解析得到的
`UObject*` 只在当次回调内使用。

## 针对幻兽帕鲁游戏 mod 的架构及契约

### 业务模块

- `inc/game/pal_game.hpp`：背包、物品和帕鲁 UObject 反射访问；
- `inc/items/item_catalog.hpp`：本地化物品标签、搜索、去重和索引；
- `inc/skills/`：主动/被动技能目录、被动技能分类规则、编辑服务、四词条预设、显式目标锁定与世界代次
  状态；`active_skill_definitions.hpp` 由 `game-configs/Palworld/tools/generate-active-skill-definitions.ps1` 从
  Palworld 1.0 UHT dump 生成，不读取运行时 `UEnum` 内存布局，更新 Palworld/UHT dump 后必须重新
  运行生成脚本；
- `inc/pal_stats/pal_stat_editor.hpp` + `src/pal_stats/pal_stats.cpp`：属性编辑领域与 `SaveParameter`/原生
  setter 的事务适配；
- `inc/pal_identity/` + `src/pal_identity/pal_identity.cpp`：Alpha、Lucky、觉醒三维形态编辑；
- `inc/pal_revive/` + `src/pal_revive/pal_revive.cpp`：队伍帕鲁复活的反射适配与结果分类；
- `inc/grappling_hook/` + `src/grappling_hook/grapple_cooldown_gateway.cpp`：爪钩冷却覆盖与恢复；
- `inc/capture_override/` + `src/capture_override/`：投球期间捕获限制的瞬时覆盖、恢复与 Hook 生命周期；
- `inc/revive_timer/` + `src/revive_timer/`：终端复活计时移除的单字段可逆覆盖与恢复账本；
- `inc/fishing_boost/` + `src/fishing_boost/`：钓鱼圣手（即时钓鱼无小游戏）——作用于随世界生命周期的
  `UPalFishingSystem.CatchBattleParameter` 四个 float 字段（咬钩等待归零、捕获进度一次即满），
  快照→写入→重读验证→失败回滚的完整事务；切图对象销毁后账本自动失效（新世界原生值），
  关闭开关与卸载时恢复原值，结构漂移本世界安全停用；
- `inc/waypoint_teleport/` + `src/waypoint_teleport/`：传送至最近自定义地图标记（CustomMarkers 读取
  + 最近标记纯值选择 + K2_SetActorLocation 无扫掠放置）；
- `inc/pal_remote_palbox/remote_palbox.hpp` + `src/pal_remote_palbox/`：远程终端纯值层（按键上升沿
  状态机 300ms 防连点、基地选择策略）与游戏线程运行时；
- `inc/base_resource_sharing/` + `src/base_resource_sharing/pal_base_resources.*`、
  `src/base_resource_sharing/pal_base_resource_runtime.*`：同公会跨据点制作/建造材料共享；
- `inc/common/` + `src/common/`：多个模块实际复用的反射参数 RAII、签名判断和 Hook 登记原语；
- `src/mod/dllmain.cpp`：mod 生命周期、ImGui 和线程间请求交接；
- `src/*/*_ui.cpp`：各业务模块的 ImGui 界面。

### 反射与目标锁定契约

当前技能目标从唯一属于本地控制器的队伍 Holder 解析，用户点击"选择当前帕鲁"后以
`FPalInstanceID.InstanceId` 和目标代数锁定；只有再次点击该按钮才会切换编辑目标。数字键切换不自动
清空选择；空闲时无论是否已确认目标都不执行当前帕鲁解析。选择和编辑请求会在同一 EngineTick 立即
解析，编辑消费前仍会重新校验当前 GUID，不一致或瞬时解析失败时拒绝写入。GUI 与游戏线程之间不传递
或缓存 `UObject*`，技能 GUI 快照仅在可观察值变化时发布。LoadMap 前置回调递增世界代次、清空所有
待处理操作并撤销写权限；后置回调只恢复读取和目录刷新。原目标 GUID/名称仅用于显示，进入新世界后
必须再次点击"选择当前帕鲁"，技能编辑请求还必须匹配提交时的世界代次。

主动技能目录不读取运行时 `UEnum` 内存布局，而是使用
`game-configs/Palworld/tools/generate-active-skill-definitions.ps1` 从 Palworld 1.0 UHT dump 生成的数值/Raw ID 表。
主动和被动名称由 `PalUIUtility` 按游戏当前语言查询，`PalPlayerInventoryData` 只作为当帧本地化
世界上下文；上下文暂不可用时目录回退为 Raw ID。两个目录区段分别维护可用状态、错误和旧目录回退，
一类失败不禁用另一类。启动时物品扫描属于初始化工作：进入世界后通过 `PalUtility:GetItemIDManager`
解析 `PalStaticItemDataAsset.StaticItemDataMap` 的完整 Raw ID，主数据尚未就绪时才回退已加载
UObject 扫描；所有 Map 地址和 UObject 指针只在当次 EngineTick 使用；回退目录按世界每 2 秒重试且
最多 15 次，成功后立即停止。技能目录及本地化反射必须等待玩家 Common 主背包容器有效，并且只在
现有 2 秒刷新到期或手动请求时检查该安全门；手动刷新不能绕过安全门。这些初始化工作不是常驻逐帧
解析。

被动技能分类选择器在新增/替换流程中以"类别 + 技能"两级下拉框呈现，分类来源是
`PalPassiveSkillManager:GetSkillData` 的 `Rank` 与 `AddWorldTreePal`：`AddWorldTreePal` 为真判定
传说，否则按 `Rank` 划分负面（<0）、极品（≥4）、稀有（3）和普通。分类只在被动目录成功刷新后由
增量任务驱动，每个 EngineTick 最多读取 8 个 ID 且受 500 微秒软预算约束，并在每次 `ProcessEvent`
后检查时间。单个 `GetSkillData` 返回假只把该技能标为未知（仅出现在"全部"），不终止任务；成功读取
的 `{Raw ID -> 元数据}` 纯值缓存保留到 mod 卸载，手动刷新只重试新 ID 与先前失败 ID。分类完成前
只有"全部"可选；任务的结构性错误若发生在已有可用分类之后，界面保留旧具体类别可用并提示"正在使用
上一次成功分类"。LoadMap 前取消任务、撤销分类写权限但保留成功缓存。中文名与 Raw ID 搜索在所有
类别中生效；切换类别清空已选技能但保留搜索文本。

属性编辑契约：帕鲁之魂直接写入 Rank 字段并调用 `OnRep_SaveParameter` 刷新；浓缩同步
`Rank`/`RankUpExp`，伙伴技能等级由 Rank 派生只读显示。工作适应性面板直接编辑
`GotWorkSuitabilityAddRankList` 中的绝对永久附加值，合计等级由原生基础读数与附加值相加显示，提交
时以相对当前值的有符号差值调用 `SetWorkSuitabilityAddRank` 增量写入；物种原本不具备的方向不能新增。
工作适应性拥有独立安全停用域，不会因验证失败而禁用基础属性。任一字段不可访问或写后重读不一致时
对应领域整笔拒绝或回滚，基础属性、工作适应性与形态的安全停用域彼此独立。

形态修改契约：Alpha 通过原生数据库确认的普通/`BOSS_` CharacterID 配对切换（特殊塔主、团本与捕食
者 Boss 不配对）；Lucky 写入 `IsRarePal`，觉醒写入 `bIsAwakening`，三者可任意组合且不消耗材料。
只允许在目标帕鲁已收回时执行；出战判断以本地 Holder `TryGetSpawnedOtomoHandle` 为准，不使用可能
残留的 Actor 对象。写后重读失败时整笔回滚。

远程终端契约：按键触发采用上升沿状态机 + 300ms 防连点 + 进行中保护；圈内判定读取世界设置
`BaseCampAreaRange`（视觉建造圈，通过 `PalUtility:GetGameSetting` 获取），不使用随据点等级膨胀的
据点模型 `AreaRange` 属性，世界设置不可读时按拦截处理而不是回退；战斗中禁用读取
`APalCharacter::bIsBattleMode` 属性（`IsInCombat` / `IsInBattle` 函数名在 Palworld 1.0 不存在）。
地牢/骑乘/战斗门控启用时，对应状态不可读取（函数或属性缺失、签名漂移）按拦截处理（fail-closed），
不视为安全放行。基地候选先按本地公会过滤（`GetGroupIdBelongTo` 与本地公会 GUID 逐一比对，归属或
本地公会不可读时拦截），基地选择策略为纯值函数：优先玩家所在圈，否则最近据点。`PalHUDService:Push`
可异步完成（界面已入栈时返回 GUID 仍可能全零）：返回非零 GUID 立即确认成功；全零进入 600ms 有界
确认窗口（每 150ms 复查 PalBox 自身界面类是否已在 HUD 栈内可见——按缓存类路径精确匹配，不接受
任意可见菜单，防止玩家同期打开的其他界面造成误确认；确认中再次触发热键/GUI 请求会被合并且不计
失败），窗口内界面出现即确认，超时才记失败且
不停用域；HUD 反射同时校验 `FClassProperty::MetaClass`、参数对象与 Push 参数的类身份兼容。

### 资源共享契约

跨据点资源共享通过 `PalBaseCampManager:GetBaseCampIds` / `TryGetModel` 读取同公会据点，再从
`PalBaseCampModel.ModuleArray` 的 `PalBaseCampModuleItemStorage.ContainerInfos` 筛选 `Chest` 类型
普通仓储；每个原生来源项都必须通过 `PalMapObjectManager:FindConcreteModel` 解析到已加载
ConcreteModel。该功能不使用全局 `FindAllOf`，不扫描或写入 `ItemSlotArray` / `StackCount`，也没有
物品数量预览缓存。

共享实现是世界代次内持续存在、可逆的公会仓储登记图：对每个同公会目标仓储模块，使用
`OnAvailableConcreteModel_ServerInternal` 登记其他据点已加载的普通箱子；目标据点自己的原生容器
不重复登记。制作和建造都只依赖 Palworld 原生仓储关系，不再修改本地主背包 `InventoryMultiHelper`，
也不再把联合绑定到建筑或制作菜单生命周期。菜单关闭、进入放置预览、连续建造和提交扣除期间不得恢复
或重建联合。

`OnAvailableConcreteModel_ServerInternal` 与 `OnNotAvailableConcreteModel_ServerInternal` 的
pre-hook 在参数仍由引擎持有时读取 ConcreteModel 身份，并只查询由上一次安全目录建立、完成登记/注销
后增量维护的排序纯值索引；不得在 Hook 内遍历模块或 `ContainerInfos`。索引必须区分同公会普通仓储、
同模块非普通仓储和其他公会模块；重复可用/不可用通知与被忽略容器不得触发校准，稳定状态无法安全解析
参数时必须 fail-closed。post-hook 不解引用参数对象。`PalBaseCampModel:OnRep_ModuleArray` 只在
初始化明确等待仓储结构时唤醒，稳定状态下周期性的无变化复制必须忽略。所有 Hook 回调内都不得发现
目录、遍历容器或修改数组。下一次 EngineTick 重新发现一次安全目录、剔除边账本中已注入到目标模块的
容器，再计算期望边与已应用边的最小差量，避免把本 Mod 的注入结果当成原生来源并递归扩张。新增/删除
每帧最多执行 4 条，并受 500 微秒软预算限制；每次 `ProcessEvent` 后检查时间。初始化或校准期间到达
的任意数量结构通知只合并成一次后续校准，不得清空正在收敛的差量；当前差量完成后最多再发现一次目录。
持久联合进入 `ready` 后，空闲 EngineTick 只做常量时间阶段判断，不存在 8 秒或其他周期性校准、定时
扫描、后台线程和逐帧容器遍历。

Hook 清单不得包含 `GetBuildObjectDataArrayForUIDisplay`、`IsExistsMaterialForBuildObject`、
`PalUIInGameMainMenuBuildModel:Setup` / `Dispose`、`PalBuilderComponent:ChangeMode` 或
`PalUserWidget:OnClosed`。可选的 `PalUIBuildModel:OnOpenMenu` 与
`PalUIConvertItemModel:Initialize` 只在初始化等待安全上下文时允许触发一次重试，不建立或恢复联合。
`RequestBuild_ToServer` 与 `StartProduction` 只做当前世界代次和持久联合阶段的常量时间检查，不执行
UObject 查找、目录发现、数组读写或日志。所有必需 Hook 已注册后不得继续 5 秒注册轮询；可选 Hook
缺失不阻止稳定状态。

每条由本 Mod 新增的边只保存目标/来源据点 GUID、容器 GUID、ConcreteModel 所有者 GUID 和目标模块
对象全名。登记前后必须验证目标容器为精确 0→1 且只在原序列尾部追加；异常立即调用原生注销接口回滚。
若回滚无法验证，必须把可能已新增的边纳入账本并安全停用本世界制作和建造共享。注销必须验证精确 1→0
且其他序列不变；ConcreteModel 已卸载时只能删除账本对应的精确数组项并调用 OnRep。恢复失败造成的
本世界安全禁用不能通过切换开关绕过；关闭开关仍必须进入 restoring 阶段尽力清理剩余账本。每次安全
目录发现还必须把已发现目标模块中的实物登记与边账本交叉验证：实物边缺失时删除陈旧账本并按期望差量
补回；目标模块未发现时保留账本恢复责任。空差量校准不得打印 `persistent storage graph prepared`，
避免把无操作事件表现成持续扫描。

暂未加载的普通箱子不阻塞已加载部分：不可用事件删除相应跨据点边，可用事件重新建立。跨帧只保存 GUID、
对象全名、纯值计划和标准库账本，不持有 UObject 或 Unreal 数组地址。首次启用但世界上下文/仓储模块
尚未就绪时，只进入等待状态；后续结构事件或低频菜单就绪事件触发下一次尝试，不得逐帧重试。

本地权限必须满足 `IsServer && !IsDedicatedServer`。关闭开关、LoadMap 前置和卸载都先按账本恢复持久
登记，再注销资源 Hook。制作、建造、修理能力独立显示；修理在 Palworld 1.0.1 中保持不可用。Verbose
日志只记录目录发现和持久图差量准备/恢复耗时。资源共享与爪钩无冷却都是本次游戏进程内的动态开关，
每次 DLL 加载默认关闭，不读取、创建或写入 `config.ini`。不要与 IntegratedStorage、UBIM Lite、
BlueprintResearch 或等价的仓储登记/材料路径 mod 同时启用。热卸载无需用户预先关闭开关；卸载线程
只请求并等待 EngineTick，由游戏线程按"立即一次、失败后每 2 秒、总尝试次数（含首次）最多 5 次"
的有界策略恢复账本并注销业务 Hook；本模块恢复失败属瞬态（账本保留恢复责任），仅捕获事务恢复
失败为永久并立即终结等待，析构线程自身不得访问 Unreal。

**部署契约。** C++ mod 位于 `Pal/Binaries/Win64/ue4ss/Mods/PalworldEditor/dlls/main.dll`，
使用 enabled.txt 或现有 mod 配置启用。game-configs/Palworld/delivery.cmake 的 deploy 只依赖 UE4SS 与 PalworldEditor，
然后复制两个 DLL；不构建 proxy，不安装全量资源。deploy.ps1 可单独部署已有构建结果。
部署前检查游戏进程及文件占用，不覆盖加载器、适配文件、mods.txt/json、其他 mod 或用户配置。
不提供安装事务或自动回滚；失败后保持游戏关闭，修复问题并重新部署两个 DLL。
详情与参数以 README.md 的“更新与部署参数”为准。

## 工具链（clangd / clang-tidy / clang-format）

`.clangd`、`.clang-tidy`、`.clang-format`、`.editorconfig` 和 `.gitattributes` 负责编辑器内的分析
与格式化；行尾统一为 LF。

clangd 读取 `build/msvc/compile_commands.json`（preset 里设置了 `CMAKE_EXPORT_COMPILE_COMMANDS=ON`）。
本工程用 MSVC 构建，所以该文件里记录的是 `cl.exe` 调用，clangd 会自动把它们翻译成自己的 clang-cl
前端——不需要单独的 clang 工具链。修改 `CMakeLists.txt` 或新增源文件后，请重新运行
`cmake --preset ninja-msvc-x64` 来刷新它。

- clang-tidy 通过 `.clang-tidy` 在 clangd 内部运行；target 只选择 `mods/` 下的翻译单元，第三方头
  文件仍会被解析，但 `HeaderFilterRegex: 'mods[/\]'` 会抑制其常规诊断。Windows 下 `tidy-check` 是
  单进程批量执行，解析 RE-UE4SS/Unreal 头文件可能耗时较长；
- 如果 clangd 报 "system header not found" / 找不到 Windows SDK，请允许它查询 MSVC 驱动——例如
  VS Code：`"clangd.arguments": ["--query-driver=C:/Program Files/Microsoft Visual Studio/**/Hostx64/x64/cl.exe"]`。

## 权威参考资料

- 官方模板：https://github.com/UE4SS-RE/UE4SSCPPTemplate
- 创建 C++ mod：https://docs.ue4ss.com/guides/creating-a-c++-mod.html
- 安装 C++ mod：https://docs.ue4ss.com/dev/guides/installing-a-c++-mod.html
- RE-UE4SS（框架 + 构建系统）：https://github.com/UE4SS-RE/RE-UE4SS
- Palworld 1.0 运行时：https://github.com/UE4SS-RE/RE-UE4SS/releases ,
  https://steamcommunity.com/workshop/filedetails/?id=3625223587
- Palworld 资料：https://pwmodding.wiki ,
  https://github.com/KURAMAAA0/PalModding/blob/main/ItemIDs.txt ,
  https://github.com/Okaetsu/PalSchema ,
  https://github.com/deafdudecomputers/PalworldSaveTools
