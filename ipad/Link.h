#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
void resetLink(void);
void stopLink(void);
void pauseLink(BOOL pause);
BOOL hasAlyxSession(void);
NSString *runLink(NSString *ip,int size,int fps,int rate,int codec,BOOL game,void (^update)(NSString *));
NS_ASSUME_NONNULL_END
@class AVSampleBufferVideoRenderer;
void setMirrorRenderer(AVSampleBufferVideoRenderer * _Nullable renderer);
