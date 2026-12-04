# SpotifyClone（Objective-C iOS 音乐播放器）

基于 **Objective-C + UIKit（纯代码 Masonry）+ AVPlayer + WCDB.objc + AFNetworking** 从零构建的高还原度 **Spotify iOS 原生深色风格** 音乐播放器，接入本机部署的 `NeteaseCloudMusicApi` 提供真实曲库、搜索、歌单/专辑/艺人详情、实时歌词与离线下载播放能力。

> **免责声明**：本项目所对接的网易云音乐接口为第三方非官方社区开源服务，项目内参考截图与 UI 复刻仅用于个人学习与技术研究，严禁用于任何商业用途。

---

## 核心功能一览

- **账号与游客系统**：
  - 暗紫舞台光效登录欢迎页（支持邮箱登录、邮箱注册、Google/Apple/Facebook 占位提示、底部「以游客身份继续」）。
  - 邮箱账号密码采用 **随机盐 + CommonCrypto SHA-256** 存储至本地 WCDB；游客模式固定 `guest` 账号，退出后自动保留本地收藏/歌单/历史/下载，重启自动恢复登录态。
- **首页（`UICollectionViewCompositionalLayout`）**：
  - 顶栏头像呼出侧边抽屉 + 5 个筛选 Chip（全部 / 音乐 / 关注中 / 播客 / 有声书）。
  - 混排 2 列快速访问卡、3 行横向分页「开始收听」（在播歌曲名亮起 Spotify 绿）、横滑「今日推荐」歌单、「你最爱的艺人」圆卡、「收录你喜爱歌曲的专辑」与「热门排行榜」。
- **侧边个人菜单抽屉（`SCDrawerContainerViewController`）**：
  - 82% 屏宽 `#1F1F1F` 抽屉 + 半透明遮罩 + 屏幕左边缘 28pt 滑动手势（不与首页横滑冲突），直达个人资料（可改昵称）、最近播放、下载内容、设置和隐私与退出登录。
- **真实搜索系统**：
  - 浏览分类网格 + 激活态 WCDB 持久化搜索历史（单条左滑删除 / 一键清空）+ 320ms 防抖与旧任务自动取消 + `/cloudsearch` 4 分类（歌曲/专辑/艺人/歌单）分页加载与真实网络错误态。
- **音乐库与底部 5 Tab + 创建(+) 浮层**：
  - 5 入口（主页 / 搜索 / 音乐库 / Premium 占位 / 创建），点「创建」原地弹出 Spotify 风格圆角新建歌单浮层；音乐库支持「我喜欢的歌曲」置顶、自建歌单增删改与曲目管理、收藏歌单/专辑、关注艺人及离线下载筛选。
- **AVPlayer 音频引擎、歌词与离线下载**：
  - 全局单例 `SCMusicPlayerManager` + 悬浮 `SCMiniPlayerView` + 可滚动 `SCFullPlayerViewController`（内嵌「歌词预览」卡片）+ 全屏滚动 `SCLyricViewController`（LRC 解析、二分查找高亮、点击任意行跳播）+ `SCPlayQueueViewController`。
  - 支持顺序/随机/单曲循环、后台播放（`UIBackgroundModes: audio`）、锁屏封面与远程播控（`MPNowPlayingInfoCenter` / `MPRemoteCommandCenter`）、来电中断与拔耳机自动暂停。
  - 播放/下载前实时拉取 `/song/url/v1`，自动升级 `https://`、识别 VIP 试听区间并标注「试听版」、无版权明确提示「暂无播放权限」；离线下载支持进度更新、暂停/恢复/重试、多账号共享沙盒音频文件引用计数清理与断网离线秒播。

---

## 技术栈与第三方库（CocoaPods）

| 依赖库 | 固定版本 | 用途 |
| --- | --- | --- |
| `AFNetworking` | `4.0.1` | HTTP 网络层封装（`Podfile` 的 `post_install` 自动移除 iOS 26/27 私有头 `<netinet6/in6.h>`） |
| `SDWebImage` | `5.21.7` | 封面异步加载与内存/磁盘缓存（配合 `?param=宽y高` 裁剪省流 94%） |
| `YYModel` | `1.0.4` | JSON → Objective-C Model 映射 |
| `Masonry` | `1.1.0` | 100% 纯代码链式 Auto Layout 布局（无 Storyboard/XIB） |
| `WCDB.objc` | `2.1.16` | SQLite/SQLCipher 10 表多账号持久化（`.mm` 隔离封装） |

---

## 环境要求与运行步骤

- **环境**：Xcode 16+（已于 Xcode 27.1 实测通过）、iOS 15.0+、CocoaPods 1.17+、Node.js 12+（已于 Node v24 实测）。

### 1. 启动本地网易云 API（独立终端）

```bash
cd "/Users/lose_sea/Documents/github/音乐API/NeteaseCloudMusicApi"
node app.js
# 看到 server running @ http://localhost:3000 即启动成功
```

### 2. 配置 API 地址（模拟器 vs 真机）

```bash
cp Config/Config.example.xcconfig Config/Secrets.xcconfig
```
- **iOS 模拟器**：默认 `SC_API_BASE_URL = http:/$()/localhost:3000` 即可（注意 `.xcconfig` 中必须写 `http:/$()/` 避免 `//` 被解析成注释）。
- **真机调试**（同一 Wi-Fi）：先用 `ipconfig getifaddr en0` 获取 Mac 局域网 IP，改为 `SC_API_BASE_URL = http:/$()/192.168.x.x:3000`。

### 3. 安装依赖并运行
```bash
pod install
open SpotifyClone.xcworkspace   # 务必打开 .xcworkspace 而非 .xcodeproj
```
在 Xcode 中选择 `iPhone 18 Pro`（或任意 iOS 15+ 模拟器）按 **`⌘R`** 即可运行。

---

## 项目架构与配套文档

- 架构与分层规范：[Docs/ARCHITECTURE.md](file:///Users/lose_sea/Documents/github/Spotify_Clone/Docs/ARCHITECTURE.md)
- UI 视觉 Token 与截图映射：[Docs/UI_SPEC.md](file:///Users/lose_sea/Documents/github/Spotify_Clone/Docs/UI_SPEC.md)
- 本地网易云 API 实测文档：[Docs/API_DOCUMENTATION.md](file:///Users/lose_sea/Documents/github/Spotify_Clone/Docs/API_DOCUMENTATION.md)
- WCDB 10 表数据库设计：[Docs/DATABASE_DESIGN.md](file:///Users/lose_sea/Documents/github/Spotify_Clone/Docs/DATABASE_DESIGN.md)
- 源码文件导航与调用链：[Docs/FILE_GUIDE.md](file:///Users/lose_sea/Documents/github/Spotify_Clone/Docs/FILE_GUIDE.md)
- 分阶段学习路线图：[Docs/LEARNING_ROADMAP.md](file:///Users/lose_sea/Documents/github/Spotify_Clone/Docs/LEARNING_ROADMAP.md)
- 开发排坑日志：[Docs/DEVELOPMENT_LOG.md](file:///Users/lose_sea/Documents/github/Spotify_Clone/Docs/DEVELOPMENT_LOG.md)
