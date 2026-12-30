# 框架优化计划与验收

## 第十一批　CMake First 迁移基线

开发分支从 `97ef8fe` 开始迁移。离线测试及 Palworld 10 项、PhantomBladeZero 2 项、
Example 2 项 CTest 已在迁移前重新通过。第十批的 ZIP 与恢复隔离测试记录见下文。

| 旧能力 | 接管模块 | 回归要求 |
| --- | --- | --- |
| 工具链与配置 | Presets、Game.cmake | 保留三个构建缓存，拒绝混用游戏和提交 |
| 依赖 | UE4SS.cmake | 锁定完整提交与子模块，保护修改，独立检出 |
| 编译与测试 | CMake、CTest | 每个 mod 注册测试，禁止缺失、禁用和空清单 |
| 普通 ZIP | Package.cmake | 保留三个条目、版本及 DLL 哈希，失败不覆盖旧包 |
| 发布 | CMake Workflow | 输入双检、头文件跟踪、凭据与产物复核 |
| 交付 | 公共 Windows 工具 | 显式操作，停机、白名单、备份、回滚和旧凭据恢复 |
| 新建和追加 | 复制示例并登记 | 新游戏不需改根工程，验证双 mod |
| 旧暂存目录 | 保留原文件 | 不再自动清理历史文件，标准 clean 只处理构建输出 |

## 第十二至三十一批　实现与验证

| 批次 | 实现 | 验证 |
| --- | --- | --- |
| 12–15 | [预设](../CMakePresets.json)、[Schema V2](../cmake/Game.cmake)、[锁定依赖](../cmake/UE4SS.cmake) 和 CTest | 三组预设复用了旧缓存。隔离验证了指定种子、自动复用、拒绝脏检出及保留本地改动 |
| 16–17 | [普通打包](../cmake/Package.cmake) 和 [发布凭据](../cmake/Release.cmake) | 逐一对照 ZIP 内 DLL、版本、锁定提交和 SHA-256，注入缺失测试后旧 ZIP 的哈希和修改时间不变 |
| 18–20 | [公共 Windows 交付工具](../tools/Delivery.ps1)，删除旧入口和游戏脚本 | PBZ 单 Mod 33 项、双 Mod 34 项隔离场景通过。Palworld 和双 Mod 模拟游戏均通过更新、锁定、恢复与配置保护检查 |
| 21 | [独立公共库](../framework/CMakeLists.txt) 和 [测试](../framework/tests/framework_tests.cpp) | 单独配置运行 1 项测试，两个 UE4SS 版本均完成编译 |
| 22–23 | [反射元数据](../framework/include/modfw/reflection/property.hpp) | 两款游戏复用类指针、整型属性、结构名称和堆数组检查。PBZ 仍拒绝 CDO 和销毁中对象，Palworld 保留结构大小与业务约束 |
| 24–25 | [帧预算](../framework/include/modfw/core/frame_budget.hpp) 和 [注销结果](../framework/include/modfw/runtime/hook.hpp) | 覆盖零时长、边界及超时。注销结果区分成功、拒绝和异常，ID 所有权留在游戏内 |
| 26–28 | 盘点输入、UI、请求与快照，删除已迁移的重复代码 | Palworld 的焦点门控与键盘处理没有等价 PBZ 消费者。ImGui 初始化时机、快照所有权及注销失败策略不同，维持独立 |
| 29–30 | [最小与只读示例](../examples/Example) 和 CMake Tools 预设 | 每个示例均通过 DLL 导出检查。调试符号路径随活动构建目录变化，未实机操作 IDE |
| 31 | 离线检查、编译、格式、CTest、静态分析与打包 | Palworld 10、PBZ 2、Example 4 项全部通过。三种配置分别在 PATH 无 pwsh 时完成普通 ZIP。tidy-check 完成，存在警告，未启用 warnings-as-errors |

可复现操作见 [快速开始](../README.md)。Windows x64 开发者环境下可单独测试公共层。
此流程不检出 UE4SS，也不需要游戏安装。

```shell
cmake -S framework -B build/framework -G Ninja
cmake --build build/framework --target framework-tests
```

在独立工程中登记 DemoOne 和 DemoTwo 后，`package-DemoTwo` 未重写 DemoOne。
PBZ 另一个隔离工程追加 ExtraTools，单、双 Mod 完整包分别含 11 和 13 个条目，全部与运行目录一致。
真实 PBZ 配置只登记 PBZEditor。已有恢复凭据按原始文件集合恢复。
测试用的本地依赖已有 Git 对象，未实测无缓存联网下载。
从旧缓存升级时先运行对应的 `-check` 工作流，使对象依赖记录使用迁移后的公共头路径。

## 第三十二批　待真实游戏验证

请分别记录版本、UE4SS 提交、操作步骤和日志，确认切图、重入、异常及退出时的行为。
重点核对 Palworld 的技能数组元素宽度及符号、PBZ 背包和目录的分帧处理、两个游戏的注销失败路径。
游戏内帧耗时尚无新测量结果。

Palworld 在注销前清除回调 ID 并记录失败，PBZ 在成功后清除 ID，失败时保留实例。
两种所有权策略保持独立。当前仅完成两版编译和离线测试。下表的运行时项目均需实测。

| 游戏 | 加载与反射 | 切图与退出 | 注销失败与热卸载 |
| --- | --- | --- | --- |
| [Palworld](../mods/PalworldEditor/AGENTS.md) | 核对背包、技能、返回对象和动态数组，不兼容签名拒绝调用 | 检查重入世界后的请求与待恢复状态 | 核对失败日志、回调停用、重试上限与销毁条件 |
| [PBZ](../mods/PBZEditor/AGENTS.md) | 核对物品数量、原生增减与重读，确认日志无参数析构错误 | 切图后旧快照失效，恢复记录不丢失 | 核对失败时保留实例、回调失活及不重复注册 |

## 第一至十批历史基线

迁移前的完整设计及回归记录可在 `97ef8fe` 的同名文档中查看。下表记录首次引入独立检出的基线。

| 游戏 | 源码检出 | 本轮验证提交 | 构建目录 |
| --- | --- | --- | --- |
| [Palworld](../game-configs/Palworld/game.json) | `build/dependencies/Palworld/` | `ed993e5f` | `build/msvc/` |
| [Example](../examples/Example/game.json) | `build/dependencies/Example/` | `ed993e5f` | `build/example/` |
| [PhantomBladeZero](../game-configs/PhantomBladeZero/game.json) | `build/dependencies/PhantomBladeZero/` | `1ceefac8` | `build/pbz/` |
