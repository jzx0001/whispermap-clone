# WhisperMap 复刻版 — 原生 iOS App + CarPlay

真正原生的复刻版：**没有网页壳，没有 WKWebView**，手机端是 SwiftUI +
MapKit，车机端是 CarPlay 原生模板（CPMapTemplate + 导航会话）。

- App 名：WhisperMap 复刻版
- Bundle ID：`com.mougou.whispermap-clone`
- 版本：1.0.0（Build 1）
- 最低 iOS：15.6
- **全部功能免费，无订阅、无付费墙，不连原版 WhisperMap 的任何服务器。**

这个版本替换掉之前那个网页套壳的 1.0.0：旧版在真机上打开黑屏（WKWebView
用 file:// 加载 ES 模块被拒，JS 跑不起来），而且没有 CarPlay。新版从头
用原生代码写，手机端能正常打开，车机端有真正的 CarPlay 界面。

## 一、手机端有什么功能

- **地图**：原生 MapKit 地图，显示当前位置、路线、目的地大头针。
- **地点搜索**：Nominatim（OpenStreetMap 公开免费服务）。
- **路线规划**：OSRM 公共服务（驾车），中文逐步转向指令、距离、时长，
  路线画在地图上。
- **导航**：逐条播报转向指令（本机中文语音，AVSpeechSynthesizer）、
  当前指令 / 下条指令 / 剩余距离和时间、到达提示、偏离路线提醒和重新规划。
- **红绿灯提示**：用 Overpass 查路线附近的红绿灯数量并显示在路线卡片和
  导航条上；查不到就隐藏，不编数字。
- **车道级提示**：用 OSRM 路线数据里的 intersections / lanes 字段，有就
  显示车道箭头（可用的车道高亮），没有就不显示；界面写明“车道提示来自
  路线数据，仅供参考”。不用 GPS 单点冒充车道定位。
- **收藏地点、行程记录**：存在本机 UserDefaults。
- **AI 小语二号**：原生聊天界面。默认离线本地回复；设置里填了
  OpenAI 兼容的 Key / 地址 / 模型，就走在线对话。
- **后台导航**：切后台后定位和语音继续（UIBackgroundModes 定位 + 音频）。

## 二、CarPlay 有什么功能

- 连上车机后，CarPlay 主屏幕出现本 App，打开是车机地图（CPWindow 里
  的原生 MKMapView，显示路线和当前位置）。
- 路线规划好后车机上显示路线预览（CPMapTemplate），点开始进入导航会话：
  转向指令（CPManeuver）、剩余距离 / 时间（CPTravelEstimates）、当前
  道路名、预计到达；导航语音和手机端同步播报（手机端语音经车机音响出声）。
- 车机上有“结束导航”和“语音开/关”按钮、地图回正按钮；断开 CarPlay 后
  手机端导航继续，不受影响。
- 手机端开始导航时，CarPlay 端同步进入导航会话；手机端结束 / 到达时，
  CarPlay 端同步结束。

## 三、CarPlay 权限的真实限制（必读）

这个仓库里的 `WhisperMapClone/WhisperMapClone.entitlements` 声明了
`com.apple.developer.carplay-maps = true`，工程也指过去了。但：

1. **未签名的 IPA 里没有真正的 entitlement。** GitHub Actions 打的包
   是未签名的，entitlement 只是个声明文件，不会嵌进包里。
2. **真车上显示 CarPlay，还需要苹果批准。** CarPlay 权限是苹果按 App
   类别审批的：你的签名描述文件（provisioning profile）里必须包含
   苹果批下来的 CarPlay 能力，否则车机根本不显示这个 App。这是苹果
   的规矩，不是代码问题，代码再对也绕不过去。
3. 申请方法：Apple Developer 账号 → Certificates, Identifiers &
   Profiles → 找到 App ID `com.mougou.whispermap-clone` → 申请 CarPlay
   权限（导航类）→ 通过后重新生成带 CarPlay 能力的描述文件 → 用它签名安装。
4. **模拟器里不受这个限制**：在 Xcode 模拟器里看 CarPlay 界面不需要
   苹果批准，见下面第五节。

## 四、不用 Mac 也能打 IPA：GitHub Actions 云 Mac

这个仓库自带 `.github/workflows/ios-build.yml`，推到 GitHub 上就能在
GitHub 的云 Mac 上编译出**未签名的 .ipa**，不需要你有 Mac，也不需要
任何 Apple 证书（证书是你自己装的时候签）。

### 1. 推到你自己的 GitHub

