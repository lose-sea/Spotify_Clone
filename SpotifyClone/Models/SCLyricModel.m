//
//  SCLyricModel.m
//  SpotifyClone
//

//  【架构定位】Models 模型层 - 歌词二分查找匹配实现。
//

#import "SCLyricModel.h"

@implementation SCLyricLine
@end

@implementation SCLyricModel

/// 基于有序时间戳数组执行 O(log N) 二分查找，定位当前播放时刻对应的最后一句已开始歌词（upper_bound 变体）
- (NSInteger)lineIndexForTime:(NSTimeInterval)currentTime {
    if (self.lines.count == 0) {
        return NSNotFound;
    }
    NSInteger left = 0;
    NSInteger right = (NSInteger)self.lines.count - 1;
    NSInteger result = NSNotFound;
    while (left <= right) {
        // 使用 left + (right - left) / 2 防止 (left + right) 整数溢出
        NSInteger mid = left + (right - left) / 2;
        // +0.12s 提前量补偿：AVPlayer 周期回调间隔与 UI 滚动动画存在轻微延迟，提前 120ms 触发高亮能让视觉卡点更跟手
        if (self.lines[mid].timestamp <= currentTime + 0.12) {
            result = mid; // 记录当前满足条件的最靠后候选下标，继续向右半区探测是否有更接近 currentTime 的行
            left = mid + 1;
        } else {
            right = mid - 1;
        }
    }
    return result;
}

@end
