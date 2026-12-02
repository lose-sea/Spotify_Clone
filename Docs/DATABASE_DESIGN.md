# 数据库设计文档（DATABASE_DESIGN）

> 数据库引擎：`WCDB.objc 2.1.16`（内置 `WCDBOptimizedSQLCipher 1.4.8`）  
> 物理路径：`Documents/SpotifyClone.wcdb.sqlite`  
> 实现文件：[SCDatabaseManager.h](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/Database/SCDatabaseManager.h) / [SCDatabaseManager.mm](file:///Users/lose_sea/Documents/github/Spotify_Clone/SpotifyClone/Database/SCDatabaseManager.mm)

---

## 1. 架构与线程安全设计

- **Objective-C++ 隔离**：所有 `WCDB_IMPLEMENTATION` / `WCDB_SYNTHESIZE` / `WINQ` 语法集中在 `SCDatabaseManager.mm` 单一文件，业务层（Controller/Manager/Service）全部保持纯 `.m`，零 C++ 污染。
- **异步串行队列**：所有读写操作派发至专用串行队列 `com.spotifyclone.wcdb.serial`，查询结果自动 `dispatch_async(dispatch_get_main_queue(), ...)` 回调主线程，绝不阻塞 UI。
- **严禁存过期 URL 与音频二进制**：`sc_songs` 表不绑定 `playURL` / `isTrial`；`sc_downloads` 表仅保存沙盒相对路径（`Downloads/<songId>.mp3`）与状态。

---

## 2. 多账号隔离策略（正式邮箱账号 vs 固定游客 `guest`）

- **按 `userId` 隔离的表**：`sc_favorites`、`sc_playlists`、`sc_playlist_songs`（随歌单归属）、`sc_play_history`、`sc_search_history`、`sc_downloads`。
- **全局复用的表与文件**：`sc_songs`、`sc_albums`、`sc_artists` 元数据表以及沙盒目录 `Documents/Downloads/<songId>.mp3`。删除某账号下载记录时，先检查 `sc_downloads` 中 `songId` 剩余引用计数，仅当为 `0` 时物理删除音频文件。
- **游客留存策略**：游客固定 `userId = @"guest"`、`isGuest = YES`；退出登录仅清除 `NSUserDefaults` 中的 `currentUserId`，保留数据库记录，下次点「以游客身份继续」自动恢复。

---

## 3. 全部 10 张表结构设计

| 表名 | 对应模型类 | 主键（Primary Key） | 索引（Index） | 隔离维度 | 核心字段说明 |
| --- | --- | --- | --- | --- | --- |
| `sc_users` | `SCUserModel` | `userId` | `_idx_email (email)` | 账号表 | `userId`, `email`, `nickname`, `passwordHash`(SHA-256), `salt`, `isGuest`, `createdAt` |
| `sc_songs` | `SCSongModel` | `songId`（网易云 ID） | 主键索引 | 全局复用 | `songId`, `name`, `artistId`, `artistName`, `albumId`, `albumName`, `coverURL`, `durationMs`, `fee`（不含 `playURL`） |
| `sc_albums` | `SCAlbumModel` | `albumId` | 主键索引 | 全局复用 | `albumId`, `name`, `artistId`, `artistName`, `coverURL`, `desc`, `publishTime`, `songCount` |
| `sc_artists` | `SCArtistModel` | `artistId` | 主键索引 | 全局复用 | `artistId`, `name`, `avatarURL`, `briefDesc`, `musicCount`, `albumCount` |
| `sc_playlists` | `SCPlaylistModel` | `playlistId` | `_idx_user (userId)` | 按 `userId` | `playlistId`, `userId`, `name`, `coverURL`, `desc`, `creatorName`, `trackCount`, `isUserCreated`, `updatedAt` |
| `sc_playlist_songs` | `SCPlaylistSongRecord` | `recordKey` (`playlistId_songId`) | `_idx_playlist (playlistId)` | 随歌单 | `recordKey`, `playlistId`, `songId`, `addedAt` |
| `sc_favorites` | `SCFavoriteRecord` | `recordKey` (`userId_type_targetId`) | `_idx_fav_user (userId)` | 按 `userId` | `recordKey`, `userId`, `targetType`(歌曲/歌单/专辑/艺人), `targetId`, `title`, `subtitle`, `coverURL`, `createdAt` |
| `sc_play_history` | `SCPlayHistoryRecord` | `recordKey` (`userId_songId`) | `_idx_play_user (userId)` | 按 `userId` | `recordKey`, `userId`, `songId`, `playedAt`（按播放时间倒序去重） |
| `sc_search_history` | `SCSearchHistoryRecord` | `recordKey` (`userId_keyword`) | `_idx_search_user (userId)` | 按 `userId` | `recordKey`, `userId`, `keyword`, `searchedAt` |
| `sc_downloads` | `SCDownloadModel` | `recordKey` (`userId_songId`) | `_idx_dl_user (userId)`, `_idx_dl_song (songId)` | 记录按 `userId`，文件复用 | `recordKey`, `userId`, `songId`, `songName`, `artistName`, `coverURL`, `relativePath`, `status`, `progress`, `fileSize`, `updatedAt` |

---

## 4. 版本升级与 Migration 机制

- 启动时 `setupDatabase` 依次对 10 张表执行 `createTable:withClass:`（WCDB 自动识别新增列并执行无损 `ALTER TABLE ADD COLUMN`），并通过 `NSUserDefaults` 中的 `kSCDBSchemaVersionKey` 记录当前 Schema 版本（`v1`），后续需要数据迁移脚本时按版本号顺序增量执行。
