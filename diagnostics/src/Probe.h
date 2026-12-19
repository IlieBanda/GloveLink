#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
NSString *memoryInfo(void);
NSString *vulkanInfo(void);
NSString *benchmark(int fps,int seconds,int mode,void (^progress)(double));
NSString *memoryRun(int mb,void (^progress)(double));
void resetLab(void);
void stopLab(void);
NS_ASSUME_NONNULL_END
