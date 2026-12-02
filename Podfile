# SpotifyClone · CocoaPods 依赖配置
# 参考旧项目 Spotify_MusicPlayer/Podfile 兼容方案，固定 5 个核心库：
# - AFNetworking (4.0.1)  : HTTP 网络请求封装
# - SDWebImage   (5.21.7) : 异步封面图片加载与内存/磁盘缓存
# - YYModel      (1.0.4)  : JSON -> Objective-C Model 映射
# - Masonry      (1.1.0)  : 纯代码链式 Auto Layout 布局
# - WCDB.objc    (2.1.16) : Objective-C 版 WCDB（SQLite 持久化）

platform :ios, '15.0'
use_frameworks! :linkage => :static

target 'SpotifyClone' do
  pod 'AFNetworking', '4.0.1'
  pod 'SDWebImage', '5.21.7'
  pod 'YYModel', '1.0.4'
  pod 'Masonry', '1.1.0'
  pod 'WCDB.objc', '2.1.16'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      # 统一 Pods 最低部署版本为 iOS 15.0，消除 Xcode 27 编译告警
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
      config.build_settings['SWIFT_VERSION'] = '5.0'
    end
  end

  # 1) 适配 iOS 26/27 SDK：<netinet6/in6.h> 已转为私有头文件，
  #    <netinet/in.h> 已包含所需定义，自动移除 AFNetworking 中的该行引用。
  afnetworking_dir = File.join(installer.sandbox.root.to_s, 'AFNetworking')
  if Dir.exist?(afnetworking_dir)
    Dir.glob(File.join(afnetworking_dir, '**', '*.{m,h}')).each do |file|
      source = File.read(file)
      patched = source.gsub(/^#import\s+<netinet6\/in6\.h>\s*$\n?/, '')
      next if patched == source
      File.chmod(0644, file)
      File.write(file, patched)
      puts "[post_install] 已修复 AFNetworking in6.h 兼容问题: #{file}"
    end
  end

  # 2) 将 Config/Config.example.xcconfig 与可选的 Config/Secrets.xcconfig 注入 Pods 生成的 xcconfig，
  #    这样无需改动 project.pbxproj，也不会与 CocoaPods 的 baseConfiguration 产生冲突。
  xcconfig_glob = File.join(installer.sandbox.root.to_s, 'Target Support Files', 'Pods-SpotifyClone', 'Pods-SpotifyClone.*.xcconfig')
  Dir.glob(xcconfig_glob).each do |xcconfig_path|
    content = File.read(xcconfig_path)
    include_block = "\n// SpotifyClone 环境配置注入\n#include \"../../../Config/Config.example.xcconfig\"\n#include? \"../../../Config/Secrets.xcconfig\"\n"
    next if content.include?('Config.example.xcconfig')
    File.write(xcconfig_path, content + include_block)
    puts "[post_install] 已注入环境配置 xcconfig: #{File.basename(xcconfig_path)}"
  end
end
