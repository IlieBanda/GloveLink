#include "klvr_platform.h"
#include "kl_vulkan.h"
extern void *kl_glfb_eye_mtl_texture(int,int,int*);
extern BOOL claimEngine(void);
extern void bootEngine(int,int);
static NSCondition *gate;
static atomic_int hz;
static int width,pending=-1;
static atomic_bool pausedLink,started,ended,linkRunning;
static BOOL parked;
extern void parkAlyxAudio(BOOL);
BOOL hasAlyxSession(void){return started&&!ended;}
void pauseLink(BOOL pause){pausedLink=pause;}
static uint64_t latest,latched,ready;
static float pose[58],input[58];

static double received;
double klvr_plat_now(void){return CACurrentMediaTime();}
double klvr_plat_wait_frame(void){
 static double deadline;
 double dt=deadline-CACurrentMediaTime();
 if(dt>0)usleep((unsigned)(dt*1e6));
 [gate lock];
 while(parked)[gate wait];
 deadline=CACurrentMediaTime()+1./hz;
 memcpy(pose,input,sizeof pose);latched=latest;[gate unlock];
 return deadline;
}
void klvr_plat_display(klvr_display *o){
 *o=(klvr_display){.eye_w=width,.eye_h=width,.refresh_hz=hz};
 [gate lock];
 float d=0;for(int i=0;i<3;i++)d+=powf(pose[i]-pose[i+11],2);
 float half=fminf(.04,fmaxf(.025,sqrtf(d)*.5));
 for(int e=0;e<2;e++){
 o->eye_in_head[e].p[0]=e?half:-half;o->eye_in_head[e].q[3]=1;
 for(int i=0;i<4;i++)o->tan[e][i]=fabsf(pose[e*11+7+i]);}
 [gate unlock];
}
void klvr_plat_head(double t,klvr_tracked *o){
 [gate lock];*o=(klvr_tracked){.valid=CACurrentMediaTime()-received<.5};
 for(int i=0;i<3;i++)o->pose.p[i]=(pose[i]+pose[i+11])*.5;
 o->pose.p[1]+=1.6;memcpy(o->pose.q,pose+3,16);[gate unlock];
}
void klvr_plat_hand(int h,double t,klvr_tracked *o){
 [gate lock];float *p=pose+22+4*(h&1);
 *o=(klvr_tracked){.valid=p[3]>.5&&CACurrentMediaTime()-received<.5};
 memcpy(o->pose.p,p,12);o->pose.p[1]+=1.6;float *q=pose+40+9*(h&1);
 float norm=0;for(int i=0;i<4;i++)norm+=q[i]*q[i];
 if(norm>.8&&norm<1.2)memcpy(o->pose.q,q,16);else o->pose.q[3]=1;
 [gate unlock];
}
void klvr_plat_controller(int h,klvr_controller *o){*o=(klvr_controller){0};
 [gate lock];float *v=pose+40+9*(h&1);
 if(CACurrentMediaTime()-received<.5 && pose[25+4*(h&1)]>.5){
 o->connected=1;o->buttons=((unsigned)fabsf(v[8]))&15;
 o->trigger=fminf(1,fmaxf(0,v[4]));o->grip=fminf(1,fmaxf(0,v[5]));
 if(o->trigger>=.95)o->buttons|=KLVR_BTN_TRIGGER;
 if(o->grip>=.95)o->buttons|=KLVR_BTN_GRIP;
 o->touches=o->buttons;
 for(int i=0;i<2;i++)o->stick[i]=fminf(1,fmaxf(-1,v[6+i]));
 }
 [gate unlock];}
void klvr_plat_haptic(int h,float a,float f,float s){}
int klvr_plat_presents(void){return 1;}
float klvr_plat_gpu_ms(uint32_t n,float *c){if(c)*c=0;return 0;}
float klvr_plat_gpu_report_scale(void){return 1;}
void klvr_plat_frame_closed(void){}
int klvr_plat_mem_free_mb(void){return (int)(os_proc_available_memory()>>20);}
static int g_next_stage;
int klvr_plat_stage_count(void){return 3;}
static atomic_uint gameFrames, superseded;
static id<MTLTexture> eyeTexture(int e,int stage);
static id<MTLTexture> queuedEyes[2];
static void discardPending(void){
 if(pending>=0)atomic_fetch_add(&superseded,1);
 pending=-1;queuedEyes[0]=nil;queuedEyes[1]=nil;
}
// Only the link worker changes this state. No SDL calls under the frame lock.
static void parkSession(BOOL park){
 if(!hasAlyxSession()||parked==park)return;
 [gate lock];
 parked=park;
 discardPending();
 if(park)received=0;
 else [gate broadcast];
 [gate unlock];
 parkAlyxAudio(park);
}
void klvr_plat_end_stage(int stage,const klvr_pose *head,const float tan[2][4]){
 atomic_fetch_add(&gameFrames,1);
 kl_vulkan_frame_done(stage);
 @autoreleasepool{
 // The producer publishes one complete stereo pair. Never queue older stages.
 id<MTLTexture> left=eyeTexture(0,stage),right=eyeTexture(1,stage);
 [gate lock];
 if(!parked&&left&&right){
 discardPending();queuedEyes[0]=left;queuedEyes[1]=right;
 pending=stage;ready=latched;
 }
 [gate unlock];}
}
static id<MTLTexture> eyeTexture(int e,int stage){
 int slice=0;
 id<MTLTexture> t=(__bridge id<MTLTexture>)kl_glfb_eye_mtl_texture(e,stage,&slice);
 if(t.textureType==MTLTextureType2DArray)return [t newTextureViewWithPixelFormat:t.pixelFormat textureType:MTLTextureType2D levels:NSMakeRange(0,1) slices:NSMakeRange(slice,1)];
 return t;
}
// used from two threads at once. KL_VK_FRAME_SYNC is read on every call.
void klvr_plat_async_frames(void) {
    setenv("KL_VK_FRAME_SYNC", "0", 1);
    fprintf(stderr, "  [openvr] KL_VK_FRAME_SYNC=0: frames complete when the shim's copies do\n");
}
int klvr_plat_begin_stage(void) {
    int s = g_next_stage;
    g_next_stage = (g_next_stage + 1) % klvr_plat_stage_count();
    // A stage may only be reused after the consumer's GPU read has finished.
    [gate lock];if(pending==s)discardPending();[gate unlock];
    return s;
}

