#import "Probe.h"
#import <os/proc.h>
#import <mach/mach.h>
#import <Metal/Metal.h>
#import <VideoToolbox/VideoToolbox.h>
#import <QuartzCore/QuartzCore.h>
#define VK_USE_PLATFORM_METAL_EXT
#import <vulkan/vulkan.h>
NSString *memoryInfo(void){
 task_vm_info_data_t info={0};
 mach_msg_type_number_t n=TASK_VM_INFO_COUNT;
 task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&info,&n);
 double g=1073741824.;
 return [NSString stringWithFormat:@"RAM %.2f GiB  ·  Занято приложением %.2f GiB\nДоступно приложению ещё %.2f GiB",NSProcessInfo.processInfo.physicalMemory/g,info.phys_footprint/g,os_proc_available_memory()/g];
}

#import <stdatomic.h>
#import <sys/mman.h>
static atomic_bool stopped, pressured;
void resetLab(void){stopped=false;pressured=false;}
void stopLab(void){stopped=true;}
NSString *memoryRun(int mb,void (^progress)(double)){
 dispatch_source_t monitor=dispatch_source_create(DISPATCH_SOURCE_TYPE_MEMORYPRESSURE,0,DISPATCH_MEMORYPRESSURE_WARN|DISPATCH_MEMORYPRESSURE_CRITICAL,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0));
 dispatch_source_set_event_handler(monitor,^{pressured=true;});
 dispatch_resume(monitor);
 size_t block=32*1024*1024;
 void *pages[192]={0};
 int n=0;
 NSMutableString *log=[NSMutableString stringWithFormat:@"До нагрузки · %@\n",memoryInfo()];
 NSString *reason=@"достигнута цель";
 for(;n<MIN(192,mb/32);){
 if(pressured){reason=@"memory pressure";break;}
 if(stopped){reason=@"остановлено";break;}
 if(os_proc_available_memory()<block+2048ULL*1024*1024){reason=@"резерв 2 GiB";break;}
 if(NSProcessInfo.processInfo.thermalState>=NSProcessInfoThermalStateSerious){reason=@"нагрев";break;}
 void *p=mmap(NULL,block,PROT_READ|PROT_WRITE,MAP_ANON|MAP_PRIVATE,-1,0);
 if(p==MAP_FAILED){reason=@"mmap failed";break;}
 pages[n++]=p;
 arc4random_buf(p,block);
 progress((double)n*32/mb);
 if(n%16==0)[log appendFormat:@"%d MiB · %@\n",n*32,memoryInfo()];
 [NSThread sleepForTimeInterval:.09];
 }
 [log appendFormat:@"Пик нагрузки %d MiB · %@\n%@\n",n*32,reason,memoryInfo()];
 while(n)munmap(pages[--n],block);
 dispatch_source_cancel(monitor);
 [NSThread sleepForTimeInterval:.25];
 [log appendFormat:@"После освобождения · %@",memoryInfo()];
 return log;
}
#import "VK.inc"
#define CHECK(x) do { OSStatus e=(x);if(e)return [NSString stringWithFormat:@"Ошибка %d · %s", (int)e,#x]; }while(0)
NSString *benchmark(int fps,int seconds,int mode,void (^progress)(double)){
 id<MTLDevice> gpu=MTLCreateSystemDefaultDevice();
 id<MTLCommandQueue> queue=[gpu newCommandQueue];
 NSError *err=nil;
 NSString *src=@"#include <metal_stdlib>\nusing namespace metal; kernel void scene(texture2d<float, access::write> y [[texture(0)]],texture2d<float,access::write> uv [[texture(1)]],constant float &t [[buffer(0)]],uint2 p [[thread_position_in_grid]]){float2 a=float2(p.x%1600,p.y)/800.-1.;a.x+=(p.x>=1600?.035:-.035);float z=length(a)+.03;float v=sin(27.*z-5.*t+sin(19.*a.x+2.*t)*cos(16.*a.y));float f=fract(5./z+t);y.write(float4(.49+.24*v+.17*step(.5,f)),p);if(((p.x|p.y)&1)==0)uv.write(float4(.5+.18*sin(a.x+t),.5+.2*v,0.,0.),p/2);}";
 id<MTLLibrary> lib=[gpu newLibraryWithSource:src options:nil error:&err];
 if(!lib)return err.localizedDescription?:@"Metal library unavailable";
 id<MTLComputePipelineState> pipe=[gpu newComputePipelineStateWithFunction:[lib newFunctionWithName:@"scene"] error:&err];
 if(!pipe||!queue)return err.localizedDescription?:@"Metal unavailable";
 VTCompressionSessionRef session=NULL;
 CVMetalTextureCacheRef cache=NULL;
 CVPixelBufferPoolRef pool=NULL;
 NSDictionary *attrs=@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),(id)kCVPixelBufferWidthKey:@3200,(id)kCVPixelBufferHeightKey:@1600,(id)kCVPixelBufferMetalCompatibilityKey:@YES,(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
 @try {
 CHECK(CVMetalTextureCacheCreate(NULL,NULL,gpu,NULL,&cache));
 CHECK(CVPixelBufferPoolCreate(NULL,NULL,(__bridge CFDictionaryRef)attrs,&pool));
 NSMutableDictionary *spec=[@{(id)kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder:@YES} mutableCopy];
 if(mode)spec[(id)kVTVideoEncoderSpecification_EnableLowLatencyRateControl]=@YES;
 OSStatus first=VTCompressionSessionCreate(NULL,3200,1600,mode==2?kCMVideoCodecType_H264:kCMVideoCodecType_HEVC,(__bridge CFDictionaryRef)spec,(__bridge CFDictionaryRef)attrs,NULL,NULL,NULL,&session);
 if(first && mode){
 [spec removeObjectForKey:(id)kVTVideoEncoderSpecification_EnableLowLatencyRateControl];
 if(session){CFRelease(session);session=NULL;}
 CHECK(VTCompressionSessionCreate(NULL,3200,1600,mode==2?kCMVideoCodecType_H264:kCMVideoCodecType_HEVC,(__bridge CFDictionaryRef)spec,(__bridge CFDictionaryRef)attrs,NULL,NULL,NULL,&session));
 }else if(first)return [NSString stringWithFormat:@"VT create %d",(int)first];
 NSDictionary *props=@{(id)kVTCompressionPropertyKey_RealTime:@YES,(id)kVTCompressionPropertyKey_AllowFrameReordering:@NO,(id)kVTCompressionPropertyKey_ExpectedFrameRate:@(fps),(id)kVTCompressionPropertyKey_AverageBitRate:@80000000,(id)kVTCompressionPropertyKey_MaxKeyFrameInterval:@(fps)};
 CHECK(VTSessionSetProperties(session,(__bridge CFDictionaryRef)props));
 NSMutableString *settings=[NSMutableString stringWithString:mode?@"LLRC: session OK":@"Standard"];
 if(first)[settings setString:[NSString stringWithFormat:@"LLRC отказ %d · повтор без LLRC",(int)first]];
 if(mode){
 for(NSString *key in @[(id)kVTCompressionPropertyKey_MaxFrameDelayCount,(id)kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality]){
 OSStatus rc=VTSessionSetProperty(session,(__bridge CFStringRef)key, [key isEqual:(id)kVTCompressionPropertyKey_MaxFrameDelayCount]?(__bridge CFTypeRef)@1:kCFBooleanTrue);
 CFTypeRef out=NULL;
 OSStatus read=VTSessionCopyProperty(session,(__bridge CFStringRef)key,NULL,&out);
 [settings appendFormat:@"\n%@: set %d · read %d · %@",key,(int)rc,(int)read,CFBridgingRelease(out)?:@"—"];
 }
 }
 CHECK(VTCompressionSessionPrepareToEncodeFrames(session));
 NSMutableArray<NSNumber*> *times=[NSMutableArray array];
 __block long long bytes=0;
 __block int error=0;
 double start=CACurrentMediaTime(),gpuMS=0;
 __block int pending=0; int peak=0;
 int total=fps*seconds,miss=0,submitted=0;
 NSString *mid=@"";
 for(int i=0;i<total;i++)@autoreleasepool{
 if(stopped || NSProcessInfo.processInfo.thermalState>=NSProcessInfoThermalStateSerious)return @"Остановлено";
 double pause=start+i/(double)fps-CACurrentMediaTime();
 if(pause>0)[NSThread sleepForTimeInterval:pause];
 if(i%fps==0)progress((double)i/total);
 if(i==total/2)mid=memoryInfo();
 if(pause < -1./fps){miss++;continue;}
 CVPixelBufferRef b=NULL;CVMetalTextureRef y=NULL,uv=NULL;
 @try{
 NSDictionary *limit=@{(id)kCVPixelBufferPoolAllocationThresholdKey:@10};
 CVReturn cr=CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(NULL,pool,(__bridge CFDictionaryRef)limit,&b);
 if(cr==kCVReturnWouldExceedAllocationThreshold){miss++;continue;}
 CHECK(cr);
 CHECK(CVMetalTextureCacheCreateTextureFromImage(NULL,cache,b,NULL,MTLPixelFormatR8Unorm,3200,1600,0,&y));
 CHECK(CVMetalTextureCacheCreateTextureFromImage(NULL,cache,b,NULL,MTLPixelFormatRG8Unorm,1600,800,1,&uv));
 id<MTLCommandBuffer> cb=[queue commandBuffer];
 id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
 [enc setComputePipelineState:pipe];[enc setTexture:CVMetalTextureGetTexture(y) atIndex:0];[enc setTexture:CVMetalTextureGetTexture(uv) atIndex:1];
 float t=(float)i/fps;[enc setBytes:&t length:4 atIndex:0];
 [enc dispatchThreads:MTLSizeMake(3200,1600,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];
 [enc endEncoding];[cb commit];[cb waitUntilCompleted];
 if(cb.status!=MTLCommandBufferStatusCompleted)return cb.error.localizedDescription?:@"Metal command failed";
 gpuMS+=(cb.GPUEndTime-cb.GPUStartTime)*1000;
 @synchronized(times){pending++;peak=MAX(peak,pending);}
 double sent=CACurrentMediaTime();
 CHECK(VTCompressionSessionEncodeFrameWithOutputHandler(session,b,CMTimeMake(i,fps),CMTimeMake(1,fps),NULL,NULL,^(OSStatus status,VTEncodeInfoFlags flags,CMSampleBufferRef sample){
 double ms=(CACurrentMediaTime()-sent)*1000;
 @synchronized(times){
 pending--;if(status)error=status;
 if(!status && sample && !(flags&kVTEncodeInfo_FrameDropped)){[times addObject:@(ms)];bytes+=CMSampleBufferGetTotalSampleSize(sample);}
 }
 }));
 submitted++;
 }@finally{if(y)CFRelease(y);if(uv)CFRelease(uv);if(b)CFRelease(b);}
 }
 CHECK(VTCompressionSessionCompleteFrames(session,kCMTimeInvalid));
 double duration=MAX(seconds,CACurrentMediaTime()-start);
 @synchronized(times){
 [times sortUsingSelector:@selector(compare:)];
 int n=(int)times.count;
 if(!n)return [NSString stringWithFormat:@"Нет выходных кадров · OSStatus %d · пропусков %d",error,miss];
 [settings appendFormat:@"\nПик кадров в обработке: %d",peak];
 return [NSString stringWithFormat:@"%@\nHW · %.2f кадр/с · %.1f Мбит/с\nГотово %d из %d · пропуски подачи %d · потери кодера %d\nКодирование p50 %.2f мс · p95 %.2f мс\nMetal GPU в среднем %.2f мс · OSStatus %d\nВ середине теста\n%@",settings,n/duration,bytes*8e-6/duration,n,total,miss,submitted-n,times[(n-1)/2].doubleValue,times[(int)ceil(.95*n)-1].doubleValue,gpuMS/MAX(1,submitted),error,mid];
 }
 }@finally{if(session){VTCompressionSessionInvalidate(session);CFRelease(session);}if(cache)CFRelease(cache);if(pool)CFRelease(pool);}
}
