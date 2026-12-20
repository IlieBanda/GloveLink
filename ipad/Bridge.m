#import <AVFoundation/AVFoundation.h>
#import "Bridge.h"
#include "klepton.h"
#include "linux/kl_alyx.h"
extern void kl_glibc_set_cxx_images(kl_image*,kl_image*);
static NSMutableSet *busy;
static NSMutableDictionary *images;
static void (^emit)(NSString *);
static int gaps;
static kl_image *loadModule(NSString *name){
 const char *path=name.UTF8String;
 NSString *stem=[name componentsSeparatedByString:@".so"].firstObject;
 kl_image *old=[images[stem] pointerValue];
 if(old)return old;
 if([busy containsObject:stem])return NULL;
 [busy addObject:stem];
 char dependencies[48][128];
 int n=kl_list_needed(path,dependencies,48);
 for(int j=0;j<n;j++)if(!kl_alyx_serves_soname(dependencies[j]))loadModule(@(dependencies[j]));
 emit([@"→ " stringByAppendingString:name]);
 kl_image *im=kl_load_auto(path);
 if(!im){emit([NSString stringWithFormat:@"FAIL %@ · %s",name,kl_error()?:"unknown"]);return NULL;}
 images[stem]=[NSValue valueWithPointer:im];
 kl_register_image(path,im);
 NSString *alias=[stem stringByAppendingString:@".so"];
 if(![name isEqual:alias])kl_register_image(alias.UTF8String,im);
 const kl_stats *s=kl_get_stats(im);
 gaps+=s->imports_missing;
 emit([NSString stringWithFormat:@"%@ · bound %u · missing %u",stem,s->imports_bound,s->imports_missing]);
 if(s->imports_missing){
 unsigned count=0;const char *const *missing=kl_missing_imports(im,&count);
 for(unsigned j=0;j<MIN(count,8);j++)emit([NSString stringWithFormat:@"  %s",missing[j]]);
 }
 return im;
}
static BOOL claimed;
BOOL claimEngine(void){@synchronized(NSBundle.mainBundle){if(claimed)return NO;claimed=YES;return YES;}}
void testAlyx(void (^report)(NSString *)){
 if(!claimEngine()){report(@"Перезапусти приложение перед повторным тестом");return;}
 emit=[report copy];busy=[NSMutableSet new];images=[NSMutableDictionary new];
 NSString *dir=NSBundle.mainBundle.privateFrameworksPath;
 setenv("KL_DYLIB_DIR",dir.fileSystemRepresentation,1);setenv("KL_DYLIB_ONLY","1",1);
 kl_alyx_install_hooks();
 kl_image *gcc=loadModule(@"libgcc_s.so.1");
 kl_image *cxx=loadModule(@"libstdc++.so.6");
 kl_glibc_set_cxx_images(cxx,gcc);
 kl_image *tier=loadModule(@"libtier0.so");
 int ok=0;
 if(tier){
 void *sym=kl_sym(tier,"Plat_Is64BitOS");
 const uint32_t expect[]={0x52800020,0xd65f03c0};
 if(sym&&!memcmp(sym,expect,sizeof expect)){emit(@"Вызов Plat_Is64BitOS");ok=((int(*)(void))sym)();}
 }
 emit(ok==1?@"PASS · libtier0 · Plat_Is64BitOS() = 1":@"FAIL · Plat_Is64BitOS");
 int found=0;
 for(NSString *name in @[@"libengine2.so",@"librendersystemvulkan.so",@"libclient.so",@"libserver.so",@"hlvr"]){
 kl_image *img=loadModule(name);
 const char *symbol=[name isEqual:@"hlvr"]?"main":"CreateInterface";
 BOOL exists=img&&kl_sym(img,symbol);
 if(exists)found++;
 emit([NSString stringWithFormat:@"%@ · %s · %@",name,symbol,exists?@"найден":@"нет"]);
 }
 emit([NSString stringWithFormat:@"Итог · %lu модулей · %d/5 символов · %d незакрытых импортов",(unsigned long)images.count,found,gaps]);
 emit=nil;
}
#include "kl_fault.h"
#include "kl_x18.h"
#include "linux/kl_alyx_app.h"
#include <os/proc.h>
__attribute__((constructor)) static void reserveSlot(void){kl_x18_init();}
void bootEngine(int w,int hz){
 NSString *res=NSBundle.mainBundle.bundlePath,*fw=NSBundle.mainBundle.privateFrameworksPath;
 NSString *docs=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
 NSString *game=[docs stringByAppendingPathComponent:@"alyx/assets"];
 if(!freopen([docs stringByAppendingPathComponent:@"alyx-start.log"].fileSystemRepresentation,"w",stderr))return;
 setvbuf(stderr,NULL,_IONBF,0);
 fprintf(stderr,"GloveLink 0.4 Quest connected %d @ %d\n",w,hz);
 if(kl_x18_init()!=0)fprintf(stderr,"x18 slot unavailable\n");
 kl_fault_set_crash_path([docs stringByAppendingPathComponent:@"alyx-crash.log"].fileSystemRepresentation);
 kl_thread_init();kl_fault_install();
 setenv("KL_TARGET","alyx",1);
 setenv("KL_MVK_DIR",fw.fileSystemRepresentation,1);
 setenv("KL_DYLIB_DIR",fw.fileSystemRepresentation,1);
 setenv("KL_DYLIB_ONLY","1",1);setenv("KL_LUA_NOJIT","1",1);
 setenv("SDL_VIDEO_DRIVER","offscreen",1);
 setenv("SDL_AUDIO_DRIVER","coreaudio",1);
 AVAudioSession *audio=AVAudioSession.sharedInstance; NSError *audioError=nil;
 if(![audio setCategory:AVAudioSessionCategoryPlayback error:&audioError] || ![audio setActive:YES error:&audioError])fprintf(stderr,"Audio session error %s\n",audioError.localizedDescription.UTF8String);
 else fprintf(stderr,"Audio output %s\n",audio.currentRoute.outputs.firstObject.portType.UTF8String?:"unknown");
 setenv("KL_SDL2_DYLIB",[fw stringByAppendingPathComponent:@"SDL2.framework/SDL2"].fileSystemRepresentation,1);
 setenv("KL_ALYX_GAME",game.fileSystemRepresentation,1);
 char env[4096],files[4096];
 kl_alyx_app_test_marker_required(1);
 kl_alyx_app_files(res.fileSystemRepresentation,docs.fileSystemRepresentation,env,sizeof env,files,sizeof files);
 fprintf(stderr,"%s\n",files);
 setenv("KLVR_EYE_SIZE",[NSString stringWithFormat:@"%d,%d",w,w].UTF8String,1);
 setenv("KL_GUEST_PACE_HZ",@(hz).stringValue.UTF8String,1);
 setenv("KL_VK_FOZ_REPLAY",[res stringByAppendingPathComponent:@"alyx.foz"].fileSystemRepresentation,1);
 size_t mb=os_proc_available_memory()>>20;
 fprintf(stderr,"Available %zu MiB\n",mb);
 if(mb && mb<6144){
 setenv("KL_ALYX_PROFILE_ARGS","+vr_fidelity_level_auto 0 +vr_fidelity_level 0 +r_texture_stream_max_resolution 512 +r_texture_pool_size 256",1);
 setenv("KL_VK_HEAP_MB","1536",1);}
 setenv("KLVR_TRACE_FRAMES","1",1);setenv("KL_CP_DEPTH","0",1);
 static char *args[64]={"-vr","-console","-condebug","-vulkan_disable_ext_dynamic_state_3"};
 int n=4;static char line[2048];char *save=NULL;
 snprintf(line,sizeof line,"%s %s",getenv("KL_ALYX_PROFILE_ARGS")?:"",getenv("KL_ALYX_ARGS")?:"");
 for(char *t=strtok_r(line," ",&save);t&&n<63;t=strtok_r(NULL," ",&save))args[n++]=t;
 if([NSUserDefaults.standardUserDefaults boolForKey:@"introMap"]&&n<=61){
 args[n++]="+map";args[n++]="a1_intro_world";fprintf(stderr,"Requested a1_intro_world\n");}
 fprintf(stderr,"Entering kl_alyx_run\n");
 int rc=kl_alyx_run(game.fileSystemRepresentation,[res stringByAppendingPathComponent:@"sysroot"].fileSystemRepresentation,n,args);
 fprintf(stderr,"hlvr returned %d\n",rc);
}

// SDL2 playback IDs are local to the bundled compatibility library.
// Restore only devices that were playing when we parked the VR loop.
#include <dlfcn.h>
void parkAlyxAudio(BOOL mute){
 static unsigned paused;
 static void *handle;
 if(!mute&&!paused)return;
 if(!handle){
 NSString *path=[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"SDL2.framework/SDL2"];
 handle=dlopen(path.fileSystemRepresentation,RTLD_NOLOAD|RTLD_NOW);
 if(!handle)return;
 }
 int (*status)(unsigned)=dlsym(handle,"SDL_GetAudioDeviceStatus");
 void (*pauseDevice)(unsigned,int)=dlsym(handle,"SDL_PauseAudioDevice");
 if(!status||!pauseDevice)return;
 for(unsigned i=1;i<32;i++){
 unsigned bit=1u<<i;
 if(mute&&status(i)==1){pauseDevice(i,1);paused|=bit;}
 if(!mute&&(paused&bit)&&status(i)==2)pauseDevice(i,0);
 }
 if(!mute)paused=0;
}
