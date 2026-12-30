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

以下为第一至十批历史记录，当前操作见 [README](../README.md)。

## 第一批已完成的工程能力

| 顺序 | 改动 | 验收方式 |
| --- | --- | --- |
| 1 | 修复空测试成功及先打包后执行测试的问题 | `tests/framework_tests.ps1` 覆盖空清单、漏注册、禁用、失败及通过，ZIP 目标依赖 `game-check` |
| 2 | 统一用户入口和依赖选择 | `mod.ps1 list` 可查看所有游戏，`setup` 仅按配置的完整提交初始化依赖 |
| 3 | 统一 CMake 和版本来源 | 增加 mod 只改游戏清单和 mod 自身文件，DLL 与 ZIP 共用配置版本 |
| 4 | 分开 mod 包和运行包 | 检查三款配置的普通 ZIP 内容，PBZ 额外核对源码、产物、头文件依赖和完整包 |
| 5 | 共享稳定的 C++ 原语 | 两个真实 mod 共用参数方向判定和 Windows DLL 固定，方向测试覆盖全部 16 种标志组合 |
| 6 | 隔离游戏业务与恢复策略 | Palworld 保留双 DLL 部署，PBZ 使用隔离目录模拟安装、失败与恢复 |
| 7 | 验证新游戏接入 | 在隔离目录生成 Demo，并用 Example 的真实 DLL 检查两个 UE4SS 导出 |

## 第二批　独立依赖与对象复用

| 游戏 | 源码检出 | 本轮验证提交 | 构建目录 |
| --- | --- | --- | --- |
| [Palworld](../game-configs/Palworld/game.json) | `build/dependencies/Palworld/` | `ed993e5f` | `build/msvc/` |
| [Example](../examples/Example/game.json) | `build/dependencies/Example/` | `ed993e5f` | `build/example/` |
| [PhantomBladeZero](../game-configs/PhantomBladeZero/game.json) | `build/dependencies/PhantomBladeZero/` | `1ceefac8` | `build/pbz/` |

当前三个配置均在 `game.json` 中锁定完整提交。PBZ 还需与
[适配清单](../game-configs/PhantomBladeZero/manifest.json) 一致。

- 本地 Palworld 检出已从旧根目录迁移。PBZ 原子模块已在第六批迁入同一依赖目录。
- 初始化可使用相同提交的本地 Git 对象，子模块也独立克隆。未共享可写工作目录。
  隔离项目中，Demo 复用了已有检出，第二份 Example 自动复用 Demo。将该 Example 单独切换至
  `be802251`，其余四个检出的提交、五个 ZIP 和 PBZ 构建凭据保持不变。
  暂时移开 Demo 后，Example 与两个子模块均通过 `git fsck --full`。
- 复用范围限于 UE4SS 及其子模块。CMake 和 Rust 依赖仍各自管理。

## 第三批　打包与清理

- 普通 ZIP 从 DLL 直接写入临时文件，校验后替换成品。`clean` 预览旧版暂存文件，
  `clean -Apply` 只删除默认构建目录中与对应 ZIP 一致的已知文件，不清空目录。
  离线测试覆盖内容不同、未知文件、重复清理与自定义路径拒绝。
- PBZ 初装与更新共用一个交付脚本。`install` 明确选择完整安装，`deploy` 仅更新已有的运行时 DLL 和已登记 mod DLL。
  失败直接传回公共入口。完整运行包保留独立的来源、头文件、产物和恢复凭据检查。
- 已验证三个默认配置的普通包、PBZ 完整运行包及 31 个隔离交付与恢复场景。

## 第四批　反射原语与运行时验收

两版 UE4SS 的 `InitializeStruct` 与 `DestroyStruct` 都转发至引擎虚函数。
[公共参数管理](../framework/include/modfw/function_params.hpp) 统一检查数量、方向、静态维度和字段边界，
按参数区与属性区的较大值分配对齐存储，限制为 1 MiB。纯值测试覆盖标志组合、越界、负值、
异常对齐和空参数。PBZ 另行要求原生函数并排除不可用对象。对象路径、字段类型及状态恢复仍由游戏负责。

Palworld 在注销前清除回调 ID 并记录失败，PBZ 在成功后清除 ID，失败时保留实例。
两种所有权策略保持独立。当前仅完成两版编译和离线测试。下表的运行时项目均需实测。

