//
//  SCUserManager.m
//  SpotifyClone
//
//  【用户认证、会话恢复与多账号隔离实现】
//  核心知识点：
//  1. 密码安全存储（加盐哈希）：
//     绝不直接保存明文密码；每次注册由 SCPasswordHasher 生成随机盐（salt），再与密码拼接做 SHA-256，
//     即使本地数据库泄露也无法通过彩虹表反推用户密码。
//  2. 会话持久化设计：
//     NSUserDefaults 分别存储活跃 userId、已添加账号列表及明确注销标记，用户信息保存在 WCDB，
//     启动时异步从 WCDB 拉取后再通知 SCLibraryManager 加载对应用户的收藏索引。
//  3. 游客模式隔离原则：
//     游客固定使用 userId = @"guest"（isGuest = YES），与正式账号（u_<name> / user_<uuid>）完全隔离；
//     退出登录时不删除游客记录，也不向正式账号迁移游客数据，保证各身份数据边界清晰。
//
      


#import "SCUserManager.h"
#import "SCSocialManager.h"
#import "../Services/SCSocialAPIClient.h"
#import "../Database/SCDatabaseManager.h"
#import "../Utils/SCPasswordHasher.h"

NSNotificationName const SCUserDidChangeNotification = @"SCUserDidChangeNotification";
NSString *const SCGuestUserId = @"guest";
NSString *const SCDemoUserId = @"u_demo_spotify";
/// NSUserDefaults 中用于记录“上次登录 userId”的持久化 Key
static NSString *const kSCCurrentUserIdDefaultsKey = @"com.spotifyclone.currentUserId";
/// 保留旧版有序列表，退出会话不等于移除账号。
static NSString *const kSCSavedAccountIdsDefaultsKey = @"com.spotifyclone.savedAccountIds";

/// 兼容旧版的退出标记；仅再次正常登录才能恢复该账号的快捷切换资格。
static NSString *SCRevokedSessionKey(NSString *userId) {
    return [@"com.spotifyclone.accountRequiresPassword." stringByAppendingString:userId];
}

@interface SCUserManager ()
/// 内部可写当前活跃用户模型
@property (nonatomic, strong, readwrite, nullable) SCUserModel *currentUser;
/// 内存缓存当前用户自定义头像，避免切 Tab/列表复用时频繁读盘
@property (nonatomic, strong, nullable) UIImage *cachedAvatarImage;
@property (nonatomic, copy, nullable) NSString *cachedAvatarUserId;
@end

@implementation SCUserManager

+ (instancetype)sharedManager {
    static SCUserManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SCUserManager alloc] init];
    });
    return instance;
}

- (BOOL)isLoggedIn {
    return self.currentUser != nil;
}

#pragma mark - 会话恢复

/// 启动时读取本地保存的 userId 并异步查库恢复登录态
- (void)restoreSessionWithCompletion:(void (^)(BOOL))completion {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *savedId = [defaults stringForKey:kSCCurrentUserIdDefaultsKey];
    if (savedId.length == 0 || [defaults boolForKey:SCRevokedSessionKey(savedId)]) {
        if (completion) completion(NO);
        return;
    }
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchUserById:savedId completion:^(SCUserModel * _Nullable user) {
        // 查库期间若已经退出或切号，旧的恢复请求不能再次激活原账号。
        if (![[defaults stringForKey:kSCCurrentUserIdDefaultsKey] isEqualToString:savedId]) {
            if (completion) completion(weakSelf.isLoggedIn);
            return;
        }
        weakSelf.cachedAvatarUserId = nil;
        weakSelf.cachedAvatarImage = nil;
        weakSelf.currentUser = user;
        if (user) {
            [weakSelf recordSavedAccountId:user.userId];
            // 通知 SCLibraryManager 等监听者按照恢复后的 userId 加载对应收藏缓存
            [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:user];
            [[SCSocialManager sharedManager] restoreSessionForUser:user];
        }
        if (completion) completion(user != nil);
    }];
}

#pragma mark - 格式校验

+ (BOOL)isValidUsername:(NSString *)username {
    if (username.length < 3 || username.length > 20) {
        return NO;
    }
    NSString *pattern = @"^[A-Za-z0-9_]{3,20}$";
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"SELF MATCHES %@", pattern];
    return [predicate evaluateWithObject:username];
}

+ (BOOL)isValidEmail:(NSString *)email {
    if (email.length == 0) {
        return YES; // 选填
    }
    NSString *pattern = @"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$";
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"SELF MATCHES %@", pattern];
    return [predicate evaluateWithObject:email];
}

