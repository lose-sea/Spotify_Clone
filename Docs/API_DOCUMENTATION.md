# 本地网易云音乐 API 实测文档（初稿）

> 实测日期：2026-12-01  
> 服务版本：`NeteaseCloudMusicApi v4.8.9`（本机路径：`/Users/lose_sea/Documents/github/音乐API/NeteaseCloudMusicApi`，外部独立服务，严禁移入本仓库或修改其源码）  
> **免责声明**：本服务为非官方社区接口，仅用于个人学习项目，严禁用于商业用途。

---

## 1. 服务部署与环境地址切换

### 1.1 启动命令（独立终端运行）
```bash
cd "/Users/lose_sea/Documents/github/音乐API/NeteaseCloudMusicApi"
node app.js
# 默认输出：server running @ http://localhost:3000
# 如需改端口：PORT=4000 node app.js
```

### 1.2 模拟器 vs 真机 Base URL 配置
- 服务端 `server.js` 默认 `PORT=3000`、`HOST=''`（监听全部网卡），CORS 已开启。
- **iOS 模拟器**：`API_BASE_URL = http://localhost:3000`
- **真机调试**（同一 Wi-Fi）：先在 Mac 运行 `ipconfig getifaddr en0` 获取局域网 IP，将 `Config/Secrets.xcconfig` 中的地址改为 `http://<Mac局域网IP>:3000`。
- Base URL 统一配置在 `Config/Secrets.xcconfig`（已加入 `.gitignore`，仓库仅提交 `Config/Config.example.xcconfig`），禁止硬编码在业务代码中。

### 1.3 服务端内置行为注意
- **2 分钟内存缓存**：`server.js` 启用了 `apicache('2 minutes')`；需要绕过缓存时附带 `timestamp=<毫秒时间戳>` 参数。
- **路由规则**：`module/<a_b>.js` 自动映射为 `/a/b`（仅 `daily_signin`、`fm_trash`、`personal_fm` 保留下划线）。

---

## 2. 实测可用接口清单（全部无 Cookie 实测 `code: 200`）

> 以下 24 个接口均于 2026-12-01 在无 Cookie 状态下经 `curl` 实测返回成功，无缺失接口。

### 2.1 搜索与热搜
| 能力 | 路径 | 关键参数 | 实测关键响应层级与字段 | 选用建议 |
| --- | --- | --- | --- | --- |
| 综合搜索 | `GET /cloudsearch` | `keywords`, `type`(1单曲/10专辑/100歌手/1000歌单), `limit`, `offset` | `code`, `result.songs[]` (`id`, `name`, `ar[].id/name`, `al.id/name/picUrl`, `dt` 毫秒, `fee`, `privilege`) | **首选**（含专辑封面 `al.picUrl`） |
| 旧版搜索 | `GET /search` | 同上 | `result.songs[]` (`artists`, `album` 无 `picUrl`, `duration`) | 不推荐（缺少封面 URL） |
| 搜索建议 | `GET /search/suggest` | `keywords`, `type=mobile` | `code`, `result.allMatch[].keyword` | 实时输入防抖联想 |
| 热搜榜 | `GET /search/hot/detail` | 无 | `code`, `data[].searchWord`, `score`, `content`, `iconUrl` | 搜索页热门标签 |
| 歌单分类 | `GET /playlist/catlist` | 无 | `code`, `categories`, `sub[].name/category` | 搜索页「浏览全部分类」网格 |

### 2.2 首页推荐
| 能力 | 路径 | 关键参数 | 实测关键响应层级与字段 |
| --- | --- | --- | --- |
| 推荐歌单 | `GET /personalized` | `limit` | `code`, `result[].id`, `name`, `picUrl`, `playCount`, `trackCount` |
| 推荐新音乐 | `GET /personalized/newsong` | `limit` | `code`, `result[].id`, `name`, `picUrl`, `song.artists`, `song.album`, `song.fee` |
| 轮播图 | `GET /banner` | `type=2`（iPhone） | `code`, `banners[]` |
| 排行榜 | `GET /toplist` | 无 | `code`, `list[].id`, `name`, `coverImgUrl`, `updateFrequency` |
| 网友精选歌单 | `GET /top/playlist` | `limit`, `offset`, `cat` | `code`, `playlists[]`, `total`, `more` |
| 新碟上架 | `GET /top/album` | `limit`, `offset` | `code`, `weekData[]`, `monthData[]`, `hasMore` |
| 热门歌手 | `GET /top/artists` | `limit`, `offset` | `code`, `artists[].id`, `name`, `picUrl`, `musicSize`, `albumSize`, `more` |

