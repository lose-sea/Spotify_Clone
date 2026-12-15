//
//  SCUserModel.h
//  SpotifyClone
//
//  本地用户模型（支持正式邮箱账号与固定 guest 游客账号）。
//

//  【架构定位】Models 模型层 - 本地账户与会话实体模型。
//  本地用户模型（支持正式邮箱账号与固定 guest 游客账号）。
//  【调用方】SCUserManager（登录/注册/会话恢复）、SCSideDrawerViewController、SCProfileViewController。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SCUserModel : NSObject

/// 用户全局唯一标识（正式账号为 UUID；游客账号固定为 @"guest"，作为收藏/歌单/历史/下载表隔离键）
@property (nonatomic, copy) NSString *userId;
/// 登录邮箱（游客账号为空字符串）
@property (nonatomic, copy) NSString *email;
/// 展示昵称（注册时默认截取邮箱 @ 前缀，游客默认 @"游客"）
@property (nonatomic, copy) NSString *nickname;
// 加盐哈希后的密码摘要（64 位小写十六进制 SHA-256 字符串，绝不存明文密码）
@property (nonatomic, copy) NSString *passwordHash;
// 随机盐（32 位十六进制字符串，由 SCPasswordHasher 生成并与 passwordHash 一起持久化）
@property (nonatomic, copy) NSString *salt;
// 标记是否为游客账号（YES 表示游客模式，跳过密码校验并固定 userId）
@property (nonatomic, assign) BOOL isGuest;
// 账号创建时间戳（Unix 秒）
@property (nonatomic, assign) NSTimeInterval createdAt;

/// 展示在头像圆标中的首字母（如 "L" / "G"）
- (NSString *)avatarInitial;

@end

NS_ASSUME_NONNULL_END
