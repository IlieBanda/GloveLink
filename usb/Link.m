#import "Link.h"
#import <ifaddrs.h>
#import <net/if.h>
#import <Metal/Metal.h>
#import <VideoToolbox/VideoToolbox.h>
#import <QuartzCore/QuartzCore.h>
#import <stdatomic.h>
#import <arpa/inet.h>
#import <unistd.h>
#import <fcntl.h>
static atomic_bool stopped;
void resetLink(void){stopped=false;}
void stopLink(void){stopped=true;}
static void put(uint8_t *b,int i,uint32_t v){v=htonl(v);memcpy(b+i,&v,4);}
static uint32_t get(uint8_t *b,int i){uint32_t v;memcpy(&v,b+i,4);return ntohl(v);}
static uint64_t nowus(void){return CACurrentMediaTime()*1e6;}
static NSString *stats(NSArray *a){
 if(!a.count)return @"—";
 NSArray *s=[a sortedArrayUsingSelector:@selector(compare:)];
 return [NSString stringWithFormat:@"%.2f / %.2f", [s[(s.count-1)/2] doubleValue],[s[(int)ceil(.95*s.count)-1] doubleValue]];
}
static void add(NSMutableArray *a,double v){if(v>=0&&isfinite(v)){[a addObject:@(v)];if(a.count>600)[a removeObjectAtIndex:0];}}
static NSData *annex(CMSampleBufferRef s,int codec,BOOL *key){
 CMFormatDescriptionRef fmt=CMSampleBufferGetFormatDescription(s);
 CFArrayRef a=CMSampleBufferGetSampleAttachmentsArray(s,false);
 *key=!a||!CFArrayGetCount(a)||!CFDictionaryContainsKey(CFArrayGetValueAtIndex(a,0),kCMSampleAttachmentKey_NotSync);
 NSMutableData *out=[NSMutableData data];uint32_t prefix=htonl(1);
 int len=4;
 if(*key){
 for(int i=0;i<(codec==2?2:3);i++){
 const uint8_t *p=NULL;size_t n=0;
 OSStatus rc=codec==2?CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt,i,&p,&n,NULL,&len):CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(fmt,i,&p,&n,NULL,&len);
 if(rc||!p)return nil;
 [out appendBytes:&prefix length:4];[out appendBytes:p length:n];
 }}
 CMBlockBufferRef b=CMSampleBufferGetDataBuffer(s);
 if(!b||len!=4)return nil;
 size_t size=CMBlockBufferGetDataLength(b);
 for(size_t off=0;off+4<=size;){
 uint32_t n=0;CMBlockBufferCopyDataBytes(b,off,4,&n);n=ntohl(n);off+=4;
 if(!n||off+n>size)return nil;
 [out appendBytes:&prefix length:4];size_t pos=out.length;out.length+=n;
 CMBlockBufferCopyDataBytes(b,off,n,(uint8_t*)out.mutableBytes+pos);off+=n;
 }
 return out;
}
#define CHECK(x) do { OSStatus e=(x);if(e)return [NSString stringWithFormat:@"Ошибка %d · %s", (int)e,#x]; }while(0)
NSString *runLink(NSString *ip,int size,int fps,int rate,int codec,void (^update)(NSString *)){
 struct sockaddr_in dst={.sin_family=AF_INET,.sin_port=htons(48480)};
 if(inet_pton(AF_INET,ip.UTF8String,&dst.sin_addr)!=1)return @"Нужен IPv4 шлема";
 int fd=socket(AF_INET,SOCK_DGRAM,0);
 if(fd<0)return @"UDP socket error";
 int cap=1024*1024;setsockopt(fd,SOL_SOCKET,SO_SNDBUF,&cap,sizeof(cap));
 fcntl(fd,F_SETFL,O_NONBLOCK);
 struct ifaddrs *list=NULL;unsigned idx=0;struct sockaddr_in src={0};
 if(!getifaddrs(&list)){
 for(struct ifaddrs *a=list;a;a=a->ifa_next){
 if(!a->ifa_addr||a->ifa_addr->sa_family!=AF_INET||strncmp(a->ifa_name,"en",2)||!strcmp(a->ifa_name,"en0")||!(a->ifa_flags&IFF_UP))continue;
 struct sockaddr_in local=*(struct sockaddr_in*)a->ifa_addr;
 if((ntohl(local.sin_addr.s_addr)>>16)!=0xa9fe)continue;
 idx=if_nametoindex(a->ifa_name);src=local;src.sin_port=0;break;
 }
 freeifaddrs(list);}
 if(!idx||setsockopt(fd,IPPROTO_IP,IP_BOUND_IF,&idx,sizeof idx)||bind(fd,(struct sockaddr*)&src,sizeof src)){
 close(fd);return @"Нет Ethernet 169.254.x.x. Проверь USB и настройки IPv4 на iPad.";}
 ip=[NSString stringWithFormat:@"%s → %@",inet_ntoa(src.sin_addr),ip];
 if(connect(fd,(struct sockaddr*)&dst,sizeof(dst))){close(fd);return @"Нет маршрута к Quest";}
 @try{
 id<MTLDevice> gpu=MTLCreateSystemDefaultDevice();
 id<MTLCommandQueue> queue=[gpu newCommandQueue];
 NSError *err=nil;
 NSString *src=[NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"scene" ofType:@"txt"] encoding:NSUTF8StringEncoding error:&err];
 id<MTLLibrary> lib=[gpu newLibraryWithSource:src options:nil error:&err];
 if(!lib)return err.localizedDescription?:@"Metal library unavailable";
 id<MTLComputePipelineState> pipe=[gpu newComputePipelineStateWithFunction:[lib newFunctionWithName:@"scene"] error:&err];
 if(!pipe||!queue)return err.localizedDescription?:@"Metal unavailable";
 VTCompressionSessionRef session=NULL;
 CVMetalTextureCacheRef cache=NULL;
 CVPixelBufferPoolRef pool=NULL;
 NSDictionary *attrs=@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),(id)kCVPixelBufferWidthKey:@(size*2),(id)kCVPixelBufferHeightKey:@(size),(id)kCVPixelBufferMetalCompatibilityKey:@YES,(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
 @try {
 CHECK(CVMetalTextureCacheCreate(NULL,NULL,gpu,NULL,&cache));
 CHECK(CVPixelBufferPoolCreate(NULL,NULL,(__bridge CFDictionaryRef)attrs,&pool));
 NSMutableDictionary *spec=[@{(id)kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder:@YES} mutableCopy];
 if(codec)spec[(id)kVTVideoEncoderSpecification_EnableLowLatencyRateControl]=@YES;
 OSStatus first=VTCompressionSessionCreate(NULL,(size*2),size,codec==2?kCMVideoCodecType_H264:kCMVideoCodecType_HEVC,(__bridge CFDictionaryRef)spec,(__bridge CFDictionaryRef)attrs,NULL,NULL,NULL,&session);
 if(first && codec){
 [spec removeObjectForKey:(id)kVTVideoEncoderSpecification_EnableLowLatencyRateControl];
 if(session){CFRelease(session);session=NULL;}
 CHECK(VTCompressionSessionCreate(NULL,(size*2),size,codec==2?kCMVideoCodecType_H264:kCMVideoCodecType_HEVC,(__bridge CFDictionaryRef)spec,(__bridge CFDictionaryRef)attrs,NULL,NULL,NULL,&session));
 }else if(first)return [NSString stringWithFormat:@"VT create %d",(int)first];
 NSDictionary *props=@{(id)kVTCompressionPropertyKey_RealTime:@YES,(id)kVTCompressionPropertyKey_AllowFrameReordering:@NO,(id)kVTCompressionPropertyKey_ExpectedFrameRate:@(fps),(id)kVTCompressionPropertyKey_AverageBitRate:@(rate*1000000),(id)kVTCompressionPropertyKey_MaxKeyFrameInterval:@(fps)};
 CHECK(VTSessionSetProperties(session,(__bridge CFDictionaryRef)props));
 NSMutableString *settings=[NSMutableString stringWithString:codec?@"LLRC: session OK":@"Standard"];
 if(first)[settings setString:[NSString stringWithFormat:@"LLRC отказ %d · повтор без LLRC",(int)first]];
 if(codec){
 for(NSString *key in @[(id)kVTCompressionPropertyKey_MaxFrameDelayCount,(id)kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality]){
 OSStatus rc=VTSessionSetProperty(session,(__bridge CFStringRef)key, [key isEqual:(id)kVTCompressionPropertyKey_MaxFrameDelayCount]?(__bridge CFTypeRef)@1:kCFBooleanTrue);
 CFTypeRef out=NULL;
 OSStatus read=VTSessionCopyProperty(session,(__bridge CFStringRef)key,NULL,&out);
 [settings appendFormat:@"\n%@: set %d · read %d · %@",key,(int)rc,(int)read,CFBridgingRelease(out)?:@"—"];
 }
 }
 CHECK(VTCompressionSessionPrepareToEncodeFrames(session));
 NSMutableArray *encs=[NSMutableArray new],*gpus=[NSMutableArray new],*rtts=[NSMutableArray new],*jitter=[NSMutableArray new],*ages=[NSMutableArray new],*decs=[NSMutableArray new];
 uint32_t sid=arc4random()|1;
 __block int sentFrames=0,sendErrors=0,encErrors=0,packets=0;
 __block long long bytes=0;
 double ping=0,last=0,next=0,seen=0,firstTime=0,prevRTT=-1;
 float values[40]={0};uint64_t stamp=0;int frame=0,miss=0,pings=0,replies=0;
 NSString *report=@"Ожидание Quest";double sampleAt=0;
 while(!stopped)@autoreleasepool{
 double now=CACurrentMediaTime();
 if(now>=ping){
 uint8_t p[16]={0};put(p,0,0x474c5001);put(p,4,sid);uint64_t t=nowus();put(p,8,t>>32);put(p,12,t);send(fd,p,16,0);pings++;ping=now+.10;
 }
 uint8_t buf[512];ssize_t n;
 for(int k=0;k<128 && (n=recv(fd,buf,sizeof(buf),0))>=16;k++){
 if(get(buf,4)!=sid)continue;
 uint64_t t=((uint64_t)get(buf,8)<<32)|get(buf,12);
 if(get(buf,0)==0x474c5201){
 double r=(nowus()-t)/1000.;add(rtts,r);if(prevRTT>=0)add(jitter,fabs(prevRTT-r));prevRTT=r;replies++;
 }else if(get(buf,0)==0x474c5401&&n==176&&t>stamp){
 stamp=t;seen=now;if(!firstTime)firstTime=now;
 for(int j=0;j<40;j++){uint32_t b=get(buf,16+j*4);memcpy(values+j,&b,4);}
 if(values[39]>sampleAt){add(decs,values[34]);add(ages,values[35]);sampleAt=values[39];}
 }}
 BOOL live=seen&&now-seen<.75;
 if(now-last>.5){
 last=now;double dt=firstTime?MAX(.001,now-firstTime):1;
 @synchronized(encs){
 report=[NSString stringWithFormat:@"%@ · USB NCM · %@:48480\n%@ LL · %d×%d · %d FPS · цель %d Мбит/с\n%.1f с · ping %d/%d · %@\n\nмс · p50 / p95 · до 600 замеров\nRTT                  %@\nΔ RTT                %@\nGPU                  %@\nКодирование          %@\nДекодирование        %@\nПоза → текстура      %@\n\nFPS · передано %.1f · собрано %.1f\nНовые текстуры %.1f · OpenXR %.1f\nПоток %.2f Мбит/с · UDP %d пакетов\nПотери UDP* %.2f%% · неполных кадров %.0f\nПропуски хоста %d · ошибки VT %d · UDP %d\nQuest status %.0f · *оценка по фрагментам",live?@"ONLINE":@"WAITING",ip,codec==2?@"H.264":@"HEVC",2*size,size,fps,rate,firstTime?dt:0,replies,pings,first?@"LLRC fallback":@"LLRC OK",stats(rtts),stats(jitter),stats(gpus),stats(encs),stats(decs),stats(ages),sentFrames/dt,values[30],values[31],values[32],bytes*8e-6/dt,packets,values[33],values[36],miss,encErrors,sendErrors,values[37]];
 }
 update(report);
 }
 if(!live||now<next){usleep(1200);continue;}
 if(next==0||now-next>1./fps){if(next>0)miss++;next=now;}
 next+=1./fps;float params[31];memcpy(params,values,120);params[30]=now-firstTime;
 CVPixelBufferRef b=NULL;CVMetalTextureRef y=NULL,uv=NULL;
 @try{
 NSDictionary *limit=@{(id)kCVPixelBufferPoolAllocationThresholdKey:@10};
 CVReturn cr=CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(NULL,pool,(__bridge CFDictionaryRef)limit,&b);
 if(cr==kCVReturnWouldExceedAllocationThreshold){miss++;continue;}
 CHECK(cr);
 CHECK(CVMetalTextureCacheCreateTextureFromImage(NULL,cache,b,NULL,MTLPixelFormatR8Unorm,size*2,size,0,&y));
 CHECK(CVMetalTextureCacheCreateTextureFromImage(NULL,cache,b,NULL,MTLPixelFormatRG8Unorm,size,size/2,1,&uv));
 id<MTLCommandBuffer> cb=[queue commandBuffer];
 id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
 [enc setComputePipelineState:pipe];[enc setTexture:CVMetalTextureGetTexture(y) atIndex:0];[enc setTexture:CVMetalTextureGetTexture(uv) atIndex:1];
 [enc setBytes:params length:sizeof(params) atIndex:0];
 [enc dispatchThreads:MTLSizeMake(size*2,size,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];
 [enc endEncoding];[cb commit];[cb waitUntilCompleted];
 if(cb.status!=MTLCommandBufferStatusCompleted)return cb.error.localizedDescription?:@"Metal command failed";
 add(gpus,(cb.GPUEndTime-cb.GPUStartTime)*1000);
 double sent=CACurrentMediaTime();int idn=frame++;uint64_t pts=stamp;
 CHECK(VTCompressionSessionEncodeFrameWithOutputHandler(session,b,CMTimeMake(idn,fps),CMTimeMake(1,fps),NULL,NULL,^(OSStatus status,VTEncodeInfoFlags flags,CMSampleBufferRef sample){
 @autoreleasepool{
 double ms=(CACurrentMediaTime()-sent)*1000;BOOL key=NO;
 NSData *data=status||!sample?nil:annex(sample,codec,&key);
 @synchronized(encs){
 if(!data.length){encErrors++;return;}
 add(encs,ms);
 uint8_t packet[1232];int count=(int)((data.length+1199)/1200);
 put(packet,0,0x474c5601);put(packet,4,sid);put(packet,8,idn);put(packet,16,pts>>32);put(packet,20,pts);put(packet,24,size);put(packet,28,codec|(key?256:0));
 for(int j=0;j<count&&!stopped;j++){
 put(packet,12,(j<<16)|count);
 int len=(int)MIN(1200,data.length-j*1200);
 memcpy(packet+32,(uint8_t*)data.bytes+j*1200,len);
 if(send(fd,packet,32+len,0)<0){usleep(300);if(send(fd,packet,32+len,0)<0)sendErrors++;}
 packets++;bytes+=len;
 if((j&15)==15)usleep(240);
 }
 sentFrames++;
 }
 }
 }));
 }@finally{if(y)CFRelease(y);if(uv)CFRelease(uv);if(b)CFRelease(b);}
 }
 VTCompressionSessionCompleteFrames(session,kCMTimeInvalid);
 return [@"STOP · " stringByAppendingString:report];
 }@finally{if(session){VTCompressionSessionInvalidate(session);CFRelease(session);}if(cache)CFRelease(cache);if(pool)CFRelease(pool);}
 }@finally{close(fd);}
}
