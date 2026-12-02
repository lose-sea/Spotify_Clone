//
//  SCLyricModel.m
//  SpotifyClone
//

#import "SCLyricModel.h"

@implementation SCLyricLine
@end

@implementation SCLyricModel

- (NSInteger)lineIndexForTime:(NSTimeInterval)currentTime {
    if (self.lines.count == 0) {
        return NSNotFound;
    }
    NSInteger left = 0;
    NSInteger right = (NSInteger)self.lines.count - 1;
    NSInteger result = NSNotFound;
    while (left <= right) {
        NSInteger mid = left + (right - left) / 2;
        if (self.lines[mid].timestamp <= currentTime + 0.12) {
            result = mid;
            left = mid + 1;
        } else {
            right = mid - 1;
        }
    }
    return result;
}

@end
