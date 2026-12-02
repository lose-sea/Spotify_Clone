//
//  SCUserManager.m
//  SpotifyClone
//

#import "SCUserManager.h"
#import "../Database/SCDatabaseManager.h"
#import "../Utils/SCPasswordHasher.h"

NSNotificationName const SCUserDidChangeNotification = @"SCUserDidChangeNotification";
NSString *const SCGuestUserId = @"guest";
static NSString *const kSCCurrentUserIdDefaultsKey = @"com.spotifyclone.currentUserId";

@interface SCUserManager ()
@property (nonatomic, strong, readwrite, nullable) SCUserModel *currentUser;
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

- (void)restoreSessionWithCompletion:(void (^)(BOOL))completion {
    NSString *savedId = [[NSUserDefaults standardUserDefaults] stringForKey:kSCCurrentUserIdDefaultsKey];
    if (savedId.length == 0) {
        if (completion) completion(NO);
        return;
    }
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchUserById:savedId completion:^(SCUserModel * _Nullable user) {
        weakSelf.currentUser = user;
        if (user) {
            [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:user];
        }
        if (completion) completion(user != nil);
    }];
}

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
            if (completion) completion(user, nil);
        }];
    }];
}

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
        if (completion) completion(user, nil);
    }];
}

- (void)loginAsGuestWithCompletion:(void (^)(SCUserModel *))completion {
    __weak typeof(self) weakSelf = self;
    [[SCDatabaseManager sharedManager] fetchUserById:SCGuestUserId completion:^(SCUserModel * _Nullable existing) {
        if (existing) {
            [weakSelf activateUser:existing];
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
            if (completion) completion(guest);
        }];
    }];
}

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

- (void)logout {
    self.currentUser = nil;
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSCCurrentUserIdDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:nil];
}

- (void)activateUser:(SCUserModel *)user {
    self.currentUser = user;
    [[NSUserDefaults standardUserDefaults] setObject:user.userId forKey:kSCCurrentUserIdDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:SCUserDidChangeNotification object:user];
}

@end