| 游戏 | 加载与反射 | 切图与退出 | 注销失败与热卸载 |
| --- | --- | --- | --- |
| [Palworld](../mods/PalworldEditor/AGENTS.md) | 核对背包、技能、返回对象和动态数组，不兼容签名拒绝调用 | 检查重入世界后的请求与待恢复状态 | 核对失败日志、回调停用、重试上限与销毁条件 |
| [PBZ](../mods/PBZEditor/AGENTS.md) | 核对物品数量、原生增减与重读，确认日志无参数析构错误 | 切图后旧快照失效，恢复记录不丢失 | 核对失败时保留实例、回调失活及不重复注册 |

## 第五批　空工程验收

在独立的 Git 工作区中只放入框架文件和 ExampleMod 模板，初始没有 `game-configs`。
按 [快速开始](../README.md) 执行以下流程，未修改根 CMake 或其他游戏配置来注册 Demo。

```powershell
pwsh mod.ps1 new -Game Demo -Mod DemoOne
pwsh mod.ps1 setup -Game Demo
git add game-configs/Demo mods/DemoOne
pwsh mod.ps1 test -Game Demo
pwsh mod.ps1 package -Game Demo
pwsh mod.ps1 add -Game Demo -Mod DemoTwo
git add game-configs/Demo mods/DemoTwo
pwsh mod.ps1 package -Game Demo -Mod DemoTwo
pwsh mod.ps1 package -Game Demo
```

本轮首次初始化还通过 `-SeedDirectory` 指定已有 Example 检出。DemoOne 和 DemoTwo 都从源码编译，
均通过 `start_mod` 和 `uninstall_mod` 导出检查。单独打包 DemoTwo 没有重写 DemoOne。
临时写入错误版本、注入失败的 CTest 后，命令均返回失败，两个成品的 SHA-256 和修改时间保持原值。
还原测试后全量打包通过，两个 ZIP 的版本、提交与 DLL 哈希和实际构建一致。

## 第六至十批　结构与可复用性

| 批次 | 实施结果 | 验收要点 |
| --- | --- | --- |
| 6 | 所有检出统一在 `build/dependencies/<Game>`，移除父仓库子模块和旧迁移开关 | PBZ 主提交、Unreal 和 patternsleuth 提交不变，独立检出均已检查完整性 |
| 7 | 配置目录只保留声明、适配资源和说明，按交付类型生成 CMake 目标 | 游戏专属策略留在 [PBZ 提供方](../scripts/providers/PhantomBladeZero.ps1)，数据生成器归入 PalworldEditor |
| 8 | 合并依赖初始化、工具链和构建入口，移除旧部署文件回退逻辑 | 检查每个 mod 的实际编译对象，保留 PBZ 关键头文件的显式最小依赖清单 |
| 9 | 共用严格的 Windows UTF-8 转换和独立的 [公共测试](../tests/framework_tests.cpp) | PBZ 保留 8192 个 UTF-16 码元的上限，每个 mod 必须单独注册测试 |
| 10 | [最小示例](../examples/Example) 独立存放，带凭据的运行包随 `mods` 清单扩展 | 测试单包、完整包、启用标记、非法恢复清单和旧版双 DLL 恢复 |

`scripts/` 下的五个公共脚本分别负责配置、依赖、构建、打包和既有运行时部署。
独立的游戏提供方保留版本、适配和恢复规则。所有日常命令从 `mod.ps1` 进入。
当前没有共用请求队列和生命周期基类。两款游戏的回调失败处理、快照所有权和恢复条件不同。

## 第十批验收记录

- `pwsh tests/framework_tests.ps1` 通过。三个正式配置的格式和 CTest 通过，共 14 项
  （Palworld 10 项、PBZ 2 项、Example 2 项，均包含一次 Framework.Common）。
- 普通隔离工程从空的游戏配置目录开始，生成 DemoOne、追加 DemoTwo，
  单独打包和全量打包通过。新项目无需修改根 CMake、公共脚本或其他游戏配置。
- PBZ 隔离工程追加 ExtraTools，原项目保持单 mod。两个工程的完整包分别含 11 和 13 个文件，
  逐项与运行目录核对。独立包的版本、UE4SS 提交与 DLL 的 SHA-256 一致。
- `tests/pbz/deploy_tests.ps1` 在单 mod 与双 mod 配置下分别通过 33 项和 34 项场景，
  包括旧版双 DLL 凭据、未登记的 mod 和额外 DLL 对应的损坏备份条目。
  两次测试均在隔离夹具中执行，未写入真实游戏安装。

## 下一步

优先完成上表的游戏内验证，分别记录游戏版本、UE4SS 提交、日志和复现步骤。
之后再根据两款游戏的实际共同需求决定是否继续提取能力。维持游戏线程边界，不在空闲帧增加反射轮询。