uint64_t klvr_plat_eye_image(int stage, int eye, uint32_t w, uint32_t h, int srgb) {
    // The OVRPlugin path's eye images: runtime-owned VkImages on the game's
    // own (interposed) device, published into the eye table every
    // compositor samples.
    return kl_vulkan_eye_image(stage, eye, w, h, srgb);
}

uint64_t klvr_plat_eye_depth_half(int eye, uint32_t w, uint32_t h) { return kl_vulkan_eye_depth_half(eye, w, h); }
uint64_t klvr_plat_eye_depth_image(int stage, int eye, uint32_t w, uint32_t h) {
    return kl_vulkan_eye_depth_image(stage, eye, w, h);
}
uint64_t klvr_plat_eye_depth_staging(int stage, int eye, uint64_t bytes, void **mapped) {
    return kl_vulkan_eye_depth_staging(stage, eye, bytes, mapped);
}
void klvr_plat_eye_depth_map(int stage, int eye, float m22, float m23, uint32_t w, uint32_t h, uint32_t pitch) {
    kl_vulkan_set_eye_depth_map(stage, eye, m22, m23, w, h, pitch);
}

void *klvr_plat_vk_proc(const char *name) { return kl_vulkan_lookup(name); }

void klvr_plat_log(const char *line) { fprintf(stderr, "  %s\n", line); }
extern BOOL claimEngine(void);
#include <stdbool.h>
extern uint32_t VR_InitInternal2(int *, int, const char *);
extern uint32_t VR_InitInternal(int *, int);
extern void VR_ShutdownInternal(void);
extern bool VR_IsHmdPresent(void);
extern bool VR_IsRuntimeInstalled(void);
extern const char *VR_RuntimePath(void);
extern bool VR_GetRuntimePath(char *, uint32_t, uint32_t *);
extern const char *VR_GetVRInitErrorAsSymbol(int);
extern const char *VR_GetVRInitErrorAsEnglishDescription(int);
extern void *VR_GetGenericInterface(const char *, int *);
extern bool VR_IsInterfaceVersionValid(const char *);
extern uint32_t VR_GetInitToken(void);
extern void *VRControlPanel(void);

int klvr_klepton_claims(const char *soname) {
    const char *base = strrchr(soname, '/');
    base = base ? base + 1 : soname;
    return strncmp(base, "libopenvr_api.so", 16) == 0;
}

void *klvr_klepton_lookup(const char *name) {
    static const struct { const char *n; void *f; } k[] = {
        { "VR_InitInternal2", (void *)VR_InitInternal2 },
        { "VR_InitInternal", (void *)VR_InitInternal },
        { "VR_ShutdownInternal", (void *)VR_ShutdownInternal },
        { "VR_IsHmdPresent", (void *)VR_IsHmdPresent },
        { "VR_IsRuntimeInstalled", (void *)VR_IsRuntimeInstalled },
        { "VR_RuntimePath", (void *)VR_RuntimePath },
        { "VR_GetRuntimePath", (void *)VR_GetRuntimePath },
        { "VR_GetVRInitErrorAsSymbol", (void *)VR_GetVRInitErrorAsSymbol },
        { "VR_GetVRInitErrorAsEnglishDescription", (void *)VR_GetVRInitErrorAsEnglishDescription },
        { "VR_GetGenericInterface", (void *)VR_GetGenericInterface },
        { "VR_IsInterfaceVersionValid", (void *)VR_IsInterfaceVersionValid },
        { "VR_GetInitToken", (void *)VR_GetInitToken },
        { "VRControlPanel", (void *)VRControlPanel },   // SteamVR-private, not VR_-prefixed
    };
    for (size_t i = 0; i < sizeof k / sizeof k[0]; i++)
        if (strcmp(k[i].n, name) == 0) return k[i].f;
    return NULL;
}
