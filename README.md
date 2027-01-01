<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

# AppRoute

按应用转发 macOS 网络流量：每个应用走你自己的 SOCKS5 / HTTP 代理、直连或拦截，规则可按应用、主机和端口匹配。不是 VPN，也不提供代理节点。

Per-app proxy for macOS: send each app through your own SOCKS5 or HTTP proxy, directly, or block it.

> **非官方版本 / Unofficial.** AppRoute 基于 zyonlab 的 [Appidge](https://github.com/zyonlab/appidge) 2.0.2 之后的源码修改，与 zyonlab 无关，未获其认可或支持。AppRoute is a modified version of Appidge. It is not made, endorsed or supported by zyonlab.

## 与 Appidge 的区别

- 更换了名称、图标、Bundle ID 和 App Group。
- 自动升级改用自己的更新源和签名密钥。
- 只包含 macOS 应用，不含官网和授权服务端代码。
- 试用与许可证机制保持原样：默认 7 天试用，校验与购买仍指向 appidge.com。

## 要求

macOS 26 或更高，Apple 芯片（仅 arm64）。首次运行需在系统设置里允许系统扩展。

## 安装与升级

下载 [AppRoute-macos-arm64.dmg](https://cdn.nows.xyz/approute/AppRoute-macos-arm64.dmg)，把应用拖进「应用程序」。

应用每 6 小时检查一次新版本并自动下载，在离开电脑 10 分钟后或退出应用时换上。可在「设置 → 通用」关闭自动升级，或随时用菜单「检查更新…」手动升级。

## 构建

需要 Xcode 27.3 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```sh
bash scripts/check-swift.sh   # Swift package 测试
xcodegen generate
bash scripts/test-ui.sh       # 界面测试，不签名
xcodebuild -project approute.xcodeproj -scheme App -configuration Release build CODE_SIGNING_ALLOWED=NO
```

macOS 只加载带 Network Extension 权限签名的系统扩展，未签名的构建能打开界面，但不能接管流量。

## CI/CD

- `ci.yml`：推送 `main` 或提 PR 时运行 Swift package 测试、界面测试和 SwiftLint。
- `package.yml`：手动运行，或推送与 `project.yml` 中 `MARKETING_VERSION` 一致的 `main-vX.Y.Z` 标签时，生成经 Developer ID 签名和 Apple 公证的 arm64 DMG，保存为 Actions artifact，不创建 Release。推送标签时还会发布到 CDN，已安装的应用随后自动升级。签名使用组织 secrets `APPLE_SIGN_*` / `APPLE_NOTARY_*`。缺少描述文件时只生成文件名带 `unsigned` 的未签名 DMG，不能接管流量。

发布新版本：

1. 在 `project.yml` 增大 `MARKETING_VERSION`，合入 `main`。
2. 在该提交上推送标签：`git tag main-vX.Y.Z && git push origin main-vX.Y.Z`。

`publish` 作业失败时可单独重跑，不必重新构建。已发布的版本不能覆盖，要改内容就换版本号。CDN 上的文件（`https://cdn.nows.xyz/approute/`）：

| 文件 | 用途 |
|---|---|
| `vX.Y.Z/AppRoute-X.Y.Z-macos-arm64.dmg`、`.sha256` | 各版本安装包 |
| `AppRoute-macos-arm64.dmg` | 最新安装包的固定地址 |
| `appcast.xml` | 应用读取的升级清单 |
| `latest.json` | 最新版本信息 |

发布需要 secrets `R2_SECRET_ACCESS_KEY`、`SPARKLE_PRIVATE_KEY`（Ed25519 PEM，与 `App/Info.plist` 的 `SUPublicEDKey` 配对），以及 variables `R2_ACCESS_KEY_ID`、`R2_ACCOUNT_ID`、`R2_BUCKET`、`R2_PUBLIC_URL`。

签名还需要两个仓库 secrets，值为描述文件的 base64（`base64 -i 文件.provisionprofile | pbcopy`）。在 [Apple Developer](https://developer.apple.com/account/resources) 团队 SWKH4B9DH8 里创建 App ID，再各建一个 Developer ID 描述文件，证书选 CI 使用的 Developer ID Application：

| secret | App ID（macOS） | 能力 |
|---|---|---|
| `APPLE_PROFILE_APP` | `xyz.nows.approute` | Network Extensions、System Extension |
| `APPLE_PROFILE_EXT` | `xyz.nows.approute.ProxyExtension` | Network Extensions |

改动 `Extension/`、`Packages/EngineKit` 或 `Packages/IPCContract` 后，要在 `project.yml` 增大 `APPROUTE_EXT_BUILD_NUMBER`，再运行 `sh scripts/check-extension-version.sh --update`。

## 许可证

[PolyForm Noncommercial 1.0.0](LICENSE)，仅限非商业用途。

Required Notice: Copyright 2026 zyonlab (https://appidge.com)
