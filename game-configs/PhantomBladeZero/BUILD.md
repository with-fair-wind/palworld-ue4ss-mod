# PBZEditor 0.2.0

PBZEditor 支持背包数量编辑、物品目录和按名称或 ID 搜索。进入存档后按 Ctrl+O 打开页签。迁入的 PBZ 提交为 `c2febe3`。[游戏适配来源与验证记录](README.md)

## 构建与打包

常用入口为 `pwsh mod.ps1 setup -Game PhantomBladeZero`、`pwsh mod.ps1 test -Game PhantomBladeZero` 和
`pwsh mod.ps1 package -Game PhantomBladeZero -Runtime`。去掉 `-Runtime` 为每个 mod 生成独立 ZIP，也可追加 `-Mod PBZEditor` 只打包主 mod。
两种发布方式都先完成凭据校验。旧的 `package-PBZEditor` 目标现在与其他游戏一致，只生成 mod 包。
以下为等价的手动运行包流程。

从仓库根目录执行。PBZ 的依赖由 `game.json` 的完整提交 固定，打包时与适配清单中的 `testedUE4SSCommit` 核对。

```powershell
pwsh mod.ps1 setup -Game PhantomBladeZero
# 手动开发流程，在 VS x64 开发者 PowerShell 执行
cmake --preset pbz
cmake --build --preset pbz --target UE4SS proxy PBZEditor PBZItemTests
ctest --test-dir build/pbz --output-on-failure

# 准备发布时验证构建输入、头文件依赖、测试与产物，签发凭据
pwsh mod.ps1 package -Game PhantomBladeZero -Runtime
```

完整运行包位于 `build/pbz/packages/`，组装文件位于 `build/pbz/runtime/PhantomBladeZero/`，构建凭据为 `build/pbz/build-info.json`。

## 追加 Mod

`pwsh mod.ps1 add -Game PhantomBladeZero -Mod ExtraTools` 会生成新目录并登记版本。
将新增文件加入 Git 后重新执行完整打包。发布凭据验证所有已登记 DLL 和实际编译对象的头文件依赖。
每个 mod 的 `dlls/main.dll` 和 `enabled.txt` 都会进入运行包。初装包含新增标记，
日常部署只替换现有 DLL，遇到缺失文件时拒绝写入。旧版双 DLL 恢复凭据仍只恢复原有文件。
移除 mod 时请保留原备份对应的配置，使用新构建目录，避免误清理暂存文件。

## 部署与恢复

退出游戏后，在仓库根使用 `pwsh mod.ps1 install -Game PhantomBladeZero -InstallDirectory <游戏根>` 初装。日常更新使用 `pwsh mod.ps1 deploy -Game PhantomBladeZero -InstallDirectory <游戏根>`，或配置 `PBZ_INSTALL_DIR` 后显式构建 `deploy-pbz`。恢复使用 `pwsh mod.ps1 restore -Game PhantomBladeZero -Receipt <receipt.json>`。游戏根须包含 `platform/steam/PBZ.exe`，并与仓库备份目录同卷。

完整构建完成后，用 `pwsh tests/pbz/deploy_tests.ps1 -EvidenceDirectory <已存在的目录>` 运行隔离部署测试。测试会暂时改动并恢复受测文件，应与编辑和构建错开。
