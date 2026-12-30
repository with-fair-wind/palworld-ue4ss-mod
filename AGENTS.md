# UE4SS C++ Mod Framework

默认游戏为 Palworld。使用 [README](README.md) 中的 CMake Presets 和 CTest。
每个游戏用 `game-configs/<Game>/game.json` 声明依赖和 mod 版本。
在 `mods/<Mod>/CMakeLists.txt` 使用 `ue4ss_add_mod` 和 `ue4ss_add_test` 或 `ue4ss_test_exports`。
跨游戏共用且语义相同的基础操作放在 `framework/include/modfw/`。业务规则、对象路径和恢复策略留在各 mod。
普通配置、构建、测试、打包不得写入游戏。显式部署时必须保留各游戏的停机、校验和恢复约束。

修改公共层时运行 `cmake -P tests/framework_tests.cmake`，再分别运行 `cmake --workflow --preset <name>-check`（palworld、pbz、example）。
对 Palworld 的修改及涉及该游戏的公共改动必须同时遵守 [Palworld 开发与游戏内验证清单](mods/PalworldEditor/AGENTS.md)。
PBZ 还需遵守 [PBZ 开发约定](mods/PBZEditor/AGENTS.md) 和 [发布流程](game-configs/PhantomBladeZero/BUILD.md)。
不得用本地构建替代游戏内验证。

## 分支与协作流程

- `main` 仅用于发布；开发基线是 `develop`；
- 所有修改必须从 `develop` 切出独立分支，禁止直接在 `develop` 或 `main` 上提交；分支名前缀：
  `feat/`、`fix/`、`docs/`、`chore/`、`refactor/`、`style/`、`test/`、`diag/`；
- 每个修改集 = 分支 → 推送远端 → PR 到 `develop`；合入 `develop` 验证通过后再按发布流程合入
  `main`；本地 `develop` 与 `main` 只用于 `pull` 对齐，不直接提交。

## C++ 编码规范与 doxygen 注释

以 `.clang-format`、`.clang-tidy`、`.editorconfig` 为准（行尾统一 LF、UTF-8、4 空格缩进），手工
编辑后必须与格式对齐：

- `.clang-format`（Google 风格改编）：C++23、4 空格缩进、列宽 100、大括号 Attach、指针对齐
  Left、`IncludeBlocks: Regroup`（std 头 → 尖括号头 → 引号头），`FixNamespaceComments: true`。
  `format` / `format-check` target 处理当前 Mod、示例和公共框架中 Git 跟踪的 C/C++ 文件；
- `.clang-tidy`：启用 bugprone / cert / clang-analyzer / concurrency / cppcoreguidelines /
  misc / modernize / performance / portability / readability 各系列；UE4SS/Unreal 互操作相关
  检查（C 风格转换、`reinterpret_cast`、非 const 全局、成员初始化等）属于刻意豁免。
  `tidy`（写修复）与 `tidy-check`（只读）target 运行于 `compile_commands.json` 中 Mod、示例及公共框架的
  翻译单元；`-DMODFW_CLANG_TIDY_WARNINGS_AS_ERRORS=ON` 可让 `tidy-check` 遇诊断失败；
- doxygen 注释：公共头文件的类型与函数必须有 `@file` + `@brief`（需要时补 `@details`）；参数用
  `@param[in]` / `@param[out]`，返回值用 `@retval` / `@return`，行为约束与前提条件用 `@note`；
  实现文件关键路径同样写简短注释；
- 命名：类型 PascalCase；函数/变量/成员 snake_case（成员尾部 `_`）；编译期常量 `k` 前缀；
  纯查询函数标记 `[[nodiscard]]`；
- 分层约束：纯值领域层只依赖标准库（`<chrono>`、`<optional>`、`<string>` 等），不包含任何 Unreal
  头；Unreal 类型只在游戏线程适配层出现。

### Palworld 运行时反射安全编码规则（强制）

- **运行时元数据是调用依据**：UHT/SDK dump 只用于确认函数名、属性名和生成静态定义，不能作为当前
  进程内存布局仍然兼容的证明。每个 `ProcessEvent` 调用前都必须从实际 `UFunction` 校验完整签名；
  缺少函数、属性或类型不匹配时 fail-closed，不得尝试兼容性猜测或部分调用；
- **禁止手写固定参数布局**：新增或修改反射调用时，不得声明本地 `struct Params` 后直接把地址传给
  `ProcessEvent`，也不得用 `reinterpret_cast`、固定偏移、`memcpy` 模拟参数结构。统一使用
  `pal_game::FunctionParams` 按 `GetParmsSize()` 分配，并由 `InitializeStruct` / `DestroyStruct` 以 RAII
  管理其中的 `FString`、`TArray`、结构体等非平凡字段；
