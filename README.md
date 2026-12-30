# UE4SS C++ Mod Framework

使用 CMake、Ninja 和 CTest 开发 Windows x64 的 UE4SS C++23 Mod。每个游戏独立锁定 UE4SS，
一个游戏可以登记多个 Mod。配置、构建、测试和打包只在开发目录产生输出。

## 快速开始

在安装了 Visual Studio C++ 桌面工作负载和 Windows SDK 的 **MSVC x64 开发者终端**打开仓库。
需要 CMake 3.26+、Ninja、Git for Windows、Rust stable 和 clang-format。首次初始化需要网络或本地依赖。
PowerShell 7 仅用于完整运行包、显式交付及其隔离测试。普通 ZIP 可直接用 CMake 生成。

```shell
cmake --preset example
cmake --build --preset example
ctest --preset example
cmake --build --preset example --target package-mod
```

| 预设 | 游戏和 Mod | 构建目录 | 一步完成配置、编译、格式及测试 |
| --- | --- | --- | --- |
| `palworld` | [PalworldEditor](game-configs/Palworld/README.md) | `build/msvc` | `cmake --workflow --preset palworld-check` |
| `pbz` | [PBZEditor](game-configs/PhantomBladeZero/BUILD.md) | `build/pbz` | `cmake --workflow --preset pbz-check` |
| `example` | [ExampleMod 和 FrameworkExample](examples/Example) | `build/example` | `cmake --workflow --preset example-check` |

用 `cmake --list-presets=all` 查看预设。Visual Studio 打开文件夹，VS Code 安装 CMake Tools，
选择配置预设和生成目标。CLion 可配置同一 MSVC x64 工具链。个人路径写入 Git 忽略的
`CMakeUserPresets.json` 或使用本地 `-D` 参数。普通构建预设并行度为 4，可用 `--parallel 2` 调低。

## 构建和发布

```shell
cmake --build --preset palworld --target PalworldEditor
cmake --build --preset palworld --target game-check
cmake --build --preset palworld --target package-PalworldEditor
cmake --workflow --preset palworld-release
cmake --workflow --preset pbz-release
```

- `game-mods` 构建当前游戏所有 Mod。`game-tests` 编译测试，`ctest --preset ...` 运行已编译测试。
  `game-check` 同时构建两者并拒绝空清单、缺失、禁用、失败测试和格式错误。
- `package-mod` 和 `package-<Mod>` 先检查，再将 DLL、`enabled.txt` 和含 SHA-256 的 `build-info.json`
  写到 `<构建目录>/packages/<Mod>-v<版本>.zip`，校验后替换成品。可解压到已有运行时的 `Mods/`。
- `pbz-release` 额外验证编译输入和 Ninja 头文件依赖，生成发布凭据及完整运行包。
  PBZ 普通包和完整包均验证凭据。只需普通包时按 [PBZ 发布说明](game-configs/PhantomBladeZero/BUILD.md) 分步执行。
- `format-check`、`tidy-check` 只检查，`format`、`tidy` 会改源码。格式检查只覆盖已纳入 Git 的文件。
  `clean` 是标准构建清理，不用于删除历史 ZIP、旧暂存目录或恢复备份。

## 接入游戏和 Mod

1. 从 [最小示例](examples/Example/ExampleMod) 复制 `CMakeLists.txt` 与 `src/` 到 `mods/MyEditor/`，
   把两处文件中的 `ExampleMod` 替换为 `MyEditor`。
2. 新游戏将示例 `game.json` 复制到 `game-configs/MyGame/game.json`，将 `mods` 替换为 `{"MyEditor":"0.1.0"}`，
   确认 `ue4ss.commit` 为目标游戏适用的完整提交。追加已有游戏时只需在该游戏 `mods` 中登记新名称和版本。
3. 将新增文件纳入 Git，再使用预设或独立目录构建。追加游戏无需修改根 CMake 或共享预设。

```shell
cmake --preset msvc-x64 -DUE4SS_GAME=MyGame -B build/mygame
cmake --build build/mygame --target game-check
cmake --build build/mygame --target package-MyEditor
```

```cmake
ue4ss_add_mod(MyEditor src/dllmain.cpp)
ue4ss_test_exports(MyEditor)
# 有纯值规则时增加测试
# ue4ss_add_test(MyEditorRules MyEditor.Rules tests/rules.cpp)
```

[FrameworkExample](examples/Example/FrameworkExample) 展示初始化时的游戏线程检查、只读反射和纯值测试。
`ue4ss_add_mod` 提供 C++23、UE4SS、公共头文件和 `MODFW_VERSION`。每个 Mod 独立登记测试。
`framework/` 维护共用 C++ 原语，`cmake/` 组织依赖、构建、检查和打包，游戏业务留在 `mods/`。
`game-configs/` 只存数据、说明和适配资源。省略 `runtime` 即禁用交付。

## 依赖与升级

首次配置在 `build/dependencies/<Game>` 检出锁定版本和子模块。优先复用相同提交的本地 Git 对象，
也可以用 `-DMODFW_SEED=D:/path/to/checkout` 指定独立干净的检出。工作树和引用不共享。
已有完整依赖时可传 `-DMODFW_OFFLINE=ON`，同时提前准备 CMake 和 Cargo 缓存，并为 Cargo 设置
`CARGO_NET_OFFLINE=true`。不会自动覆盖本地改动。

修改锁定版本后，保留旧构建目录，使用新目录显式同步。PBZ 还要核对适配清单和版本基线。

```shell
cmake --preset palworld -B build/msvc-next -DMODFW_UPDATE=ON
cmake --build build/msvc-next --target game-check
```

## 显式交付

完全退出游戏和服务器。游戏和 `build/deploy-backups` 需要同卷。
Palworld 仅更新已安装的目标 DLL。PBZ 需先发布，初装使用 `deploy-install`，日常使用 `deploy`。
仅在明确需要恢复时选择对应备份。示例路径需要换成本机实际位置。

```shell
cmake --preset palworld -DMODFW_INSTALL_DIR=F:/Games/Palworld
cmake --build --preset palworld --target deploy
cmake --preset palworld -DMODFW_RECEIPT=F:/repo/build/deploy-backups/ID/receipt.json
cmake --build --preset palworld --target deploy-restore
```

## 验证

```shell
cmake -P tests/framework_tests.cmake
pwsh -NoProfile -File tests/delivery_tests.ps1
```

再运行三个 `-check` 工作流。完整运行包和回滚需另跑 [PBZ 隔离测试](game-configs/PhantomBladeZero/BUILD.md)。
[迁移与验收记录](docs/framework-plan.md) 区分自动化检查和真实游戏内验证。
