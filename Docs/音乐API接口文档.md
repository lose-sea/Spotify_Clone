# 音乐 API 接口文档：远程实测与本机对照

**当前默认地址：https://music.api.yezau.com**。这是第三方兼容服务，远程版本未知，不需要在 Mac 启动 Node。仅用于个人学习，遵守服务条款与版权限制。搜索词和资源 ID 会发给第三方，不要上传真实账号密码或登录 Cookie，也不要公开带签名的音频 URL。

> **双后端区分**：本文档只记录**第三方曲库 API**（搜索、歌单、歌词、评论、播放链）。自建 **Go 社交与一起听后端**（云端账号、好友、私信、一起听房间与 WebSocket）请阅读 [Go 社交与一起听后端架构与接口文档](Go社交与一起听后端架构与接口文档.md)。

## 远程验证记录（2026-12-22）

匿名样例共 **27 次 API 请求**，均返回 HTTP 200 和预期业务数据。相同路径使用不同参数也算多次请求，并非 27 个不同接口。下面的条数、试听时长和可用性均为当次结果。

| 场景 | 请求次数 | 路径与观察结果 |
| --- | ---: | --- |
| 首页与分类 | 7 | `/personalized` 14 个歌单、`/personalized/newsong` 12 首、`/top/artists` 10 位、`/top/album` 的 `weekData` 84 条、`/toplist` 66 条、`/top/playlist` 10 条、`/playlist/catlist` 70 类 |
| 搜索 | 6 | `/cloudsearch` 搜“周杰伦”，`type=1/10/100/1000` 各返回 20 条；`/search/suggest` 搜“周杰”返回 6 条联想，`/search/hot/detail` 20 条 |
| 详情 | 6 | `/playlist/detail` 有头信息，`/playlist/track/all` 首批 50 首；`/album` 10 首，`/artists` 50 首热门歌曲，`/artist/album` 12 张，`/artist/desc` 有简介 |
| 取链与歌词 | 4 | `/song/url/v1`：`3465201773` 未标试听，`2041026502` 试听区间 0～30 秒；`/lyric`：后者有原文，`186016` 有原文和译文 |
| 匿名会话 | 1 | `/register/anonimous` 返回非空 `cookie`，不代表已实测触发 301 重试链路 |
| 评论与回复 | 3 | `/comment/new` 20 条，`/comment/floor` 连续两页各 15 条，ID 无重叠，游标推进 |

另对两个音频地址分别请求前 1024 字节，均返回 HTTP 206、`audio/mpeg`。这只说明当时可分段读取，不能替代 App 内完整播放、拖动、下载和真机 5G 测试。

### 实验：从一个搜索结果追到评论回复

先选一个公开关键词，观察一条结果。下面的命令与 App 使用同一条搜索路径，只读取首条，便于观察字段：

```bash
curl -fsS --max-time 15 -G 'https://music.api.yezau.com/cloudsearch' \
  --data-urlencode 'keywords=周杰伦' --data 'type=1' --data 'limit=1' --data 'offset=0'
```

1. **搜歌**：[SCSearchService.m](../SpotifyClone/Services/SCSearchService.m) 从 `result.songs[0].id` 取歌曲 ID，`al.id` 是专辑 ID，不能替换前者。没有结果时先检查数组是否为空。
2. **播放**：[SCMusicService.m](../SpotifyClone/Services/SCMusicService.m) 向 `/song/url/v1` 传 `id`、`level=standard` 和毫秒 `timestamp`。先判 `data[0].url` 是否非空，再看 `freeTrialInfo`。API 返回 JSON，播放器真正读取的是其中的音频地址。歌词另调 `/lyric?id=歌曲ID`。
3. **读主评**：[SCCommentService.m](../SpotifyClone/Services/SCCommentService.m) 请求 `/comment/new`，传 `id=歌曲ID`、`type=0`、`pageSize=20`、`sortType=2`。检查 `data.totalCount`，从 `data.comments` 选一条 `replyCount > 0` 的主评。
4. **展开楼层**：请求 `/comment/floor`，保留歌曲 `id` 和 `type=0`，另传 `parentCommentId=主评的commentId`、`limit=15`、`time=-1`。若 `data.hasMore` 为真，下次用上次返回的 `data.time`，不是加 15。`beReplied` 是引用，不是下一页回复。客户端按 `commentId` 去重。

**对照问题**：为什么换手机能看到相同热门评论，却看不到刚写的回复？以上两个评论接口只读。App 将自己写的评论、回复和点赞状态按本机账号与歌曲保存到 `NSUserDefaults`，没有上传。音乐 API 不负责自建账号、好友、私聊或一起听。

### 收到错误时看哪一层？

| 观察点 | 当前处理 |
| --- | --- |
| 没收到 HTTP 响应 | 在 [SCNetworkManager.m](../SpotifyClone/Services/SCNetworkManager.m) 的失败回调看 `error.domain` 与 `error.code`，区分断网、超时、DNS 和无法连接。搜索主动取消不弹错。 |
| HTTP 429 / 5xx | 前者提示请求频繁，后者提示服务暂不可用。不会自动切到本机服务。 |
| HTTP 成功，但 JSON `code == 301` | 这是业务码，不是 HTTP 重定向。获取匿名 Cookie 后放入 `Cookie` 请求头，原请求只重试一次；匿名接口自身不递归。 |
| HTTP 与业务均成功，界面仍为空 | 对照字段路径。例如 `data.comments` 缺失不是空评论，`url` 为空也不表示客户端断网。 |

---

## 1. 可选的本机对照环境（NeteaseCloudMusicApi v4.8.9）

### 1.1 仅切回本机时启动（原开发机路径，服务依赖已就绪）
```bash
cd "/Users/lose_sea/Documents/github/音乐API/NeteaseCloudMusicApi"
node app.js
# 默认输出：server running @ http://localhost:3000
# 如需改端口：PORT=4000 node app.js
```

### 1.2 切换环境

模拟器在 `Config/Secrets.xcconfig` 覆盖 `SC_API_BASE_URL = http:/$()/localhost:3000`，真机使用可达的 Mac 地址。切换后重新编译，详见[运行指南第四节](工程搭建与环境配置.md)。该服务独立于 iOS 仓库，无需改动服务端源码。

### 1.3 服务端内置行为注意
- **2 分钟内存缓存**：`server.js` 启用了 `apicache('2 minutes')`；需要绕过缓存时附带 `timestamp=<毫秒时间戳>` 参数。
- **路由规则**：`module/<a_b>.js` 自动映射为 `/a/b`（仅 `daily_signin`、`fm_trash`、`personal_fm` 保留下划线）。

---

## 2. 本机历史接口字段速查（不代表远程逐项验证）

> 以下来自 2026-12-01 本机测试。部分接口没有 `code` 字段；对照远程可用性请以上方验证记录为准。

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

## 3. 本机历史样例与客户端处理原则

1. **Cookie 与匿名兜底策略**
   - 本机旧样例与远程实测的时长不同。例如 VIP 曲目 `2041026502`（《愿与愁》），无 Cookie 返回 45 秒试听，带 `/register/anonimous` Cookie 返回 20 秒试听。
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
   - 结论：客户端封装统一 URL 工具自动把 `http://` 替换为 `https://`，并为列表缩略图自动拼接 `?param=200y200`（大封面用 `?param=600y600`）。`Info.plist` 中仅配置最小 ATS 例外 `NSAllowsLocalNetworking = YES`（供本机调试，真机还需检查实际网络和系统权限），绝不开全局 `NSAllowsArbitraryLoads`。