- **签名必须精确验证**：调用前使用 `has_exact_parameter_count` 校验全部 `CPF_Parm` 数量（包括返回
  值），再按属性名、输入/输出/返回方向和具体 `FProperty` 子类逐项验证。整数必须匹配宽度与有无符号，
  枚举必须验证底层数值属性，对象必须验证 `FObjectPropertyBase`，结构体应验证身份与大小，数组还必须
  验证 Inner 类型和不受支持的 allocator 标志；
- **正确解释 Unreal 参数标志**：`const T&` 可能同时带 `CPF_ConstParm`、`CPF_ReferenceParm` 与
  `CPF_OutParm`，语义仍是只读输入；不得把任意 `OutParm` 直接认作可写输出。输入、输出与返回值统一
  通过 `is_input_parameter` / `is_output_parameter` / `is_return_parameter` 和预期属性类型共同判断；
- **通过属性 API 读写**：输入使用 `SetPropertyValueInContainer` 或 `CopyCompleteValue`，输出和返回值
  使用对应 Property getter；动态数组读取使用 `FScriptArrayHelper_InContainer`，不得把参数缓冲区强转为
  `TArray<T>`。数组写路径（Add/Remove）因本 UE4SS 构建未导出
  `FMemoryImageAllocatorBase::ResizeAllocation`（helper 的 freezable 分支无法链接）而按 property 的
  元素大小/对齐直接调用 `FScriptArray::Add/Remove`，并配 `InitializeValue`/`DestroyValue`——与 helper
  的堆数组执行路径语义一致，Palworld 可编辑数组均为堆数组。读取数组前验证 `Num()` 非负且不超过领域
  上限，完成范围校验后才能 `reserve`、遍历或做窄化转换；
- **反射对象都是短期非拥有句柄**：`UObject*`、`UFunction*`、`FProperty*` 与 Unreal 容器地址只在
  当前游戏线程调用链内有效；跨帧只保存 GUID、对象全名和标准库纯值。每次 `ProcessEvent` 后若还要
  继续修改，必须重新解析或至少重新验证目标；对象返回值在使用前再次执行 `pal_game::is_valid`；
- **反射边界不传播异常**：适配层使用 `std::optional`、明确的结果结构或状态枚举报告失败，不让 C++
  异常穿过 UE4SS/Unreal Hook。输出参数在入口先清空，失败不得留下看似可用的半成品结果。

### 反射写事务与回滚规则（强制）

- 所有多步写操作采用“预检并读取原值 → 最小差量写入 → 调用原生 setter/OnRep 通知 → 完整重读验证”
  的顺序；任一步缺少读取能力或签名验证失败时，禁止开始写入；
- 写入后必须比较可观察值，而不是仅以 `ProcessEvent` 已返回作为成功依据。失败时只恢复本事务实际改动
  的字段或数组尾部，再重新通知并验证原快照；不得用清空整个容器等扩大影响面的方式回滚；
- 结果必须区分预检失败、写入成功、已验证回滚和回滚失败。回滚无法验证时保留恢复责任，并安全停用
  对应功能域；不得通过重复点击或切换开关绕过安全停用；
- 基础属性、工作适应性、形态、技能和资源共享等事务保持独立安全域。一个领域失败不能静默污染其他
  领域，也不能把旧快照发布为本次成功结果。

### 性能优化与封装规则

- UObject 查找、函数解析、目录扫描和 `ProcessEvent` 只放在游戏线程的显式请求、初始化安全门或结构
  事件路径；空闲 EngineTick 和 UI 绘制不得反射轮询。批量工作必须设置每帧条数上限与软时间预算，并
  在每次 `ProcessEvent` 后检查预算；
- 跨线程、跨帧缓存只保存经过验证的标准库纯值；不得为减少查找而缓存 UObject、UFunction、FProperty
  或 Unreal 数组地址。低频失败采用有上限、可停止的重试，成功后立即取消；稳定状态不保留定时扫描；
- 只抽取稳定且重复的底层原语：参数 RAII、签名/类型验证和基地管理器等单次公共调用可共享；领域层的
  容错、事务与诊断继续留在各模块。禁止建立可执行任意反射调用的庞大通用框架或“通用事务引擎”；
- 同一实体的关联字段使用单个值结构和单个容器，禁止依靠多个并行 `vector` 的相同索引维持关系。先做
  数量上限校验再预留容量，优先差量更新、值比较和事件驱动，避免无变化快照、重复日志与全量重建；
