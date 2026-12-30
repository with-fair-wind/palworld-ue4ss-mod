# PBZEditor 0.2.0

PBZEditor 支持背包数量编辑、物品目录和按名称或 ID 搜索。进入存档后按 Ctrl+O 打开页签。迁入的 PBZ 提交为 `c2febe3`。[游戏适配来源与验证记录](README.md)

## 构建与打包

在 MSVC x64 开发者终端运行 `cmake --workflow --preset pbz-check` 完成开发检查。
执行 `cmake --workflow --preset pbz-release` 同时生成普通包、完整运行包和构建凭据。
仅制作普通包时使用以下步骤，任何一步失败均应停止。

```shell
cmake --preset pbz
cmake --build --preset pbz-begin
cmake --build --preset pbz-finish
cmake --build --preset pbz --target package-mod
```

`pbz-begin` 失效旧凭据并记录输入。`pbz-finish` 构建 UE4SS、代理、Mod，完成测试和头文件依赖校验，
重新核对输入后生成 `build/pbz/build-info.json`。两种包均拒绝过期凭据。
使用 `package-PBZEditor` 可以只生成该 Mod 的 ZIP。`package-runtime` 生成完整运行包，需要 PowerShell 7。
成品位于 `build/pbz/packages/`，运行文件位于 `build/pbz/runtime/PhantomBladeZero/`。

`game.json` 的 UE4SS 提交必须与 `manifest.json` 的 `testedUE4SSCommit` 一致。配置还锁定清单原始字节的 SHA-256。
变更基线前逐项复核游戏 FileVersion、Steam 版本、来源包、布局和签名，禁止直接更新哈希跳过适配验证。
新增 Mod 在 `mods/` 添加工程并登记版本，纳入 Git 后重新发布并显式初装。旧备份只恢复原文件集合。

## 部署与恢复

游戏根须包含 `platform/steam/PBZ.exe`，与仓库备份目录同卷。完全退出游戏后，
执行 `cmake --preset pbz -DMODFW_INSTALL_DIR=D:/Games/PBZ` 设置路径，再明确选择一个操作。

| 目标 | 行为 |
| --- | --- |
| `cmake --build --preset pbz --target deploy-install` | 初装代理、设置、适配、运行时及已登记 Mod |
| `cmake --build --preset pbz --target deploy` | 仅更新已存在且有启用标记的 DLL，保留设置和适配 |
| `cmake --build --preset pbz --target deploy-restore` | 先用 `cmake --preset pbz -DMODFW_RECEIPT=<绝对凭据路径>` 指定实际恢复凭据 |

完整发布后用 `pwsh -NoProfile -File tests/pbz/deploy_tests.ps1 -EvidenceDirectory <已存在的目录>`
运行隔离测试。测试暂时改动并恢复受测文件，须与编辑、编译和打包错开。游戏内清单见
[开发约定](../../mods/PBZEditor/AGENTS.md)。
