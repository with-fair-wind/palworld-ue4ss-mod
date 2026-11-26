# UE4SS 多游戏 mod 开发框架

一个 CMake 根工程，每次配置选择一款游戏。各游戏独立选择 UE4SS 版本、构建目录和发布包。默认配置沿用 Palworld。

| 游戏 | preset | mod | UE4SS 来源 |
| --- | --- | --- | --- |
| [Palworld](game-configs/Palworld/README.md) | `ninja-msvc-x64` | PalworldEditor | 首次获取或显式更新上游 |
| [影之刃零](game-configs/PhantomBladeZero/BUILD.md) | `pbz` | PBZEditor | 已验证的父仓库 gitlink |
| 示例 | `example` | ExampleMod | 独立检出，可指定提交 |

## 构建与发布

需要 PowerShell 7、Visual Studio x64 C++ 工具和 Windows SDK、CMake ≥ 3.26、Ninja、clang-format、Git for Windows 和 Rust/Cargo。从仓库根目录执行。配置、构建、测试和打包均可在未安装游戏的机器上完成。

```powershell
pwsh scripts/setup.ps1                         # 默认 Palworld
# 以下使用 VS x64 开发者 PowerShell
cmake --preset ninja-msvc-x64
cmake --build --preset ninja-msvc-x64
cmake --build --preset ninja-msvc-x64 --target game-tests
ctest --test-dir build/msvc --output-on-failure
cmake --build --preset ninja-msvc-x64 --target package-PalworldEditor
```

普通 PowerShell 可用 `pwsh scripts/build.ps1 -Test` 自动加载工具链。Palworld 原有的 `deploy` preset 和 `deploy-ue4ss` 目标继续适用。更新 Palworld 依赖时使用 `scripts/setup.ps1 -Update` 并选择新构建目录。

## 添加游戏

1. 在 `mods/<Mod>/` 添加链接 `UE4SS` 的动态库和测试。目录名与 DLL target 名一致。
2. 添加 `game-configs/<Game>/game.json`，参考 [Example 配置](game-configs/Example/game.json)。`source` 与 `buildDirectory` 指定独用的依赖和构建目录，`mods` 列出各 target 的发布版本，`tests` 列出测试 target。
3. 通过 `-Game <Game>` 使用同一套命令。常用配置可添加 CMake preset。游戏如有特殊安装或适配要求，可提供专用脚本。

```powershell
pwsh scripts/setup.ps1 -Game Example
pwsh scripts/build.ps1 -Game Example -Test -Target package-ExampleMod
```

示例测试检查真实 DLL 的两个 UE4SS 导出。各游戏的 `packages/` 位于各自构建目录内。通用 mod ZIP 解压到已有 UE4SS 的 `Mods/` 后得到 `<Mod>/dlls/main.dll` 和启用标记。包内的 `build-info.json` 记录游戏、mod 版本、UE4SS 提交和 DLL 哈希。PBZ 的完整运行包沿用自己的适配、构建凭据和恢复流程。
