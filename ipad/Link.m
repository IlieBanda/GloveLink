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
#import <os/proc.h>
#include "Remote.inc"
#include "Mirror.inc"
static atomic_bool stopped;
void resetLink(void){pausedLink=false;stopped=false;}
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
#include "Speed.inc"
static NSString *streamLink(NSString *ip,int size,int fps,int rate,int codec,BOOL game,void (^update)(NSString *)){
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
 if(codec==0)return speedTest(fd,update);
 id<MTLDevice> gpu=MTLCreateSystemDefaultDevice();
 id<MTLCommandQueue> queue=[gpu newCommandQueue];
 NSError *err=nil;
 NSString *src=[NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:(game?@"eyes":@"scene") ofType:@"txt"] encoding:NSUTF8StringEncoding error:&err];
 id<MTLLibrary> lib=[gpu newLibraryWithSource:src options:nil error:&err];
 if(!lib)return err.localizedDescription?:@"Metal library unavailable";
 id<MTLComputePipelineState> pipe=[gpu newComputePipelineStateWithFunction:[lib newFunctionWithName:@"scene"] error:&err];
 if(!pipe||!queue)return err.localizedDescription?:@"Metal unavailable";
 dispatch_queue_t sender=dispatch_queue_create("dev.glovelink.video",dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL,QOS_CLASS_USER_INTERACTIVE,0));
 __block atomic_int inflight=0;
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
 NSDictionary *props=@{(id)kVTCompressionPropertyKey_RealTime:@YES,(id)kVTCompressionPropertyKey_AllowFrameReordering:@NO,(id)kVTCompressionPropertyKey_ExpectedFrameRate:@(fps),(id)kVTCompressionPropertyKey_AverageBitRate:@(rate*1000000),(id)kVTCompressionPropertyKey_MaxKeyFrameInterval:@(MAX(1,fps/2))};
 CHECK(VTSessionSetProperties(session,(__bridge CFDictionaryRef)props));
 VTSessionSetProperty(session,kVTCompressionPropertyKey_ColorPrimaries,kCVImageBufferColorPrimaries_ITU_R_709_2);
 VTSessionSetProperty(session,kVTCompressionPropertyKey_TransferFunction,kCVImageBufferTransferFunction_ITU_R_709_2);
 VTSessionSetProperty(session,kVTCompressionPropertyKey_YCbCrMatrix,kCVImageBufferYCbCrMatrix_ITU_R_709_2);
 int extraFlags=([NSUserDefaults.standardUserDefaults boolForKey:@"legacyColor"]?512:0)|([NSUserDefaults.standardUserDefaults boolForKey:@"questStats"]?1024:0);
 double lastForce=0,previousTime=CACurrentMediaTime();int previousFrames=0;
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
 int warp=(int)[NSUserDefaults.standardUserDefaults integerForKey:@"reprojectHz"];
 int lead=(int)[NSUserDefaults.standardUserDefaults integerForKey:@"leadMs"];
 int confirmedWarp=-1,confirmedLead=0;
 int wanted=warp?warp:(int)[NSUserDefaults.standardUserDefaults integerForKey:@"questHz"];
 if(!warp&&fps==120)wanted=120;
 int backpressure=0;uint64_t lastPTS=0;
 int actual=0,modeMask=0,selected=0,hzStatus=0;
 double hzCheck=0,hzReply=0;
 unsigned oldGame=atomic_load(&gameFrames);
 uint32_t sid=(arc4random()&0xffffff)|0x51000001;
 __block int sentFrames=0,sendErrors=0,encErrors=0,packets=0;
 __block long long bytes=0;
 BOOL adapt=![NSUserDefaults.standardUserDefaults boolForKey:@"fixedRate"];
 int current=rate,prevErrors=0,stable=0,prevMissing=0;long long prevBytes=0;
 double mbps=0,lastRate=0;BOOL requestSeen=NO;
 double ping=0,last=0,next=0,seen=0,firstTime=0,prevRTT=-1;
 if(game&&ended)return @"Source 2 завершился. Открой приложение заново.";
 if(game&&started)hz=fps;
 if(game&&!started){gate=[NSCondition new];width=size;hz=fps;}
 float values[58]={0};BOOL touch=NO;uint64_t stamp=0;int frame=0,miss=0,pings=0,replies=0;
 NSString *report=@"Ожидание Quest";double sampleAt=0;
 while(!stopped)@autoreleasepool{
 double now=CACurrentMediaTime();
 if(now>=ping){
 uint8_t p[16]={0};put(p,0,0x474c5001);put(p,4,sid);uint64_t t=nowus();put(p,8,t>>32);put(p,12,t);send(fd,p,16,0);pings++;ping=now+.10;
 }
 if(now>=hzCheck){
 uint8_t query[24]={0};put(query,0,0x474c4809);put(query,4,sid);put(query,8,wanted);put(query,12,fps);put(query,16,warp?1:0);put(query,20,lead);
 send(fd,query,sizeof query,0);hzCheck=now+.5;
 }
 uint8_t buf[512];ssize_t n;
 for(int k=0;k<128 && (n=recv(fd,buf,sizeof(buf),0))>=16;k++){
 if(get(buf,4)!=sid)continue;
 if((n==24||n==32)&&get(buf,0)==0x474c4909){
 confirmedWarp=n==32?(int)get(buf,24):-1;confirmedLead=n==32?(int)get(buf,28):0;
 actual=get(buf,8);modeMask=get(buf,12);selected=get(buf,16);hzStatus=(int32_t)get(buf,20);hzReply=now;continue;
 }
 uint64_t t=((uint64_t)get(buf,8)<<32)|get(buf,12);
 if(get(buf,0)==0x474c5201){
 double r=(nowus()-t)/1000.;add(rtts,r);if(prevRTT>=0)add(jitter,fabs(prevRTT-r));prevRTT=r;replies++;
 }else if(get(buf,0)==0x474c5401&&(n==176||n==248)&&t>stamp){
 stamp=t;seen=now;if(!firstTime)firstTime=now;
 touch=n==248;memset(values+40,0,72);for(int j=0;j<(touch?58:40);j++){uint32_t b=get(buf,16+j*4);memcpy(values+j,&b,4);}
 if(game){
 BOOL valid=YES;
 for(int j=0;j<30;j++)if(!isfinite(values[j])||fabsf(values[j])>100)valid=NO;
 for(int j=0;j<2;j++)for(int k=7;k<11;k++)if(fabsf(values[j*11+k])<.01)valid=NO;
 for(int j=40;j<58;j++)if(!isfinite(values[j])||fabsf(values[j])>16)valid=NO;
 if(!valid)continue;
 [gate lock];memcpy(input,values,sizeof input);latest=stamp;received=CACurrentMediaTime();
 if(!started){if(!claimEngine()){[gate unlock];return @"Перезапусти приложение после проверки Source 2";}started=YES;memcpy(pose,input,sizeof pose);latched=stamp;
 NSThread *thread=[[NSThread alloc]initWithBlock:^{@autoreleasepool{bootEngine(size,fps);ended=true;}}];
 thread.stackSize=16*1024*1024;[thread start];}
 [gate unlock];
 if(!pausedLink&&!stopped)parkSession(NO);}
 if(values[39]>sampleAt){add(decs,values[34]);add(ages,values[35]);sampleAt=values[39];}
 }}
 if(values[37]==5)requestSeen=YES;
 BOOL live=seen&&now-seen<.75;
 if(game&&ended)return @"Source 2 завершился. Проверь журнал запуска.";
 if(game&&started&&(pausedLink||now-received>.75))parkSession(YES);
 if(now-last>.5){
 last=now;double dt=firstTime?MAX(.001,now-firstTime):1;
 @synchronized(encs){
 if(now-lastRate>=.95){
 mbps=(bytes-prevBytes)*8e-6/MAX(.01,now-lastRate);
 int missing=isfinite(values[36])&&values[36]>=0&&values[36]<1e8?(int)values[36]:0;
 BOOL congested=missing>prevMissing||sendErrors>prevErrors||requestSeen;
 int desired=current;
 if(live&&frame>0&&adapt){
 if(congested){desired=MAX(15,current*3/4);stable=0;}
 else if(bytes>prevBytes&&++stable>=4){desired=MIN(rate,current+MAX(5,current/10));stable=0;}
 if(desired!=current){
 OSStatus rc=VTSessionSetProperty(session,kVTCompressionPropertyKey_AverageBitRate,(__bridge CFTypeRef)@(desired*1000000));
 if(!rc)current=desired;else {adapt=NO;fprintf(stderr,"Bitrate change failed %d\n",(int)rc);}
 }
 }
 prevBytes=bytes;prevMissing=missing;prevErrors=sendErrors;lastRate=now;requestSeen=NO;
 }
 report=[NSString stringWithFormat:@"%@ · USB NCM · %@:48480\n%@ LL · %d×%d · %d FPS · цель %d Мбит/с\n%.1f с · ping %d/%d · %@\n\nмс · p50 / p95 · до 600 замеров\nRTT                  %@\nΔ RTT                %@\nGPU                  %@\nКодирование          %@\nДекодирование        %@\nПоза → текстура      %@\n\nFPS · передано %.1f · собрано %.1f\nНовые текстуры %.1f · OpenXR %.1f\nПоток %.2f Мбит/с · UDP %d пакетов\nПотери UDP* %.2f%% · неполных кадров %.0f\nПропуски хоста %d · ошибки VT %d · UDP %d\nQuest status %.0f · *оценка по фрагментам",live?@"ONLINE":@"WAITING",ip,codec==2?@"H.264":@"HEVC",2*size,size,fps,rate,firstTime?dt:0,replies,pings,first?@"LLRC fallback":@"LLRC OK",stats(rtts),stats(jitter),stats(gpus),stats(encs),stats(decs),stats(ages),sentFrames/dt,values[30],values[31],values[32],bytes*8e-6/dt,packets,values[33],values[36],miss,encErrors,sendErrors,values[37]];
 }
 report=[NSString stringWithFormat:@"%.1f Мбит/с · %@ %d/%d · декодер %.1f мс\n%@",mbps,adapt?@"авто":@"фикс.",current,rate,live?values[34]:-1,report];
 if(game)report=[NSString stringWithFormat:@"Source 2 · %@ · %d кадров\n%@",started?@"запуск запрошен":@"ожидание позы",frame,report];
 if(live)report=[NSString stringWithFormat:@"Touch %@ · L %.0f%% / R %.0f%% · A/B/X/Y %d/%d\n%@",touch?@"0.5":@"—",100*values[44],100*values[53],(int)fminf(15,fabsf(values[57]))&3,(int)fminf(15,fabsf(values[48]))&3,report];
 double recent=(frame-previousFrames)/MAX(.001,now-previousTime);
 unsigned submitted=atomic_load(&gameFrames);
 double engine=(submitted-oldGame)/MAX(.001,now-previousTime);
 oldGame=submitted;previousFrames=frame;previousTime=now;
 BOOL fresh=live&&hzReply&&now-hzReply<1.6;
 NSString *display=fresh&&actual>0?[NSString stringWithFormat:@"%d Гц",actual]:@"— Гц";
 NSMutableArray *modes=[NSMutableArray new];
 for(int i=0;i<4;i++)if(modeMask&(1<<i))[modes addObject:@[@"72",@"80",@"90",@"120"][i]];
 NSString *result=!fresh?@"нет данных от Quest":hzStatus==-1?@"расширение недоступно":hzStatus==-2?@"режим недоступен":hzStatus==-3?@"запрос отклонён":!selected?@"ожидание фокуса":actual==selected?@"подтверждено":@"ожидание переключения";
 NSString *goal=selected>0?[NSString stringWithFormat:@"%d Гц",selected]:wanted>0?[NSString stringWithFormat:@"%d Гц",wanted]:@"авто";
 report=[NSString stringWithFormat:@"%@ %.0f FPS · Видео %.0f FPS · %@ · %.1f Мбит/с · %.1f мс\nЭкран %@ · запрос %@ · %@\nРежимы %@ · цикл XR %.0f FPS · отправка %.0f FPS\n%@",game?@"Игра":@"Тест",game?engine:recent,live?values[31]:0,display,mbps,live?values[34]:-1,display,goal,result,fresh&&modes.count?[modes componentsJoinedByString:@"/"]:@"—",live?values[32]:0,recent,report];
 NSString *mode=(!fresh||confirmedWarp<0)?@"Нет подтверждения клиента 0.10":confirmedWarp?@"Поворотная репроекция":@"OpenXR";
 report=[report stringByAppendingFormat:@"\n%@ · прогноз +%d мс · заменено %u · ожиданий %d",mode,confirmedLead,atomic_load(&superseded),backpressure];
 update(report);
 }
 if((game&&parked)||!live||(!game&&now<next)){usleep(live?350:1200);continue;}
 if(game){[gate lock];BOOL wait=pending<0;[gate unlock];if(wait){usleep(300);continue;}}
 if(atomic_load(&inflight)>=2){backpressure++;usleep(500);continue;}
 if(next==0||now-next>1./fps){if(next>0)miss++;next=now;}
 if(game)next=now;next+=1./fps;float params[31];memcpy(params,values,120);params[30]=now-firstTime;
 CVPixelBufferRef b=NULL;CVMetalTextureRef y=NULL,uv=NULL;
 @try{
 NSDictionary *limit=@{(id)kCVPixelBufferPoolAllocationThresholdKey:@10};
 CVReturn cr=CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(NULL,pool,(__bridge CFDictionaryRef)limit,&b);
 if(cr==kCVReturnWouldExceedAllocationThreshold){miss++;continue;}
 CHECK(cr);
 CHECK(CVMetalTextureCacheCreateTextureFromImage(NULL,cache,b,NULL,MTLPixelFormatR8Unorm,size*2,size,0,&y));
 CHECK(CVMetalTextureCacheCreateTextureFromImage(NULL,cache,b,NULL,MTLPixelFormatRG8Unorm,size,size/2,1,&uv));
 uint64_t pts=stamp;
 if(game)[gate lock];
 @try{
 if(game&&pending<0)continue;
 id<MTLCommandBuffer> cb=[queue commandBuffer];
 id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
 [enc setComputePipelineState:pipe];[enc setTexture:CVMetalTextureGetTexture(y) atIndex:0];[enc setTexture:CVMetalTextureGetTexture(uv) atIndex:1];
 if(game){
 id<MTLTexture> a=queuedEyes[0],b=queuedEyes[1];
 if(!a||!b){[enc endEncoding];fprintf(stderr,"Missing eye textures\n");continue;}
 pts=ready;
 if(!frame)fprintf(stderr,"USB eyes %lu x %lu format %lu\n",(unsigned long)a.width,(unsigned long)a.height,(unsigned long)a.pixelFormat);
 params[0]=(a.pixelFormat==MTLPixelFormatBGRA8Unorm_sRGB||a.pixelFormat==MTLPixelFormatRGBA8Unorm_sRGB);
 [enc setTexture:a atIndex:2];[enc setTexture:b atIndex:3];}
 [enc setBytes:params length:sizeof(params) atIndex:0];
 [enc dispatchThreads:MTLSizeMake(size*2,size,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];
 [enc endEncoding];[cb commit];[cb waitUntilCompleted];
 if(cb.status!=MTLCommandBufferStatusCompleted)return cb.error.localizedDescription?:@"Metal command failed";
 add(gpus,(cb.GPUEndTime-cb.GPUStartTime)*1000);
 }@finally{if(game){pending=-1;queuedEyes[0]=nil;queuedEyes[1]=nil;[gate unlock];}}
 if(pts<=lastPTS)continue;
 lastPTS=pts;
 mirrorEye(b);
 double sent=CACurrentMediaTime();int idn=frame++;
 BOOL force=values[37]==5 && now-lastForce>.12;
 if(force)lastForce=now;
 CFDictionaryRef options=force?(__bridge CFDictionaryRef)@{(id)kVTEncodeFrameOptionKey_ForceKeyFrame:@YES}:NULL;
 atomic_fetch_add(&inflight,1);
 CHECK(VTCompressionSessionEncodeFrameWithOutputHandler(session,b,CMTimeMake(idn,fps),CMTimeMake(1,fps),options,NULL,^(OSStatus status,VTEncodeInfoFlags flags,CMSampleBufferRef sample){
 @autoreleasepool{
 double ms=(CACurrentMediaTime()-sent)*1000;BOOL key=NO;
 NSData *data=status||!sample?nil:annex(sample,codec,&key);
 if(!data.length){@synchronized(encs){encErrors++;}atomic_fetch_sub(&inflight,1);return;}
 @synchronized(encs){add(encs,ms);}
 dispatch_async(sender,^{@autoreleasepool{
 int failed=0,delivered=0;long long payload=0;
 uint8_t packet[1232];int count=(int)((data.length+1199)/1200);
 put(packet,0,0x474c5601);put(packet,4,sid);put(packet,8,idn);put(packet,16,pts>>32);put(packet,20,pts);put(packet,24,size);put(packet,28,codec|extraFlags|(key?256:0));
 if(count>1700)failed++;
 else for(int j=0;j<count&&!stopped;j++){
 put(packet,12,(j<<16)|count);
 int len=(int)MIN(1200,data.length-j*1200);
 memcpy(packet+32,(uint8_t*)data.bytes+j*1200,len);
 if(send(fd,packet,32+len,0)<0){usleep(150);if(send(fd,packet,32+len,0)<0){failed++;break;}}
 delivered++;payload+=len;
 // Yield between bursts without holding the pose or stats locks.
 if((j&31)==31&&j+1<count)usleep(100);
 }
 @synchronized(encs){
 packets+=delivered;bytes+=payload;sendErrors+=failed;
 if(delivered==count)sentFrames++;
 }
 atomic_fetch_sub(&inflight,1);
 }});
 }
 }));
 }@finally{if(y)CFRelease(y);if(uv)CFRelease(uv);if(b)CFRelease(b);}
 }
 VTCompressionSessionCompleteFrames(session,kCMTimeInvalid);
 return [@"STOP · " stringByAppendingString:report];
 }@finally{if(session){VTCompressionSessionCompleteFrames(session,kCMTimeInvalid);VTCompressionSessionInvalidate(session);dispatch_sync(sender,^{});CFRelease(session);}if(cache)CFRelease(cache);if(pool)CFRelease(pool);}
 }@finally{if(game)parkSession(YES);close(fd);}
}

NSString *runLink(NSString *ip,int size,int fps,int rate,int codec,BOOL game,void (^update)(NSString *)){
 if(atomic_exchange(&linkRunning,true))return @"Предыдущий сеанс ещё закрывается";
 @try{return streamLink(ip,size,fps,rate,codec,game,update);}
 @finally{linkRunning=false;}
}