```bash
# 先在 GitHub 网页上新建一个空仓库（比如叫 whispermap-clone），不要勾选 README
git init
git add .
git commit -m "WhisperMap 复刻版原生 CarPlay 1.0.0"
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
  **Artifacts**，下载 **WhisperMap-复刻版-原生CarPlay-1.0.0-unsigned**，
  里面就是 `WhisperMap-复刻版-原生CarPlay-1.0.0-unsigned.ipa`。
- Artifact 只保留 30 天，下载后请自己存好。

### 3. 自己签名安装（用你自己的证书）

下载的 IPA 是**未签名**的，不能直接装：

- **AltStore / SideStore**：电脑装 AltServer，手机装 AltStore（同一 Wi-Fi），
  用 AltStore 打开这个 `.ipa` 安装。免费个人证书 7 天过期，每周在
  AltStore 里点 Refresh 续签；付费开发者账号（$99/年）是一年。
- **Scarlet / ESign**：把 `.ipa` 导入后用自己的证书签了装。
- 或者在 Mac 上：`xcodebuild` 签名、或用 `codesign` / `zsign` / `ldid`
  自己签。

工作流里**没有任何证书、密钥、provisioning profile**，也不需要你
在 GitHub Secrets 里放任何东西。

**想在真车上用 CarPlay**：签名时用的描述文件里必须有苹果批的
CarPlay 能力（见第三节），否则装上手机能用，车机上不显示。

### 如果 Actions 跑失败了

- 先看失败那一步的日志（点红叉的步骤展开看）。
- 常见原因：
  1. `macos-15` 镜像被 GitHub 下线：把 `.github/workflows/ios-build.yml`
     里的 `runs-on: macos-15` 改成 `macos-latest` 再推一次。
  2. Xcode 版本变了、编译报错：日志里会写明哪一行 Swift 报错，
     按提示修（一般是 Swift 语法随 Xcode 升级的小变化）。
  3. 网络问题导致 runner 拉不到 checkout：点 Re-run jobs 重跑一次。

## 五、在模拟器里看 CarPlay 界面（不用真车）

1. Mac + Xcode，打开 `WhisperMapClone.xcodeproj`，运行目标选一个
   iPhone 模拟器，Product → Run 把 App 装到模拟器里。
2. 模拟器菜单：**I/O → External Displays → CarPlay**，会弹出一个
   CarPlay 车机窗口。
3. 在 CarPlay 窗口的主屏幕找到“WhisperMap 复刻版”点开，就是车机界面。
   先在手机模拟器里搜个地点规划好路线，再去 CarPlay 窗口看路线预览
   和导航会话。
4. 模拟器里 CarPlay 不校验 entitlement，没有苹果批准也能显示。

## 六、在 Mac 上打 IPA（有 Mac 的做法）

1. 要求：macOS + Xcode 15 或更新版，一个 Apple ID（免费的就行），
   iPhone 系统 iOS 15.6 或更新版。
2. 打开 `WhisperMapClone.xcodeproj`。
3. 选中左侧 WhisperMapClone target → Signing & Capabilities → Team，
   选你的 Apple ID；Bundle Identifier 保持
   `com.mougou.whispermap-clone`（如果提示已被占用，在后面加个后缀）。
   要真车 CarPlay 的话，Capabilities 里要能看到 CarPlay（需要苹果已批）。
4. 手机连上 Mac，顶部运行目标选你的 iPhone，
   Product → Run 就可以直接装到手机上试。
5. 要导出 IPA 文件：Product → Archive → Distribute App →
   Development（或 Ad Hoc）→ 导出得到 `.ipa`。

## 七、工程里有什么

- `WhisperMapClone/App.swift`：SwiftUI 入口。
- `WhisperMapClone/Models.swift`：地点、路线、收藏、行程、聊天等数据模型。
- `WhisperMapClone/NetworkService.swift`：Nominatim 搜索、OSRM 路线、
  Overpass 红绿灯、中文转向文案。
- `WhisperMapClone/NavigationStore.swift`：定位、导航状态机、偏离检测、
  收藏 / 行程 / 设置的本机存储。
- `WhisperMapClone/SpeechService.swift`：中文语音播报。
- `WhisperMapClone/MapView.swift`：手机端 MapKit 地图封装。
- `WhisperMapClone/CarPlayMapViewController.swift`：CarPlay 窗口里的地图。
- `WhisperMapClone/CarPlaySceneDelegate.swift`：CarPlay 场景、路线预览、
  导航会话、转向指令上报。
- `WhisperMapClone/ContentView.swift`：手机端界面（地图 / 收藏 / 行程 /
  小语 / 设置）。
- `WhisperMapClone/AssistantView.swift`：小语二号聊天（离线回复 + 在线
  OpenAI 兼容对话）。
- `WhisperMapClone/SettingsView.swift`：AI Key 设置、语音开关、数据管理。
- `WhisperMapClone/Info.plist`：定位 / 运动授权、后台模式、CarPlay 场景。
- `WhisperMapClone/WhisperMapClone.entitlements`：CarPlay 地图权限声明。
- `WhisperMapClone/Assets.xcassets`：App 图标。
- `.github/workflows/ios-build.yml`：GitHub Actions 打包流程（无签名）。
- `WhisperMapClone.xcodeproj/xcshareddata/xcschemes/WhisperMapClone.xcscheme`：
  共享 scheme，Xcode 和 `xcodebuild -scheme` 都能直接用。

只用系统框架（CarPlay / MapKit / CoreLocation / AVFoundation），
**零外部依赖**，没有 CocoaPods、没有 SPM，云端构建不会因为拉不到
第三方库而失败。

## 八、已知限制（实话实说）

- 首次打开需要联网：地点搜索、路线规划、红绿灯查询都要联网；语音
  播报用本机 TTS，不联网也能读。
- 定位要授权；拒绝授权也能打开 App，但没法从当前位置规划路线。
- 地点搜索（Nominatim）、路线（OSRM）、红绿灯（Overpass）是公开免费
  服务，有速率限制，别高频刷；重度使用请自备地图服务。
- 车道提示只在 OSRM 路线数据给了 lanes 字段时才显示；没有就不显示，
  不会拿 GPS 单点冒充车道。
- 红绿灯数量是路线包围盒内查到的节点数，仅供参考；Overpass 查不到
  （超时 / 无服务）时直接隐藏，不编数字。
- 小语二号默认离线本地回复；在线对话需要自己在设置里填 Key。
- 真车 CarPlay 需要苹果批的权限进描述文件（见第三节），没有它车机
  不显示；模拟器里不受限。
- 未签名的 IPA 不能直接装，必须自己签（见第四节第 3 步）。
- **没在真机 / 真车上跑过**：这台机器没有 Xcode，只能做结构校验，
  不能保证一次编译通过；第一次跑请按第四节操作，失败时看 Actions
  日志，常见修法已写在上面。