#pragma mark - 注册与登录（用户名 / 邮箱）

/// 用户名注册：统一转为小写构造 userId（u_<username>），保证大小写不敏感查重与隔离
- (void)registerWithUsername:(NSString *)username
                    password:(NSString *)password
                       email:(nullable NSString *)email
                  completion:(void (^)(SCUserModel * _Nullable, NSString * _Nullable))completion {
    
    // stringByTrimmingCharactersInSet: 是 NSString 的实例方法，用于移除字符串首尾两端属于指定字符集（NSCharacterSet）的字符，并返回一个新的 NSString
    NSString *trimmedUser = [username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    NSString *trimmedEmail = [email stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";

    if (![SCUserManager isValidUsername:trimmedUser]) {
        if (completion) completion(nil, @"用户名只能包含 3-20 位英文字母、数字或下划线");
        return;
    }
    if (password.length < 6) {
        if (completion) completion(nil, @"密码长度不能少于 6 位");
        return;
    }
    if (trimmedEmail.length > 0 && ![SCUserManager isValidEmail:trimmedEmail]) {
        if (completion) completion(nil, @"邮箱格式不正确（如不需要可留空）");
        return;
    }

    NSString *userId = [NSString stringWithFormat:@"u_%@", trimmedUser.lowercaseString];
    __weak typeof(self) weakSelf = self;

    void (^localRegisterFallback)(void) = ^{
        [[SCDatabaseManager sharedManager] fetchUserById:userId completion:^(SCUserModel * _Nullable existing) {
            if (existing) {
                if (completion) completion(nil, @"该用户名已被注册，请更换一个或直接登录");
                return;
            }
            SCUserModel *user = [[SCUserModel alloc] init];
            user.userId = userId;
            user.nickname = trimmedUser;
            user.email = trimmedEmail.length > 0 ? trimmedEmail.lowercaseString : [NSString stringWithFormat:@"%@@local", trimmedUser.lowercaseString];
            user.salt = [SCPasswordHasher generateRandomSalt];
            user.passwordHash = [SCPasswordHasher hashPassword:password withSalt:user.salt];
            user.isGuest = NO;
            user.createdAt = [[NSDate date] timeIntervalSince1970];

            [[SCDatabaseManager sharedManager] saveUser:user completion:^(BOOL ok) {
                if (!ok) {
                    if (completion) completion(nil, @"保存账号失败，请重试");
                    return;
                }
                [weakSelf activateUser:user];
                [[SCSocialManager sharedManager] switchSessionForUser:user];
                if (completion) completion(user, nil);
            }];
        }];
    };

    [[SCSocialAPIClient sharedClient] registerWithUsername:trimmedUser password:password email:trimmedEmail nickname:trimmedUser completion:^(NSDictionary * _Nullable json, NSError * _Nullable error) {
        if (json && !error) {
            [weakSelf syncCloudUserFromAuthJSON:json rawPassword:password completion:^(SCUserModel * _Nullable user) {
                if (user) {
                    [[SCSocialManager sharedManager] adoptAuthResponse:json];
                    [weakSelf activateUser:user];
                    if (completion) completion(user, nil);
                } else if (completion) {
                    completion(nil, @"保存账号失败，请重试");
                }
            }];
            return;
        }
        if ([error.domain isEqualToString:SCSocialAPIErrorDomain] && error.code >= 400 && error.code < 500) {
            if (completion) completion(nil, error.localizedDescription ?: @"注册失败");
            return;
        }
        localRegisterFallback();
    }];
}

/// 用户名登录：优先连 Go 社交后端校验 JWT，不可达时自动降级本地 WCDB
- (void)loginWithUsername:(NSString *)username
                 password:(NSString *)password
               completion:(void (^)(SCUserModel * _Nullable, NSString * _Nullable))completion {
    NSString *trimmedUser = [username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (![SCUserManager isValidUsername:trimmedUser]) {
        if (completion) completion(nil, @"用户名只能包含 3-20 位英文字母、数字或下划线");
        return;
    }
    if (password.length < 6) {
        if (completion) completion(nil, @"密码长度不能少于 6 位");
        return;
    }

    NSString *userId = [NSString stringWithFormat:@"u_%@", trimmedUser.lowercaseString];
    __weak typeof(self) weakSelf = self;

    // 登录请求可能晚于退出或切换操作，旧结果不能重新激活原会话。
    SCUserModel *sourceUser = self.currentUser;
    BOOL (^canFinishLogin)(void) = ^BOOL{
        if (weakSelf.currentUser == sourceUser) return YES;
        if (completion) completion(nil, @"账号状态已变化，请重新选择");
        return NO;
    };
    void (^localLoginFallback)(void) = ^{
        [[SCDatabaseManager sharedManager] fetchUserById:userId completion:^(SCUserModel * _Nullable user) {
            if (!canFinishLogin()) return;
            if (!user || user.isGuest) {
                if (completion) completion(nil, @"该用户名尚未注册，请先切换到「注册」创建账号");
                return;
            }
            if (![SCPasswordHasher verifyPassword:password salt:user.salt expectedHash:user.passwordHash]) {
                if (completion) completion(nil, @"密码错误，请检查后重试");
                return;
            }
            [weakSelf activateUser:user];
            [[SCSocialManager sharedManager] switchSessionForUser:user];
            if (completion) completion(user, nil);
        }];
    };

    [[SCSocialAPIClient sharedClient] loginWithAccount:trimmedUser password:password completion:^(NSDictionary * _Nullable json, NSError * _Nullable error) {
        if (!canFinishLogin()) return;
        if (json && !error) {
            [weakSelf syncCloudUserFromAuthJSON:json rawPassword:password completion:^(SCUserModel * _Nullable user) {
                if (!canFinishLogin()) return;
                if (user && [user.userId isEqualToString:userId]) {
                    [[SCSocialManager sharedManager] adoptAuthResponse:json];
                    [weakSelf activateUser:user];
                    if (completion) completion(user, nil);
                } else if (completion) {
                    completion(nil, @"保存账号失败，请重试");
                }
            }];
            return;
        }
        if ([error.domain isEqualToString:SCSocialAPIErrorDomain] && error.code >= 400 && error.code < 500) {
            if (completion) completion(nil, error.localizedDescription ?: @"登录失败");
            return;
        }
        localLoginFallback();
    }];
}

/// 邮箱注册：生成 user_<uuid> 唯一主键，取邮箱 @ 前缀作为默认昵称
- (void)registerWithEmail:(NSString *)email
                 password:(NSString *)password
               completion:(void (^)(SCUserModel * _Nullable, NSString * _Nullable))completion {
    NSString *lowerEmail = [email stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchUserByEmail:lowerEmail completion:^(SCUserModel * _Nullable existing) {
        if (existing) {
            if (completion) completion(nil, @"该邮箱已注册，请直接返回登录");
            return;
        }
        SCUserModel *user = [[SCUserModel alloc] init];
        user.userId = [NSString stringWithFormat:@"user_%@", NSUUID.UUID.UUIDString.lowercaseString];
        user.email = lowerEmail;
        user.nickname = [[lowerEmail componentsSeparatedByString:@"@"] firstObject] ?: @"音乐爱好者";
        user.salt = [SCPasswordHasher generateRandomSalt];
        user.passwordHash = [SCPasswordHasher hashPassword:password withSalt:user.salt];
        user.isGuest = NO;
        user.createdAt = [[NSDate date] timeIntervalSince1970];

        [[SCDatabaseManager sharedManager] saveUser:user completion:^(BOOL ok) {
            if (!ok) {
                if (completion) completion(nil, @"保存账号失败，请重试");
                return;
            }
            [weakSelf activateUser:user];
            [[SCSocialManager sharedManager] switchSessionForUser:user];
            if (completion) completion(user, nil);
        }];
    }];
}

/// 邮箱登录：按小写邮箱查库并校验密码哈希
- (void)loginWithEmail:(NSString *)email
              password:(NSString *)password
            completion:(void (^)(SCUserModel * _Nullable, NSString * _Nullable))completion {
    NSString *lowerEmail = [email stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchUserByEmail:lowerEmail completion:^(SCUserModel * _Nullable user) {
        if (!user || user.isGuest) {
            if (completion) completion(nil, @"账号不存在，请先点击「免费注册」");
            return;
        }
        if (![SCPasswordHasher verifyPassword:password salt:user.salt expectedHash:user.passwordHash]) {
            if (completion) completion(nil, @"邮箱或密码错误，请重新输入");
            return;
        }
        [weakSelf activateUser:user];
        [[SCSocialManager sharedManager] switchSessionForUser:user];
        if (completion) completion(user, nil);
    }];
}

#pragma mark - 游客模式 / 演示账号 / 资料更新

/// 游客登录：查询固定 SCGuestUserId(@"guest")；若历史曾进入过游客模式则直接激活并恢复其 WCDB 资产
- (void)loginAsGuestWithCompletion:(void (^)(SCUserModel *))completion {
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchUserById:SCGuestUserId completion:^(SCUserModel * _Nullable existing) {
        if (existing) {
            [weakSelf activateUser:existing];
            [[SCSocialManager sharedManager] switchSessionForUser:existing];
            if (completion) completion(existing);
            return;
        }
        SCUserModel *guest = [[SCUserModel alloc] init];
        guest.userId = SCGuestUserId;
        guest.email = @"guest@local";
        guest.nickname = @"游客 (Guest)";
        guest.passwordHash = @"";
        guest.salt = @"";
        guest.isGuest = YES;
        guest.createdAt = [[NSDate date] timeIntervalSince1970];

        [[SCDatabaseManager sharedManager] saveUser:guest completion:^(BOOL ok) {
            [weakSelf activateUser:guest];
            [[SCSocialManager sharedManager] switchSessionForUser:guest];
            if (completion) completion(guest);
        }];
    }];
}

/// 演示账号一键登录：优先连接 Go 后端 /api/v1/auth/demo，未启动则回退本地 WCDB
- (void)loginAsDemoAccountWithCompletion:(void (^)(SCUserModel * _Nullable, NSString * _Nullable))completion {
    __weak typeof(self) weakSelf = self;

    void (^localDemoFallback)(void) = ^{
        [[SCDatabaseManager sharedManager] fetchUserById:SCDemoUserId completion:^(SCUserModel * _Nullable existing) {
            if (existing) {
                [weakSelf activateUser:existing];
                [[SCSocialManager sharedManager] switchSessionForUser:existing];
                if (completion) completion(existing, nil);
                return;
            }
            SCUserModel *demo = [[SCUserModel alloc] init];
            demo.userId = SCDemoUserId;
            demo.email = @"demo@spotify.local";
            demo.nickname = @"Spotify 体验官";
            demo.salt = [SCPasswordHasher generateRandomSalt];
            demo.passwordHash = [SCPasswordHasher hashPassword:@"Spotify123" withSalt:demo.salt];
            demo.isGuest = NO;
            demo.createdAt = [[NSDate date] timeIntervalSince1970];

            [[SCDatabaseManager sharedManager] saveUser:demo completion:^(BOOL ok) {
                if (!ok) {
                    if (completion) completion(nil, @"演示账号初始化失败，请重试");
                    return;
                }
                [weakSelf activateUser:demo];
                [[SCSocialManager sharedManager] switchSessionForUser:demo];
                if (completion) completion(demo, nil);
            }];
        }];
    };

    [[SCSocialAPIClient sharedClient] demoLoginWithCompletion:^(NSDictionary * _Nullable json, NSError * _Nullable error) {
        if (json && !error) {
            [weakSelf syncCloudUserFromAuthJSON:json rawPassword:@"Spotify123" completion:^(SCUserModel * _Nullable user) {
                if (user) {
                    [[SCSocialManager sharedManager] adoptAuthResponse:json];
                    [weakSelf activateUser:user];
                    if (completion) completion(user, nil);
                } else {
                    localDemoFallback();
                }
            }];
            return;
        }
        localDemoFallback();
    }];
}

- (void)syncCloudUserFromAuthJSON:(NSDictionary *)json rawPassword:(NSString *)password completion:(void (^)(SCUserModel * _Nullable))completion {
    NSDictionary *uDict = [json[@"user"] isKindOfClass:[NSDictionary class]] ? json[@"user"] : nil;
    NSString *username = [uDict[@"username"] isKindOfClass:[NSString class]] ? uDict[@"username"] : @"demo_spotify";
    NSString *nickname = [uDict[@"nickname"] isKindOfClass:[NSString class]] ? uDict[@"nickname"] : username;
    NSString *email = [uDict[@"email"] isKindOfClass:[NSString class]] ? uDict[@"email"] : [NSString stringWithFormat:@"%@@local", username.lowercaseString];
    NSString *localUserId = [NSString stringWithFormat:@"u_%@", username.lowercaseString];

    SCUserModel *user = [[SCUserModel alloc] init];
    user.userId = localUserId;
    user.nickname = nickname;
    user.email = email;
    user.salt = [SCPasswordHasher generateRandomSalt];
    user.passwordHash = [SCPasswordHasher hashPassword:(password ?: @"Spotify123") withSalt:user.salt];
    user.isGuest = NO;
    user.createdAt = [[NSDate date] timeIntervalSince1970];

    [[SCDatabaseManager sharedManager] saveUser:user completion:^(BOOL ok) {
        if (completion) completion(ok ? user : nil);
    }];
}
/// 更新当前用户昵称并持久化到 WCDB
- (void)updateNickname:(NSString *)nickname completion:(void (^)(BOOL))completion {
    if (!self.currentUser || nickname.length == 0) {
        if (completion) completion(NO);
        return;
    }
    self.currentUser.nickname = nickname;
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] saveUser:self.currentUser completion:^(BOOL ok) {
        if (ok) {
            [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:weakSelf.currentUser];
        }
        if (completion) completion(ok);
    }];
}

