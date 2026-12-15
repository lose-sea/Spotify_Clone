//
//  main.m
//  SpotifyClone
//
//  Created by lose_sea on 2026/12/1.
//
//  【架构定位】应用进程入口（C 语言启动点）。
//  【核心职责】创建主线程自动释放池，并通过 UIApplicationMain 启动 UIKit RunLoop 与 AppDelegate 生命周期。
//  【调用关系】系统内核加载可执行文件后首先执行 main() -> 启动 UIApplication -> 创建 AppDelegate 实例。
//

#import <UIKit/UIKit.h>
#import "AppDelegate.h"

int main(int argc, char * argv[]) {
    NSString * appDelegateClassName;
    @autoreleasepool {
        // Setup code that might create autoreleased objects goes here.
        // 将 AppDelegate 类名转为字符串；在 @autoreleasepool 结束时释放启动阶段产生的临时自动释放对象
        appDelegateClassName = NSStringFromClass([AppDelegate class]);
    }
    // 第三个参数传 nil 表示使用系统默认的 UIApplication 类；
    // 该函数内部会开启主线程 RunLoop（事件循环）并接管 App 生命周期，正常情况下不会返回
    return UIApplicationMain(argc, argv, nil, appDelegateClassName);
}
