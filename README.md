# WhisperMap 复刻版 — iOS 工程 + GitHub Actions 打包

WKWebView 壳子工程：原生壳只有两页 Swift 代码，全屏打开自带的独立网页版
（`WhisperMapClone/www/`），所有导航功能都在网页里实现。

- App 名：WhisperMap 复刻版
- Bundle ID：`com.mougou.whispermap-clone`
- 版本：1.0.0（Build 1）
- 最低 iOS：15.6
- **全部功能免费，无订阅、无付费墙，不连原版 WhisperMap 的任何服务器。**

## 一、不用 Mac 也能打 IPA：GitHub Actions 云 Mac

这个仓库自带 `.github/workflows/ios-build.yml`，推到 GitHub 上就能在
GitHub 的云 Mac 上编译出**未签名的 .ipa**，不需要你有 Mac，也不需要
任何 Apple 证书（证书是你自己装的时候签，别人的证书不能帮你签）。

### 1. 推到你自己的 GitHub

```bash
# 先在 GitHub 网页上新建一个空仓库（比如叫 whispermap-clone），不要勾选 README
git init
git add .
git commit -m "WhisperMap 复刻版 1.0.0"
git branch -M main
git remote add origin https://github.com/你的用户名/whispermap-clone.git
git push -u origin main
```

也可以用 GitHub Desktop / 网页上传：把这个文件夹里的全部内容（包括
隐藏的 `.github` 文件夹）上传到新建的空仓库。

### 2. 跑 Actions

- 打开仓库页面 → 顶部 **Actions** → 左侧 **Build unsigned IPA** →
  右侧 **Run workflow** → **Run workflow**。
  （推到 main 分支也会自动跑一次，不用手动点。）
- 等几分钟，出现绿色 ✔ 即成功。点进那次运行，拉到最下面
  **Artifacts**，下载 **WhisperMap-复刻版-1.0.0-unsigned**，
  里面就是 `WhisperMap-复刻版-1.0.0-unsigned.ipa`。
- Artifact 只保留 30 天，下载后请自己存好。

### 3. 自己签名安装（用你自己的证书）

下载的 IPA 是**未签名**的，不能直接装，拿去这样签：

- **AltStore / SideStore**：电脑装 AltServer，手机装 AltStore（同一 Wi-Fi），
  用 AltStore 打开这个 `.ipa` 安装。免费个人证书 7 天过期，每周在
  AltStore 里点 Refresh 续签；付费开发者账号（$99/年）是一年。
- **Scarlet / ESign**：把 `.ipa` 导入后用自己的证书签了装。
- 或者在 Mac 上：`xcodebuild` 签名、或用 `codesign` / `zsign` / `ldid`
  自己签。

工作流里**没有任何证书、密钥、provisioning profile**，也不需要你
在 GitHub Secrets 里放任何东西。

### 如果 Actions 跑失败了

- 先看失败那一步的日志（点红叉的步骤展开看）。
- 常见原因：
  1. `macos-15` 镜像被 GitHub 下线：把 `.github/workflows/ios-build.yml`
     里的 `runs-on: macos-15` 改成 `macos-latest` 再推一次。
  2. Xcode 版本变了、编译报错：日志里会写明哪一行 Swift 报错，
     按提示修（一般是 Swift 语法随 Xcode 升级的小变化）。
  3. 网络问题导致 runner 拉不到 checkout：点 Re-run jobs 重跑一次。
- 本地实在想复现：必须有 macOS + Xcode，见下面“在 Mac 上打 IPA”。

## 二、在 Mac 上打 IPA（有 Mac 的做法）

1. 要求：macOS + Xcode 15 或更新版，一个 Apple ID（免费的就行），
   iPhone 系统 iOS 15.6 或更新版。
2. 打开 `WhisperMapClone.xcodeproj`。
3. 选中左侧 WhisperMapClone target → Signing & Capabilities → Team，
   选你的 Apple ID；Bundle Identifier 保持
   `com.mougou.whispermap-clone`（如果提示已被占用，在后面加个后缀）。
4. 手机连上 Mac，顶部运行目标选你的 iPhone，
   Product → Run 就可以直接装到手机上试。
5. 要导出 IPA 文件：Product → Archive → Distribute App →
   Development（或 Ad Hoc）→ 导出得到 `.ipa`。

## 三、壳子里有什么

- `WhisperMapClone/App.swift`：SwiftUI 入口。
- `WhisperMapClone/WebView.swift`：全屏 WKWebView，加载包内 `www/index.html`。
- `WhisperMapClone/www/`：独立网页版（地图、搜索、路线、语音播报、
  AI 助手小语、车道级融合、收藏、行程记录），已脱离 Muse 服务端：
  搜索走 Nominatim、路线走 OSRM、地图走 Leaflet + CartoDB 深色瓦片、
  收藏/行程存在本机 localStorage。
- `WhisperMapClone/Info.plist`：定位、运动传感器授权说明。
- `WhisperMapClone/Assets.xcassets`：App 图标。
- `.github/workflows/ios-build.yml`：GitHub Actions 打包流程（无签名）。
- `WhisperMapClone.xcodeproj/xcshareddata/xcschemes/WhisperMapClone.xcscheme`：
  共享 scheme，Xcode 和 `xcodebuild -scheme` 都能直接用。

## 四、里面有什么功能

- 地图（可交互，深色）、地点搜索、路线规划（驾车/步行/骑行）、
  逐步导航指令、免费语音播报（系统 TTS，不走原版 VIP）、
  收藏地点、行程记录、AI 助手小语、车道级导航（GPS + 加速度计 +
  陀螺仪 + 罗盘融合平滑 + 地图匹配吸附，变道需多重验证才确认，
  另有“模拟变道演示”复现最左车道被误判成中间车道的场景）。
- **全部免费，没有订阅、没有付费墙、不连原版 WhisperMap 的任何服务器。**

## 五、已知限制（v1.0.0）

- 首次打开需要联网：地图瓦片、地点搜索、路线规划都要联网。
- 定位、运动传感器要授权；拒绝授权也能用，但车道级融合没有数据。
- AI 助手小语在独立版里是离线模式（本地兜底回答）；想用完整 AI
  对话需要填一个 OpenAI 兼容的 Key，v1.0.0 的壳里还没有设置入口，
  后续版本再加。
- 没有 CarPlay：WKWebView 壳拿不到 CarPlay 权限，车机上用不了。
- 不能后台导航：切到后台后导航和语音会停，只能前台用。
- 数据存在本机 WKWebView 的 localStorage 里，和 Muse 网页版不互通。
- 地点搜索（Nominatim）和路线（OSRM）是公开免费服务，有速率限制，
  别高频刷；重度使用请自备地图服务。
- 未签名的 IPA 不能直接装，必须自己签（见上面第 3 步）。