### 2.3 歌曲详情、播放地址与歌词
| 能力 | 路径 | 关键参数 | 实测关键响应层级与字段 |
| --- | --- | --- | --- |
| 歌曲详情 | `GET /song/detail` | `ids`（逗号分隔） | `code`, `songs[]`（结构同 `cloudsearch`）, `privileges[]` |
| 播放地址 v1（首选） | `GET /song/url/v1` | `id`, `level`(`standard`/`exhigh`/`lossless`/`hires`) | `code`, `data[].id`, `url`, `br`, `size`, `type`, `expi`(1200秒), `fee`, `freeTrialInfo` |
| 旧版播放地址 | `GET /song/url` | `id` | `code`, `data[].url`, `br`(实测免费曲可达 320000) |
| 版权校验 | `GET /check/music` | `id` | **注意无 `code` 字段**，仅返回 `success`(Bool) 与 `message` |
| 歌词 | `GET /lyric` | `id` | `code`, `lrc.lyric`(标准 `[mm:ss.SSS]` LRC), `tlyric.lyric`(翻译歌词) |

### 2.4 歌单、专辑与艺人详情
| 能力 | 路径 | 关键参数 | 实测关键响应层级与字段 |
| --- | --- | --- | --- |
| 歌单头信息 | `GET /playlist/detail` | `id` | `code`, `playlist.id/name/coverImgUrl/description/playCount/trackCount/creator`（**注意：未登录 `tracks` 仅截断返回前 10 首！**） |
| 歌单全部歌曲 | `GET /playlist/track/all` | `id`, `limit`, `offset` | `code`, `songs[]`, `privileges[]`（**歌单曲目分页必须用此接口**） |
| 专辑详情 | `GET /album` | `id` | `code`, `album` (`name`, `picUrl`, `publishTime`), `songs[]` |
| 艺人热门与信息 | `GET /artists` | `id` | `code`, `artist`, `hotSongs[]`, `more` |
| 艺人全部歌曲 | `GET /artist/songs` | `id`, `limit`, `offset`, `order` | `code`, `songs[]`, `total`, `more` |
| 艺人专辑 | `GET /artist/album` | `id`, `limit`, `offset` | `code`, `artist`, `hotAlbums[]`, `more` |
| 艺人简介 | `GET /artist/desc` | `id` | `code`, `briefDesc`, `introduction[]` |
| 匿名游客 Cookie | `GET /register/anonimous` | 无 | `code: 200`, `userId`, `cookie`（兜底备用） |

---

## 3. 实测踩坑与工程处理结论（对应任务书 7.4）

1. **Cookie 与匿名兜底策略**
   - 实测上述 23 个核心接口在**完全无 Cookie** 时均返回 `code: 200`；实测对比还发现对 VIP 曲目 `2041026502`（《愿与愁》），无 Cookie 返回 45 秒试听，带 `/register/anonimous` Cookie 返回 20 秒试听。
   - 结论：**默认不携带 Cookie**；网络层保留 `/register/anonimous` 自动兜底机制，仅当某接口返回 `code: 301`（需要登录）时按需触发重试。
2. **VIP 试听与无版权判定（能搜到 ≠ 能完整播放）**
   - 实测免费曲 `3465201773`（`fee=8`）：`freeTrialInfo: null`，返回完整 3.7 MB MP3。
   - 实测 VIP 曲 `2041026502`（`fee=1`）：`/check/music` 返回 `success: false`，但 `/song/url/v1` 仍返回可播放的 MP3 片段且 `freeTrialInfo = { start: 0, end: 45 }`。
   - 结论：**不要仅凭 `/check/music` 拦截播放**。播放前实时请求 `/song/url/v1`：
     - `url` 为空/null → 弹窗或 Toast 提示「暂无播放权限」，绝不崩溃、不静默跳过；
     - `url` 非空且 `freeTrialInfo != null` → 正常播放并在播放器 UI 标注「试听版（XX秒）」；
     - `url` 非空且 `freeTrialInfo == null` → 完整版正常播放。
3. **音频 URL 时效性（`expi: 1200`）**
   - 实测播放链接有效期仅 **1200 秒（20 分钟）**，因此**严禁把音频 URL 存入 WCDB**，必须在点击播放或开始下载前实时获取。
4. **歌单详情 10 首截断坑**
   - `/playlist/detail` 在未登录下 `playlist.tracks` 只返回前 10 首（实测 `trackCount: 109` 但 `tracks.length == 10`）。页面头部元信息取 `/playlist/detail`，歌曲列表统一分页调用 `/playlist/track/all`。
5. **ATS（`http://` → `https://`）与图片裁剪 `?param=宽y高`**
   - 实测封面图 `http://p2.music.126.net/...jpg` 改为 `https://` 返回 `HTTP/2 200`（原图 `278 KB`）；追加 `?param=200y200` 后同样 `HTTP/2 200`，体积降至 **`16.6 KB`（节省 94% 流量）**。
   - 实测音频链接 `http://m801.music.126.net/...mp3` 改为 `https://` 返回 `HTTP/2 200`（`audio/mpeg`）。
   - 结论：客户端封装统一 URL 工具自动把 `http://` 替换为 `https://`，并为列表缩略图自动拼接 `?param=200y200`（大封面用 `?param=600y600`）。`Info.plist` 中仅配置最小 ATS 例外 `NSAllowsLocalNetworking = YES`（允许访问本地 `http://localhost:3000` 与局域网调试 IP），绝不开全局 `NSAllowsArbitraryLoads`。
