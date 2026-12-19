#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
void resetLink(void);
void stopLink(void);
NSString *runLink(NSString *ip,int size,int fps,int rate,int codec,void (^update)(NSString *));
NS_ASSUME_NONNULL_END