#pragma mark - 自定义头像按账号本地持久化

- (nullable NSString *)avatarFilePathForUserId:(NSString *)userId {
    if (userId.length == 0) return nil;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"];
    NSMutableString *safe = [NSMutableString stringWithCapacity:userId.length];
    for (NSUInteger i = 0; i < userId.length; i++) {
        unichar ch = [userId characterAtIndex:i];
        if ([allowed characterIsMember:ch]) {
            [safe appendFormat:@"%C", ch];
        } else {
            [safe appendString:@"_"];
        }
    }
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"Avatars"];
    return [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.jpg", safe]];
}

- (nullable UIImage *)currentUserAvatarImage {
    NSString *uid = self.currentUser.userId;
    if (uid.length == 0) return nil;
    if ([self.cachedAvatarUserId isEqualToString:uid]) {
        return self.cachedAvatarImage;
    }
    UIImage *img = [self avatarImageForUserId:uid];
    self.cachedAvatarUserId = uid;
    self.cachedAvatarImage = img;
    return img;
}

- (nullable UIImage *)avatarImageForUserId:(NSString *)userId {
    if (userId.length == 0) return nil;
    if ([self.cachedAvatarUserId isEqualToString:userId]) {
        return self.cachedAvatarImage;
    }
    NSString *path = [self avatarFilePathForUserId:userId];
    return (path.length > 0 && [[NSFileManager defaultManager] fileExistsAtPath:path])
        ? [UIImage imageWithContentsOfFile:path]
        : nil;
}

