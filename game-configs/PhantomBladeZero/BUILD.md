# PBZEditor 0.2.0

PBZEditor 支持背包数量编辑、物品目录和按名称或 ID 搜索。进入存档后按 Ctrl+O 打开页签。迁入的 PBZ 提交为 `c2febe3`。[游戏适配来源与验证记录](README.md)

## 构建与打包

从仓库根目录执行。PBZ 的依赖由 `game-configs/PhantomBladeZero/RE-UE4SS` gitlink 固定，打包时与适配清单中的 `testedUE4SSCommit` 核对。

```powershell
pwsh scripts/setup.ps1 -Game PhantomBladeZero
# 手动开发流程，在 VS x64 开发者 PowerShell 执行
cmake --preset pbz
cmake --build --preset pbz --target UE4SS proxy PBZEditor PBZItemTests
ctest --test-dir build/pbz --output-on-failure

# 准备发布时验证构建输入、头文件依赖、测试与产物，签发凭据
pwsh game-configs/PhantomBladeZero/scripts/build.ps1
cmake --build --preset pbz --target package-PBZEditor
```

完整运行包位于 `build/pbz/packages/`，组装文件位于 `build/pbz/runtime/PhantomBladeZero/`，构建凭据为 `build/pbz/build-info.json`。

## 部署与恢复

退出游戏后，在 `game-configs/PhantomBladeZero/scripts/` 使用 `install-runtime.ps1 -InstallDirectory <游戏根>` 初装。日常更新使用同目录的 `deploy.ps1`，或配置 `PBZ_INSTALL_DIR` 后显式构建 `deploy-pbz`。恢复使用 `deploy.ps1 -Restore <receipt.json>`。游戏根须包含 `platform/steam/PBZ.exe`，并与仓库备份目录同卷。

完整构建完成后，用 `pwsh tests/pbz/deploy_tests.ps1 -EvidenceDirectory <已存在的目录>` 运行隔离部署测试。测试会暂时改动并恢复受测文件，应与编辑和构建错开。