- 优化必须有游戏内帧时间、调用次数或日志计数依据。没有测量数据时，不新增目录缓存层、UI 过滤缓存或
  主动/被动接口层级；低频代码优先保持直接、可审计，避免以抽象数量代替实际性能收益。

### 新增功能的模块化与复用规则（强制）

- **实现前先做能力盘点**：新增类型、helper、反射适配器、状态机、缓存、配置解析或 UI 控件前，必须用
  `rg` 检查 `inc/`、`src/`、测试、CMake 和本文档中是否已有同类能力。先记录可直接复用、可小幅扩展
  和必须新增的部分；不得通过改名或换目录复制已有逻辑；
- **按三层架构确定唯一归属**：可脱离 Unreal 的规则、状态、请求、快照和算法放在 `inc/<feature>/`；
  UObject 查找、反射读写、Hook 和事务适配放在 `src/<feature>/` 或对应 gateway；ImGui 文件只负责展示
  与收集输入。`dllmain.cpp` 只做生命周期注册、游戏线程编排和模块间请求交接，不得新增领域判断、复杂
  反射流程或大段 UI；
- **依赖只能朝既定方向流动**：纯值领域层不得包含 Unreal/UE4SS/ImGui 头；UI 与其他线程不得直接调用
  `ProcessEvent`；游戏适配层把 Unreal 状态转换为标准库值后再进入领域层。模块之间通过小型、强类型的
  请求/结果/快照接口协作，禁止共享可变全局状态、跨模块访问内部容器或形成循环 include；
- **单一状态所有者**：每项功能的运行状态、世界代次、待处理请求、错误和能力标志必须有唯一所有者。
  UI 显示值从发布快照派生，不另建第二套可写状态；不要在多个 bool、并行容器或不同模块中重复表达同一
  阶段。需要一起传递的关联字段组合成领域结构，返回多个结果时使用命名结果结构而非松散输出参数；
- **优先复用现有最小原语**：对象有效性、`FunctionParams`、签名验证、文本编码、基地反射、目标锁定、
  生命周期门、请求/快照交接和帧预算等已有能力必须优先调用。现有接口只缺少一种受支持类型或一个稳定
  操作时，扩展原组件并补测试，不得在新模块私建近似 helper；
- **抽取公共代码必须语义相同**：只有当两个以上模块具有相同输入输出、线程/生命周期前提、错误语义和
  安全策略时，才抽取公共底层组件。仅代码形状相似但容错或事务不同的流程保留领域适配器，共享更底层
  的单次操作；公共层不得通过大量开关、回调或模板参数同时承载互斥业务；
- **防止公共目录变成杂项箱**：`common/` 只接收无业务归属、契约稳定、被多个模块实际使用的原语；
  单模块 helper 留在该模块的匿名 namespace 或私有实现文件。禁止新增 `utils.hpp`、`helpers.hpp`、
  `manager`、`service locator` 等边界模糊的万能入口；公共 API 保持最小，自包含头文件不泄露实现细节。
  唯一例外是"可测子段 + Unreal 包装"的成对切片：为让纯值判定可脱离 Unreal 头单测，允许把同一反射
  原语组件的布尔/标志判定拆为独立纯值头（如 `parameter_direction.hpp` 之于 `game_reflection.hpp`
  的方向包装），两者视为一个组件——但纯值子段不得独立膨胀，各游戏包装层是它的生产消费者；
- **生命周期接入必须成对**：新 Hook、缓存、事务账本和运行时开关必须明确初始化、LoadMap 前清理、
  LoadMap 后恢复条件、关闭和卸载路径；注册与注销、应用与恢复必须由同一模块负责。不得把清理责任留给
  调用者猜测，也不得因新增功能改变其他模块的安全停用域；
- **优先扩展现有编排，不新增基础设施**：一个功能不得单独引入事件总线、插件注册表、通用仓库层、通用
  状态机或通用事务框架。先用现有请求标志、快照发布、EngineTick 初始化任务和模块私有流程实现；只有
  多个已存在功能出现稳定且可测试的共同契约，并能实际删除重复代码时才升级抽象；
- **测试与构建属于模块的一部分**：纯值决策必须加入现有对应测试 target，或在确有独立生命周期和依赖
  时新增测试 target；新增源文件同步更新 `mods/<Mod>/CMakeLists.txt`。反射/Hook 无法纯测的
  路径必须记录游戏内验证项。完成前检查没有把 UObject 带入纯值头、没有重复 helper、没有新增空闲帧
  轮询、没有遗留未对称清理，并运行格式、相关测试与端到端验证。