- (void)updateCurrentUserAvatarImage:(nullable UIImage *)image
                          completion:(nullable void (^)(BOOL ok))completion {
    NSString *uid = self.currentUser.userId;
    NSString *path = [self avatarFilePathForUserId:uid];
    if (uid.length == 0 || path.length == 0) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        return;
    }

    self.cachedAvatarUserId = uid;
    self.cachedAvatarImage = image;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        BOOL ok = NO;
        if (image) {
            NSString *dir = [path stringByDeletingLastPathComponent];
            if (![fm fileExistsAtPath:dir]) {
                [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            }
            NSData *data = UIImageJPEGRepresentation(image, 0.85);
            ok = (data != nil) && [data writeToFile:path options:NSDataWritingAtomic error:nil];
        } else {
            if ([fm fileExistsAtPath:path]) {
                ok = [fm removeItemAtPath:path error:nil];
            } else {
                ok = YES;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf && !ok && image) {
                strongSelf.cachedAvatarUserId = nil;
                strongSelf.cachedAvatarImage = nil;
            }
            if (strongSelf) {
                [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:strongSelf.currentUser];
            }
            if (completion) completion(ok);
        });
    });
}

+ (void)applyCurrentAvatarToButton:(UIButton *)button
           fallbackBackgroundColor:(nullable UIColor *)fallbackColor {
    if (!button) return;
    SCUserManager *um = [SCUserManager sharedManager];
    SCUserModel *user = um.currentUser;
    UIImage *avatarImg = [um currentUserAvatarImage];

    button.clipsToBounds = YES;
    button.imageView.contentMode = UIViewContentModeScaleAspectFill;
    if (avatarImg) {
        UIImage *orig = [avatarImg imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        [button setTitle:@"" forState:UIControlStateNormal];
        [button setBackgroundImage:orig forState:UIControlStateNormal];
        button.backgroundColor = [UIColor clearColor];
    } else {
        [button setBackgroundImage:nil forState:UIControlStateNormal];
        [button setTitle:(user ? [user avatarInitial] : @"G") forState:UIControlStateNormal];
        UIColor *defaultBg = user.isGuest
            ? [UIColor colorWithRed:0xB4/255.0 green:0x6B/255.0 blue:0x48/255.0 alpha:1.0]
            : [UIColor colorWithRed:0x50/255.0 green:0x9B/255.0 blue:0xF5/255.0 alpha:1.0];
        button.backgroundColor = fallbackColor ?: defaultBg;
    }
}

#pragma mark - 多账号列表与一键切换

- (void)recordSavedAccountId:(NSString *)userId {
    if (userId.length == 0) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSArray<NSString *> *existing = [ud stringArrayForKey:kSCSavedAccountIdsDefaultsKey] ?: @[];
    NSMutableArray<NSString *> *updated = [existing mutableCopy];
    if (![updated containsObject:userId]) {
        [updated addObject:userId];
        [ud setObject:updated forKey:kSCSavedAccountIdsDefaultsKey];
    }
}

- (void)fetchSavedAccountsWithCompletion:(void (^)(NSArray<SCUserModel *> *))completion {
    NSArray<NSString *> *ids = [[NSUserDefaults standardUserDefaults] stringArrayForKey:kSCSavedAccountIdsDefaultsKey] ?: @[];
    [[SCDatabaseManager sharedManager] fetchUsersByIds:ids completion:completion];
}

- (void)fetchSwitchableAccountsWithCompletion:(void (^)(NSArray<SCUserModel *> *))completion {
    [self fetchSavedAccountsWithCompletion:^(NSArray<SCUserModel *> *accounts) {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSMutableArray<SCUserModel *> *available = [NSMutableArray arrayWithCapacity:accounts.count];
        for (SCUserModel *account in accounts) {
            if (![defaults boolForKey:SCRevokedSessionKey(account.userId)]) {
                [available addObject:account];
            }
        }
        if (completion) completion([available copy]);
    }];
}

- (void)switchToSavedAccount:(SCUserModel *)targetUser
                  completion:(nullable void (^)(BOOL, NSString * _Nullable))completion {
    NSString *targetId = targetUser.userId;
    NSArray<NSString *> *saved = [[NSUserDefaults standardUserDefaults] stringArrayForKey:kSCSavedAccountIdsDefaultsKey];
    if (!self.currentUser || targetId.length == 0 || ![saved containsObject:targetId]) {
        if (completion) completion(NO, @"请先登录或添加该账号");
        return;
    }
    if ([self.currentUser.userId isEqualToString:targetId]) {
        if (completion) completion(YES, nil);
        return;
    }
    SCUserModel *sourceUser = self.currentUser;
    [[SCDatabaseManager sharedManager] fetchUserById:targetId completion:^(SCUserModel * _Nullable user) {
        if (!user || self.currentUser != sourceUser) {
            if (completion) completion(NO, @"账号状态已变化，请重新选择");
            return;
        }
        // 列表加载后账号可能已被彻底退出，切换时再次核对授权。
        if ([[NSUserDefaults standardUserDefaults] boolForKey:SCRevokedSessionKey(targetId)]) {
            if (completion) completion(NO, @"该账号已从快捷切换中移除");
            return;
        }
        [self activateUser:user];
        [[SCSocialManager sharedManager] switchSessionForUser:user];
        if (completion) completion(YES, nil);
    }];
}

- (void)returnToLoginKeepingSavedSessions {
    // 和直接切号一样断开 WebSocket、退出房间，保留已经授权的逐账号会话。
    [[SCSocialManager sharedManager] switchSessionForUser:nil];
    [self clearCurrentUser];
}

/// 彻底退出时撤销当前账号的登录授权，但保留账号列表和其他账号的会话。
- (void)logout {
    NSString *uid = self.currentUser.userId;
    if (uid.length > 0 && !self.currentUser.isGuest && ![uid isEqualToString:SCDemoUserId]) {
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:SCRevokedSessionKey(uid)];
    }
    [[SCSocialManager sharedManager] logoutCloudSession];
    [self clearCurrentUser];
}

- (void)clearCurrentUser {
    self.cachedAvatarUserId = nil;
    self.cachedAvatarImage = nil;
    self.currentUser = nil;
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSCCurrentUserIdDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:nil];
}

/// 统一激活用户会话：更新内存模型 -> 写入 NSUserDefaults -> 广播用户切换通知
- (void)activateUser:(SCUserModel *)user {
    self.cachedAvatarUserId = nil;
    self.cachedAvatarImage = nil;
    self.currentUser = user;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:SCRevokedSessionKey(user.userId)];
    [defaults setObject:user.userId forKey:kSCCurrentUserIdDefaultsKey];
    [self recordSavedAccountId:user.userId];
    [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:user];
}

@end




