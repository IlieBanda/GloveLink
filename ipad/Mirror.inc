#import <AVFoundation/AVFoundation.h>
static __weak AVSampleBufferVideoRenderer *screen;
void setMirrorRenderer(AVSampleBufferVideoRenderer *renderer){
 @synchronized([AVSampleBufferDisplayLayer class]){ screen=renderer; }
}
static void mirrorEye(CVPixelBufferRef image){

 double now=CACurrentMediaTime();

 AVSampleBufferVideoRenderer *r;
 @synchronized([AVSampleBufferDisplayLayer class]){r=screen;}
 if(!r)return;

 if(r.requiresFlushToResumeDecoding)[r flush];
 if(!r.readyForMoreMediaData)return;
 CMVideoFormatDescriptionRef fmt=NULL;
 if(CMVideoFormatDescriptionCreateForImageBuffer(NULL,image,&fmt))return;
 CMSampleTimingInfo timing={kCMTimeInvalid,CMTimeMakeWithSeconds(now,1000000),kCMTimeInvalid};
 CMSampleBufferRef s=NULL;
 if(!CMSampleBufferCreateReadyWithImageBuffer(NULL,image,fmt,&timing,&s)){
 CFArrayRef a=CMSampleBufferGetSampleAttachmentsArray(s,true);
 if(a)CFDictionarySetValue((CFMutableDictionaryRef)CFArrayGetValueAtIndex(a,0),kCMSampleAttachmentKey_DisplayImmediately,kCFBooleanTrue);
 [r enqueueSampleBuffer:s];CFRelease(s);
 }
 CFRelease(fmt);
}
