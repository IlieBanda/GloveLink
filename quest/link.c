#include <stdio.h>
#include <jni.h>
#include <android/log.h>
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#define XR_USE_PLATFORM_ANDROID
#define XR_USE_GRAPHICS_API_OPENGL_ES
#include <openxr/openxr.h>
#include <openxr/openxr_platform.h>
#include <math.h>
#include <unistd.h>
#include <string.h>
#include <stdlib.h>
#include "Rate.h"
#include "Warp.h"
#define LOG(...) __android_log_print(ANDROID_LOG_ERROR,"GLINK",__VA_ARGS__)
#define XR(x) do{XrResult res=(x);if(XR_FAILED(res)){LOG("%s: %d",#x,res);return;}}while(0)
static GLuint shader(GLenum type,const char *s){
 GLuint id=glCreateShader(type);glShaderSource(id,1,&s,NULL);glCompileShader(id);
 GLint ok;glGetShaderiv(id,GL_COMPILE_STATUS,&ok);if(!ok){char msg[1024];glGetShaderInfoLog(id,1024,NULL,msg);LOG("%s",msg);}return id;
}
static void setup(GLenum target,GLuint id){
 glBindTexture(target,id);glTexParameteri(target,GL_TEXTURE_MIN_FILTER,GL_LINEAR);glTexParameteri(target,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
 glTexParameteri(target,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);glTexParameteri(target,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
}
static void run(JNIEnv *e,jobject self,XrInstance *owner){
 JavaVM *vm;(*e)->GetJavaVM(e,&vm);
 jclass cls=(*e)->GetObjectClass(e,self);
 jmethodID init=(*e)->GetMethodID(e,cls,"init","(I)V"),tick=(*e)->GetMethodID(e,cls,"tick","([FI)[F"),quit=(*e)->GetMethodID(e,cls,"quitting","()Z");
 PFN_xrInitializeLoaderKHR loader=NULL;
 XR(xrGetInstanceProcAddr(XR_NULL_HANDLE,"xrInitializeLoaderKHR",(PFN_xrVoidFunction*)&loader));
 XrLoaderInitInfoAndroidKHR li={XR_TYPE_LOADER_INIT_INFO_ANDROID_KHR,NULL,vm,self};
 XR(loader((XrLoaderInitInfoBaseHeaderKHR*)&li));
 int hasHz=0;uint32_t extCount=0;
 if(XR_SUCCEEDED(xrEnumerateInstanceExtensionProperties(NULL,0,&extCount,NULL))&&extCount&&extCount<4096){
 XrExtensionProperties *props=calloc(extCount,sizeof(*props));
 if(props){for(uint32_t i=0;i<extCount;i++)props[i].type=XR_TYPE_EXTENSION_PROPERTIES;
 if(XR_SUCCEEDED(xrEnumerateInstanceExtensionProperties(NULL,extCount,&extCount,props)))
 for(uint32_t i=0;i<extCount;i++)if(!strcmp(props[i].extensionName,XR_FB_DISPLAY_REFRESH_RATE_EXTENSION_NAME))hasHz=1;
 free(props);}}
 const char *extensions[]={"XR_KHR_android_create_instance","XR_KHR_opengl_es_enable",XR_FB_DISPLAY_REFRESH_RATE_EXTENSION_NAME};
 XrInstanceCreateInfoAndroidKHR android={XR_TYPE_INSTANCE_CREATE_INFO_ANDROID_KHR,NULL,vm,self};
 XrInstanceCreateInfo ci={XR_TYPE_INSTANCE_CREATE_INFO,&android};
 strcpy(ci.applicationInfo.applicationName,"GloveLink");ci.applicationInfo.apiVersion=XR_MAKE_VERSION(1,0,34);
 ci.enabledExtensionCount=2+hasHz;ci.enabledExtensionNames=extensions;
 XrInstance inst;XR(xrCreateInstance(&ci,&inst));*owner=inst;
 XrSystemGetInfo sg={XR_TYPE_SYSTEM_GET_INFO,NULL,XR_FORM_FACTOR_HEAD_MOUNTED_DISPLAY};
 XrSystemId sys;XR(xrGetSystem(inst,&sg,&sys));
 PFN_xrGetOpenGLESGraphicsRequirementsKHR req;
 XR(xrGetInstanceProcAddr(inst,"xrGetOpenGLESGraphicsRequirementsKHR",(PFN_xrVoidFunction*)&req));
 XrGraphicsRequirementsOpenGLESKHR gr={XR_TYPE_GRAPHICS_REQUIREMENTS_OPENGL_ES_KHR};
 XR(req(inst,sys,&gr));
 EGLDisplay disp=eglGetDisplay(EGL_DEFAULT_DISPLAY);eglInitialize(disp,NULL,NULL);
 EGLint attr[]={EGL_RENDERABLE_TYPE,EGL_OPENGL_ES3_BIT,EGL_SURFACE_TYPE,EGL_PBUFFER_BIT,EGL_RED_SIZE,8,EGL_GREEN_SIZE,8,EGL_BLUE_SIZE,8,EGL_ALPHA_SIZE,8,EGL_NONE};
 EGLConfig cfg;EGLint count;
 if(!eglChooseConfig(disp,attr,&cfg,1,&count)||!count)return;
 EGLContext ctx=eglCreateContext(disp,cfg,EGL_NO_CONTEXT,(EGLint[]){EGL_CONTEXT_CLIENT_VERSION,3,EGL_NONE});
 EGLSurface surf=eglCreatePbufferSurface(disp,cfg,(EGLint[]){EGL_WIDTH,16,EGL_HEIGHT,16,EGL_NONE});
 if(!eglMakeCurrent(disp,surf,surf,ctx))return;
 XrGraphicsBindingOpenGLESAndroidKHR bind={XR_TYPE_GRAPHICS_BINDING_OPENGL_ES_ANDROID_KHR,NULL,disp,cfg,ctx};
 XrSessionCreateInfo sc={XR_TYPE_SESSION_CREATE_INFO,&bind,0,sys};
 XrSession session;XR(xrCreateSession(inst,&sc,&session));
 XrReferenceSpaceCreateInfo rc={XR_TYPE_REFERENCE_SPACE_CREATE_INFO,NULL,XR_REFERENCE_SPACE_TYPE_LOCAL,{{0,0,0,1},{0,0,0}}};
 XrSpace local;XR(xrCreateReferenceSpace(session,&rc,&local));
 XrActionSetCreateInfo ai={XR_TYPE_ACTION_SET_CREATE_INFO};strcpy(ai.actionSetName,"hands");strcpy(ai.localizedActionSetName,"Hands");
 XrActionSet set;XR(xrCreateActionSet(inst,&ai,&set));
 XrPath hands[2],paths[2],profile;
 XR(xrStringToPath(inst,"/user/hand/left",hands));XR(xrStringToPath(inst,"/user/hand/right",hands+1));
 XR(xrStringToPath(inst,"/user/hand/left/input/grip/pose",paths));XR(xrStringToPath(inst,"/user/hand/right/input/grip/pose",paths+1));
 XR(xrStringToPath(inst,"/interaction_profiles/oculus/touch_controller",&profile));
 XrActionCreateInfo ac={XR_TYPE_ACTION_CREATE_INFO};strcpy(ac.actionName,"grip");strcpy(ac.localizedActionName,"Grip");ac.actionType=XR_ACTION_TYPE_POSE_INPUT;ac.countSubactionPaths=2;ac.subactionPaths=hands;
 XrAction grip;XR(xrCreateAction(set,&ac,&grip));
 XrAction controls[7];
 const char *names[]={"trigger","squeeze","stick","lower","upper","click","menu"};
 const char *pathsIn[]={"trigger/value","squeeze/value","thumbstick","x/click","y/click","thumbstick/click","menu/click"};
 XrActionSuggestedBinding binds[15]={{grip,paths[0]},{grip,paths[1]}};
 int bindingCount=2;
 for(int k=0;k<7;k++){
 strcpy(ac.actionName,names[k]);strcpy(ac.localizedActionName,names[k]);
 ac.actionType=k<2?XR_ACTION_TYPE_FLOAT_INPUT:k==2?XR_ACTION_TYPE_VECTOR2F_INPUT:XR_ACTION_TYPE_BOOLEAN_INPUT;
 ac.countSubactionPaths=k==6?1:2;
 XR(xrCreateAction(set,&ac,&controls[k]));
 for(int j=0;j<ac.countSubactionPaths;j++){
 char path[128];const char *component=j&&k==3?"a/click":j&&k==4?"b/click":pathsIn[k];
 snprintf(path,sizeof path,"/user/hand/%s/input/%s",j?"right":"left",component);
 XrPath id;XR(xrStringToPath(inst,path,&id));binds[bindingCount++]=(XrActionSuggestedBinding){controls[k],id};
 }}
 XrInteractionProfileSuggestedBinding sb={XR_TYPE_INTERACTION_PROFILE_SUGGESTED_BINDING,NULL,profile,bindingCount,binds};
 XR(xrSuggestInteractionProfileBindings(inst,&sb));
 XrSessionActionSetsAttachInfo aa={XR_TYPE_SESSION_ACTION_SETS_ATTACH_INFO,NULL,1,&set};XR(xrAttachSessionActionSets(session,&aa));
 XrSpace hand[2];for(int j=0;j<2;j++){
 XrActionSpaceCreateInfo as={XR_TYPE_ACTION_SPACE_CREATE_INFO,NULL,grip,hands[j],{{0,0,0,1},{0,0,0}}};XR(xrCreateActionSpace(session,&as,&hand[j]));}
 XrSwapchain chain[2];XrSwapchainImageOpenGLESKHR *images[2];
 int dim=1600;uint32_t nf=0;XR(xrEnumerateSwapchainFormats(session,0,&nf,NULL));if(!nf||nf>65536)return;int64_t *formats=calloc(nf,sizeof(int64_t));if(!formats)return;XrResult result=xrEnumerateSwapchainFormats(session,nf,&nf,formats);if(XR_FAILED(result)){free(formats);return;} __android_log_print(ANDROID_LOG_INFO,"GLINK","formats %u",nf);
 int64_t format=GL_RGBA8;for(int j=0;j<nf;j++)if(formats[j]==GL_SRGB8_ALPHA8)format=GL_SRGB8_ALPHA8;free(formats);
 for(int j=0;j<2;j++){
 XrSwapchainCreateInfo si={XR_TYPE_SWAPCHAIN_CREATE_INFO,NULL,0,XR_SWAPCHAIN_USAGE_COLOR_ATTACHMENT_BIT,format,1,dim,dim,1,1,1};
 XR(xrCreateSwapchain(session,&si,&chain[j]));
 uint32_t n=0;XR(xrEnumerateSwapchainImages(chain[j],0,&n,NULL));images[j]=calloc(n,sizeof(**images));
 for(int k=0;k<n;k++)images[j][k].type=XR_TYPE_SWAPCHAIN_IMAGE_OPENGL_ES_KHR;
 XR(xrEnumerateSwapchainImages(chain[j],n,&n,(XrSwapchainImageBaseHeader*)images[j]));
 }
 GLuint prog=glCreateProgram();
 glAttachShader(prog,shader(GL_VERTEX_SHADER,"#version 300 es\nout vec2 uv;void main(){uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(uv*2.-1.,0.,1.);}"));
 glAttachShader(prog,shader(GL_FRAGMENT_SHADER,
  "#version 300 es\n"
  "#extension GL_OES_EGL_image_external_essl3 : require\n"
  "precision highp float;\n"
  "in vec2 uv;\n"
  "out vec4 col;\n"
  "uniform samplerExternalOES movie;\n"
  "uniform sampler2D info;\n"
  "uniform mat4 trans;\n"
  "uniform float eye,live;\n"
  "uniform vec4 fov,oldFov,deltaQ;\n"
  "void main(){\n"
  " vec2 v=vec2(mix(fov.x,fov.y,uv.x),mix(fov.w,fov.z,uv.y));\n"
  " vec2 h=vec2((v.x+(eye-.5)*.032)/1.07+.5,.5-(v.y+(live>.5?.47:0.))/.184);\n"
  " if((live<.5||live>2.5)&&all(greaterThan(h,vec2(0)))&&all(lessThan(h,vec2(1)))){\n"
  "  col=texture(info,h);return;\n"
  " }\n"
  " if(live<.5){col=vec4(.022,.045,.072,1.);return;}\n"
  " vec3 ray=vec3(v,-1.);\n"
  " vec3 t=2.*cross(deltaQ.xyz,ray);\n"
  " ray+=deltaQ.w*t+cross(deltaQ.xyz,t);\n"
  " vec2 p=(ray.xy/max(-ray.z,.001)-oldFov.xw)/(oldFov.yz-oldFov.xw);\n"
  " vec2 d=min(p,1.-p);\n"
  " float fade=smoothstep(-.018,0.,min(d.x,d.y))*step(.001,-ray.z);\n"
  " p=clamp(p,vec2(.0008),vec2(.9992));\n"
  " vec3 c=texture(movie,(trans*vec4((p.x+eye)*.5,p.y,0.,1.)).xy).rgb;\n"
  " if(live==2.||live==4.)c=mix(c/12.92,pow(max((c+.055)/1.055,vec3(0.)),vec3(2.4)),step(vec3(.04045),c));\n"
  " col=vec4(c*fade,1.);\n"
  "}\n"
 ));
 glLinkProgram(prog);GLint ok;glGetProgramiv(prog,GL_LINK_STATUS,&ok);if(!ok){LOG("shader link error");return;}
 glUseProgram(prog);glUniform1i(glGetUniformLocation(prog,"movie"),0);glUniform1i(glGetUniformLocation(prog,"info"),1);
 GLuint tex[2],fb;glGenTextures(2,tex);setup(GL_TEXTURE_EXTERNAL_OES,tex[0]);setup(GL_TEXTURE_2D,tex[1]);glGenFramebuffers(1,&fb);
 (*e)->CallVoidMethod(e,self,init,(jint)tex[0]);if((*e)->ExceptionCheck(e))return;
 PFN_xrEnumerateDisplayRefreshRatesFB listHz=NULL;
 PFN_xrGetDisplayRefreshRateFB readHz=NULL;
 PFN_xrRequestDisplayRefreshRateFB requestHz=NULL;
 if(hasHz){
 xrGetInstanceProcAddr(inst,"xrEnumerateDisplayRefreshRatesFB",(PFN_xrVoidFunction*)&listHz);
 xrGetInstanceProcAddr(inst,"xrGetDisplayRefreshRateFB",(PFN_xrVoidFunction*)&readHz);
 xrGetInstanceProcAddr(inst,"xrRequestDisplayRefreshRateFB",(PFN_xrVoidFunction*)&requestHz);
 }
 int requested=-1,streamFPS=0,focused=0,dirty=1,mask=0,selected=0,hzStatus=0;
 float actualHz=0,available[4]={0};XrTime nextCheck=0;
 int active=0,exit=0,leadMs=0;
 while(!exit&&!(*e)->CallBooleanMethod(e,self,quit)){
 XrEventDataBuffer ev={XR_TYPE_EVENT_DATA_BUFFER};
 while(xrPollEvent(inst,&ev)==XR_SUCCESS){
 if(ev.type==XR_TYPE_EVENT_DATA_SESSION_STATE_CHANGED){
 XrSessionState st=((XrEventDataSessionStateChanged*)&ev)->state;
 focused=st==XR_SESSION_STATE_FOCUSED;
 if(focused)dirty=1;
 if(st==XR_SESSION_STATE_READY){XrSessionBeginInfo bi={XR_TYPE_SESSION_BEGIN_INFO,NULL,XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO};XR(xrBeginSession(session,&bi));active=1;}
 if(st==XR_SESSION_STATE_STOPPING){xrEndSession(session);active=0;}
 if(st==XR_SESSION_STATE_EXITING||st==XR_SESSION_STATE_LOSS_PENDING)exit=1;
 }ev.type=XR_TYPE_EVENT_DATA_BUFFER;ev.next=NULL;
 }
 if(!active||exit){usleep(12000);continue;}
 XrFrameState fs={XR_TYPE_FRAME_STATE};XrFrameWaitInfo wi={XR_TYPE_FRAME_WAIT_INFO};XR(xrWaitFrame(session,&wi,&fs));
 XrFrameBeginInfo bi={XR_TYPE_FRAME_BEGIN_INFO};XR(xrBeginFrame(session,&bi));
 XrFrameEndInfo end={XR_TYPE_FRAME_END_INFO,NULL,fs.predictedDisplayTime,XR_ENVIRONMENT_BLEND_MODE_OPAQUE};
 XrViewLocateInfo vl={XR_TYPE_VIEW_LOCATE_INFO,NULL,XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO,fs.predictedDisplayTime,local};
 XrViewState vs={XR_TYPE_VIEW_STATE};XrView views[2]={{XR_TYPE_VIEW},{XR_TYPE_VIEW}};uint32_t nv;
 XR(xrLocateViews(session,&vl,&vs,2,&nv,views));
 if(!fs.shouldRender||nv!=2||!(vs.viewStateFlags&XR_VIEW_STATE_ORIENTATION_VALID_BIT)){xrEndFrame(session,&end);continue;}
 // Keep the display-time pose separate from the prediction sent to the game.
 XrView ahead[2]={{XR_TYPE_VIEW},{XR_TYPE_VIEW}};
 XrView *tracking=views;
 XrTime sampleTime=fs.predictedDisplayTime;
 if(leadMs>0){
 XrViewLocateInfo future=vl;future.displayTime+=(XrTime)leadMs*1000000LL;
 XrViewState validity={XR_TYPE_VIEW_STATE};uint32_t count=0;
 if(XR_SUCCEEDED(xrLocateViews(session,&future,&validity,2,&count,ahead))&&count==2&&
 (validity.viewStateFlags&XR_VIEW_STATE_ORIENTATION_VALID_BIT)&&(validity.viewStateFlags&XR_VIEW_STATE_POSITION_VALID_BIT)){
 tracking=ahead;sampleTime=future.displayTime;
 }
 }
 float p[52]={0};
 if(focused&&dirty){
 dirty=0;mask=0;selected=0;hzStatus=-1;nextCheck=0;
 uint32_t n=0;float rates[32];
 if(listHz&&readHz&&requestHz&&XR_SUCCEEDED(listHz(session,0,&n,NULL))&&n>0&&n<=32&&XR_SUCCEEDED(listHz(session,32,&n,rates))){
 int modes[]={72,80,90,120};
 for(int k=0;k<4;k++)for(uint32_t i=0;i<n;i++)if(fabsf(rates[i]-modes[k])<.25f){mask|=1<<k;available[k]=rates[i];}
 if(requested>=0&&streamFPS>0){
 selected=pickHz(requested,streamFPS,mask);hzStatus=-2;
 for(int k=0;k<4;k++)if(selected==modes[k]){
 XrResult rc=requestHz(session,available[k]);hzStatus=XR_SUCCEEDED(rc)?1:-3;
 __android_log_print(ANDROID_LOG_INFO,"GLINK","Hz mask=%d requested=%d result=%d",mask,selected,rc);
 }
 }else hzStatus=0;
 }}
 if(readHz&&fs.predictedDisplayTime>=nextCheck){
 nextCheck=fs.predictedDisplayTime+500000000LL;
 if(XR_FAILED(readHz(session,&actualHz)))actualHz=0;
 }
 p[48]=actualHz;p[49]=mask;p[50]=selected;p[51]=hzStatus;

 XrActiveActionSet enabled={set,XR_NULL_PATH};XrActionsSyncInfo sync={XR_TYPE_ACTIONS_SYNC_INFO,NULL,1,&enabled};xrSyncActions(session,&sync);
 for(int j=0;j<2;j++){
 float *v=p+j*11;memcpy(v,&tracking[j].pose.position,12);memcpy(v+3,&tracking[j].pose.orientation,16);
 XrFovf f=tracking[j].fov;v[7]=tanf(f.angleLeft);v[8]=tanf(f.angleRight);v[9]=tanf(f.angleUp);v[10]=tanf(f.angleDown);
 XrSpaceLocation loc={XR_TYPE_SPACE_LOCATION};
 float *u=p+30+9*j;
 if(XR_SUCCEEDED(xrLocateSpace(hand[j],local,sampleTime,&loc))&&(loc.locationFlags&3)==3){
 memcpy(p+22+j*4,&loc.pose.position,12);p[25+j*4]=1;memcpy(u,&loc.pose.orientation,16);}
 for(int k=0;k<(j?6:7);k++){
 XrActionStateGetInfo get={XR_TYPE_ACTION_STATE_GET_INFO,NULL,controls[k],hands[j]};
 if(k<2){XrActionStateFloat f={XR_TYPE_ACTION_STATE_FLOAT};if(XR_SUCCEEDED(xrGetActionStateFloat(session,&get,&f))&&f.isActive)u[4+k]=f.currentState;}
 else if(k==2){XrActionStateVector2f v={XR_TYPE_ACTION_STATE_VECTOR2F};if(XR_SUCCEEDED(xrGetActionStateVector2f(session,&get,&v))&&v.isActive){u[6]=v.currentState.x;u[7]=v.currentState.y;}}
 else{XrActionStateBoolean b={XR_TYPE_ACTION_STATE_BOOLEAN};if(XR_SUCCEEDED(xrGetActionStateBoolean(session,&get,&b))&&b.isActive&&b.currentState)u[8]+=1<<(k-3);}
 }
 }
 jfloatArray input=(*e)->NewFloatArray(e,52);(*e)->SetFloatArrayRegion(e,input,0,52,p);
 glActiveTexture(GL_TEXTURE0);glBindTexture(GL_TEXTURE_EXTERNAL_OES,tex[0]);
 jfloatArray out=(*e)->CallObjectMethod(e,self,tick,input,(jint)tex[1]);
 if((*e)->ExceptionCheck(e)||!out)return;
 float data[43];(*e)->GetFloatArrayRegion(e,out,0,43,data);(*e)->DeleteLocalRef(e,input);(*e)->DeleteLocalRef(e,out);
 glActiveTexture(GL_TEXTURE1);glBindTexture(GL_TEXTURE_2D,tex[1]);glActiveTexture(GL_TEXTURE0);glBindTexture(GL_TEXTURE_EXTERNAL_OES,tex[0]);
 leadMs=(int)data[42];
 if(requested!=(int)data[39]||streamFPS!=(int)data[40]){requested=data[39];streamFPS=data[40];dirty=1;}
 glUseProgram(prog);glUniformMatrix4fv(glGetUniformLocation(prog,"trans"),1,GL_FALSE,data);glUniform1f(glGetUniformLocation(prog,"live"),data[38]);
 // Locate as late as possible, after latching the decoder surface.
 int warp=data[38]>0&&data[41]>0;
 if(warp){
 XrView late[2]={{XR_TYPE_VIEW},{XR_TYPE_VIEW}};
 XrViewState state={XR_TYPE_VIEW_STATE};uint32_t count=0;
 if(XR_SUCCEEDED(xrLocateViews(session,&vl,&state,2,&count,late))&&count==2&&(state.viewStateFlags&XR_VIEW_STATE_ORIENTATION_VALID_BIT))
 memcpy(views,late,sizeof views);
 }
 XrCompositionLayerProjectionView proj[2]={{XR_TYPE_COMPOSITION_LAYER_PROJECTION_VIEW},{XR_TYPE_COMPOSITION_LAYER_PROJECTION_VIEW}};
 for(int j=0;j<2;j++){
 float *v=(data[38]?data+16:p)+11*j;
 memcpy(&proj[j].pose.position,v,12);memcpy(&proj[j].pose.orientation,v+3,16);proj[j].fov=views[j].fov;
 float rotation[4]={0,0,0,1},displayFov[4];
 memcpy(displayFov,v+7,sizeof displayFov);
 if(warp){
 XrQuaternionf q=views[j].pose.orientation;
 float dst[4]={q.x,q.y,q.z,q.w};
 relativeEye(rotation,v+3,dst);
 proj[j].pose.orientation=q;
 XrFovf f=views[j].fov;
 displayFov[0]=tanf(f.angleLeft);displayFov[1]=tanf(f.angleRight);
 displayFov[2]=tanf(f.angleUp);displayFov[3]=tanf(f.angleDown);
 }
 glUniform4fv(glGetUniformLocation(prog,"deltaQ"),1,rotation);
 glUniform4fv(glGetUniformLocation(prog,"oldFov"),1,v+7);
 proj[j].subImage=(XrSwapchainSubImage){chain[j],{{0,0},{dim,dim}},0};
 uint32_t idx;XrSwapchainImageAcquireInfo aq={XR_TYPE_SWAPCHAIN_IMAGE_ACQUIRE_INFO};XR(xrAcquireSwapchainImage(chain[j],&aq,&idx));
 XrSwapchainImageWaitInfo wait={XR_TYPE_SWAPCHAIN_IMAGE_WAIT_INFO,NULL,XR_INFINITE_DURATION};XR(xrWaitSwapchainImage(chain[j],&wait));
 glBindFramebuffer(GL_FRAMEBUFFER,fb);glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,images[j][idx].image,0);
 glViewport(0,0,dim,dim);glUniform1f(glGetUniformLocation(prog,"eye"),j);glUniform4fv(glGetUniformLocation(prog,"fov"),1,displayFov);
 glDrawArrays(GL_TRIANGLES,0,3);glBindFramebuffer(GL_FRAMEBUFFER,0);glFlush();
 XrSwapchainImageReleaseInfo release={XR_TYPE_SWAPCHAIN_IMAGE_RELEASE_INFO};XR(xrReleaseSwapchainImage(chain[j],&release));
 }
 XrCompositionLayerProjection layer={XR_TYPE_COMPOSITION_LAYER_PROJECTION,NULL,0,local,2,proj};
 const XrCompositionLayerBaseHeader *base=(const XrCompositionLayerBaseHeader*)&layer;
 end.layerCount=1;end.layers=&base;XR(xrEndFrame(session,&end));static int frames=0;if((frames++%300)==0)__android_log_print(ANDROID_LOG_INFO,"GLINK","submitted frame %d",frames);
 }
 xrDestroySession(session);xrDestroyInstance(inst);*owner=XR_NULL_HANDLE;eglMakeCurrent(disp,EGL_NO_SURFACE,EGL_NO_SURFACE,EGL_NO_CONTEXT);eglDestroyContext(disp,ctx);eglDestroySurface(disp,surf);eglTerminate(disp);
}

JNIEXPORT void JNICALL Java_dev_glovelink_quest_Main_loop(JNIEnv *e,jobject self){XrInstance owner=XR_NULL_HANDLE;run(e,self,&owner);if(owner)xrDestroyInstance(owner);}
