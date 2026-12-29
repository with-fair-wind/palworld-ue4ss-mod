# UE4SS C++ Mod 开发框架

用一个根工程开发多个游戏的 C++23 mod。每个游戏独立选择 UE4SS 版本、构建目录和发布方式。
日常操作从 `mod.ps1` 进入，省略 `-Game` 时默认选择 Palworld。

| 游戏 | Mod | 默认构建目录 | 依赖与部署 |
| --- | --- | --- | --- |
| [Palworld](game-configs/Palworld/README.md) | PalworldEditor | `build/msvc` | 独立检出，只更新已有运行时与 mod 的两个 DLL |
| [PhantomBladeZero](game-configs/PhantomBladeZero/BUILD.md) | PBZEditor | `build/pbz` | 父仓库锁定版本，校验凭据，支持初装与恢复 |
| [Example](game-configs/Example/game.json) | ExampleMod | `build/example` | 最小模板，验证 DLL 导出，不部署 |

## 快速开始

在 Windows 安装 PowerShell 7、Visual Studio x64 C++ 工具与 Windows SDK、CMake ≥ 3.26、
Ninja、clang-format、Git for Windows 和 Rust stable。从仓库根目录执行。

```powershell
pwsh mod.ps1 list
pwsh mod.ps1 setup   -Game Example
pwsh mod.ps1 build   -Game Example
pwsh mod.ps1 test    -Game Example
pwsh mod.ps1 package -Game Example
```

`test` 会构建 mod、检查格式并运行该游戏注册的所有测试。`package` 自动完成这些检查。
默认使用 4 个编译任务，可传 `-Jobs 2` 降低内存占用。`-Mod <名称>` 可选择单个构建或打包目标，
测试仍覆盖整个游戏配置。上述操作只写入开发目录。

普通包位于 `<构建目录>/packages/<Mod>-v<版本>.zip`，解压到已有 UE4SS 的 `Mods/` 下。
包内包含 `<Mod>/dlls/main.dll`、`enabled.txt` 和记录版本、UE4SS 提交及 DLL 哈希的 `build-info.json`。
普通打包直接写入临时 ZIP，校验后替换成品，不再复制一份 DLL 到暂存目录。
旧版暂存文件用 `pwsh mod.ps1 clean -Game Example` 预览，确认后加 `-Apply`。
只处理配置默认目录下与当前版本 ZIP 内容一致的已知文件，跳过重解析点、未知文件和内容有差异的副本。
PBZ 还可用 `pwsh mod.ps1 package -Game PhantomBladeZero -Runtime` 生成完整运行包。

## 新建游戏和 mod

```powershell
pwsh mod.ps1 new -Game MyGame -Mod MyEditor
pwsh mod.ps1 setup -Game MyGame
git add game-configs/MyGame mods/MyEditor
pwsh mod.ps1 test -Game MyGame
pwsh mod.ps1 package -Game MyGame
pwsh mod.ps1 add -Game MyGame -Mod MyTools
git add game-configs/MyGame mods/MyTools
pwsh mod.ps1 package -Game MyGame -Mod MyTools
```

`new` 从 [ExampleMod](mods/ExampleMod) 生成一份游戏配置、一个 CMake 文件和一个 C++ 入口。
只接受未使用的目录名。提交时把新增文件纳入 Git，格式工具只处理已跟踪的当前 mod 和共享头文件。
新游戏默认只支持开发与打包，适配文件及部署参数需按游戏实际情况补齐。

`add` 自动写入现有配置的 `mods`，默认版本为 `0.1.0`。已存在的 mod 目录会被拒绝。
PBZ 等带签发凭据的游戏需同步调整提供方的交付清单，因此不支持自动追加。
手动接入已有源码时，在 `mods/<Mod>/` 添加以下 CMake 声明，并在 `game.json` 中登记名称和版本。

```cmake
ue4ss_add_mod(MyEditor src/dllmain.cpp)
ue4ss_test_exports(MyEditor)
# 有纯值测试时可继续注册
# ue4ss_add_test(MyEditorRules MyEditor.Rules tests/rules.cpp)
```

`ue4ss_add_mod` 自动链接 UE4SS 和公共头文件，并从配置提供 `MODFW_VERSION` 字符串。
`ue4ss_test_exports` 检查 `start_mod` 与 `uninstall_mod`。
`ue4ss_add_test` 注册不链接 UE4SS 的 C++ 测试。测试只在 mod 的 CMake 中声明一次。

## 依赖与配置

旧项目根目录有 `RE-UE4SS/` 时，先运行 `pwsh mod.ps1 setup -Game Palworld -Migrate`，
再运行 `pwsh mod.ps1 test -Game Palworld` 重新配置。迁移不会更新版本或删除原有构建产物。
若有本地工作、独有提交、stash 或冲突的 CMake 缓存，先保留这些内容并处理冲突。

- `schemaVersion` 固定为 1。`buildDirectory` 是独用的 `build/<目录>`，`mods` 是非空的名称到版本映射。
- `dependency: checkout` 的统一检出位置是 `build/dependencies/<Game>`。
  可用 `commit` 固定 40 位提交。未固定时首次获取 main，后续只在显式 `setup -Update` 时更新。
  未固定的检出可以在首次获取或更新时用 `-Ref` 指定分支、标签或提交。
  首次获取 main 会核对远端版本。指定完整提交时，可直接复用同版本的完整本地检出及其递归子模块。
  其他工作区可用 `-SeedDirectory <已有检出> -Ref <40位提交>`，每个游戏独立维护源码和版本。
  CMake 的第三方依赖与 Rust 包仍可能需要联网。
- `dependency: gitlink` 从 `game-configs/<Game>/RE-UE4SS` 初始化父仓库指定的提交及递归子模块，
  禁止单独更新。PBZ 还会核对 [适配清单](game-configs/PhantomBladeZero/manifest.json)。
- 游戏或依赖版本发生变化后，保留旧产物并传 `-BuildDirectory build/<新目录>`。后续测试、打包和部署沿用同一目录。
- `delivery` 默认不启用。`existing-runtime` 需要 `binaryDirectory` 与 `processes`，
  `verified-runtime` 使用游戏专属校验、组装和恢复流程。详见两个现有配置。

## 显式部署

完全退出游戏后操作。`deploy` 使用已有构建结果，PBZ 先运行 `package` 获取有效凭据。
初装 PBZ 会写入代理、配置和适配文件。备份和游戏必须位于同一卷。
恢复时传入实际生成的凭据路径。

```powershell
pwsh mod.ps1 deploy  -Game Palworld -InstallDirectory 'F:/Games/Palworld'
pwsh mod.ps1 install -Game PhantomBladeZero -InstallDirectory 'D:/Games/PBZ'
pwsh mod.ps1 deploy  -Game PhantomBladeZero -InstallDirectory 'D:/Games/PBZ'
pwsh mod.ps1 restore -Game PhantomBladeZero -Receipt 'build/deploy-backups/<id>/receipt.json'
```

Palworld 可用 `-RuntimeDirectory` 指定实际工作目录，不会覆盖代理、设置或其他 mod，也不自动备份。
旧的 `scripts/setup.ps1`、`scripts/build.ps1 -Test`、`scripts/deploy.ps1` 和 `deploy-ue4ss` 仍可用。

## 构建系统与验证

在 VS x64 开发者终端可以直接使用 `ninja-msvc-x64`、`pbz`、`example` 三个预设。
自定义游戏由脚本传入 `UE4SS_GAME`，无需增加预设。保持 `Game__Shipping__Win64` 构建类型。

| CMake 目标 | 行为 |
| --- | --- |
| `game-mods` | 构建所选游戏的 mod |
| `game-tests` | 构建测试所需目标 |
| `game-check` | 检查格式和测试清单并运行 CTest，缺失、禁用、失败或零测试时报错 |
| `package-mod` / `package-<Mod>` | 先检查再打包全部或单个 mod |
| `package-runtime` | 按已验证凭据组装完整运行包，目前仅 PBZ 支持 |

执行 `pwsh tests/framework_tests.ps1` 可离线验证模板、配置和测试失败路径。
生命周期、实际反射读写及帧时间仍需按照各游戏清单实测。
[框架优化计划与验收](docs/framework-plan.md) 记录模块边界及后续工作。
