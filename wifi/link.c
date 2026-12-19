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
 const char *extensions[]={"XR_KHR_android_create_instance","XR_KHR_opengl_es_enable"};
 XrInstanceCreateInfoAndroidKHR android={XR_TYPE_INSTANCE_CREATE_INFO_ANDROID_KHR,NULL,vm,self};
 XrInstanceCreateInfo ci={XR_TYPE_INSTANCE_CREATE_INFO,&android};
 strcpy(ci.applicationInfo.applicationName,"GloveLink");ci.applicationInfo.apiVersion=XR_MAKE_VERSION(1,0,34);
 ci.enabledExtensionCount=2;ci.enabledExtensionNames=extensions;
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
 XrActionSuggestedBinding binds[]={{grip,paths[0]},{grip,paths[1]}};
 XrInteractionProfileSuggestedBinding sb={XR_TYPE_INTERACTION_PROFILE_SUGGESTED_BINDING,NULL,profile,2,binds};
 xrSuggestInteractionProfileBindings(inst,&sb);
 XrSessionActionSetsAttachInfo aa={XR_TYPE_SESSION_ACTION_SETS_ATTACH_INFO,NULL,1,&set};XR(xrAttachSessionActionSets(session,&aa));
 XrSpace hand[2];for(int j=0;j<2;j++){
 XrActionSpaceCreateInfo as={XR_TYPE_ACTION_SPACE_CREATE_INFO,NULL,grip,hands[j],{{0,0,0,1},{0,0,0}}};XR(xrCreateActionSpace(session,&as,&hand[j]));}
 XrSwapchain chain[2];XrSwapchainImageOpenGLESKHR *images[2];
 int dim=1280;uint32_t nf=0;XR(xrEnumerateSwapchainFormats(session,0,&nf,NULL));if(!nf||nf>65536)return;int64_t *formats=calloc(nf,sizeof(int64_t));if(!formats)return;XrResult result=xrEnumerateSwapchainFormats(session,nf,&nf,formats);if(XR_FAILED(result)){free(formats);return;} __android_log_print(ANDROID_LOG_INFO,"GLINK","formats %u",nf);
 int64_t format=GL_SRGB8_ALPHA8;for(int j=0;j<nf;j++)if(formats[j]==GL_RGBA8)format=GL_RGBA8;free(formats);
 for(int j=0;j<2;j++){
 XrSwapchainCreateInfo si={XR_TYPE_SWAPCHAIN_CREATE_INFO,NULL,0,XR_SWAPCHAIN_USAGE_COLOR_ATTACHMENT_BIT,format,1,dim,dim,1,1,1};
 XR(xrCreateSwapchain(session,&si,&chain[j]));
 uint32_t n=0;XR(xrEnumerateSwapchainImages(chain[j],0,&n,NULL));images[j]=calloc(n,sizeof(**images));
 for(int k=0;k<n;k++)images[j][k].type=XR_TYPE_SWAPCHAIN_IMAGE_OPENGL_ES_KHR;
 XR(xrEnumerateSwapchainImages(chain[j],n,&n,(XrSwapchainImageBaseHeader*)images[j]));
 }
 GLuint prog=glCreateProgram();
 glAttachShader(prog,shader(GL_VERTEX_SHADER,"#version 300 es\nout vec2 uv;void main(){uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(uv*2.-1.,0.,1.);}"));
 glAttachShader(prog,shader(GL_FRAGMENT_SHADER,"#version 300 es\n#extension GL_OES_EGL_image_external_essl3 : require\nprecision highp float;in vec2 uv;out vec4 col;uniform samplerExternalOES movie;uniform sampler2D info;uniform mat4 trans;uniform float eye,live;uniform vec4 fov;void main(){vec2 v=vec2(mix(fov.x,fov.y,uv.x),mix(fov.w,fov.z,uv.y));vec2 h=vec2((v.x+(eye-.5)*.032)/1.07+.5,.5-(v.y+(live>.5?.47:0.))/.184);if(all(greaterThan(h,vec2(0)))&&all(lessThan(h,vec2(1))))col=texture(info,h);else if(live>.5)col=vec4(texture(movie,(trans*vec4((uv.x+eye)*.5,uv.y,0.,1.)).xy).rgb,1.);else col=vec4(.022,.045,.072,1.);}"));
 glLinkProgram(prog);GLint ok;glGetProgramiv(prog,GL_LINK_STATUS,&ok);if(!ok){LOG("shader link error");return;}
 glUseProgram(prog);glUniform1i(glGetUniformLocation(prog,"movie"),0);glUniform1i(glGetUniformLocation(prog,"info"),1);
 GLuint tex[2],fb;glGenTextures(2,tex);setup(GL_TEXTURE_EXTERNAL_OES,tex[0]);setup(GL_TEXTURE_2D,tex[1]);glGenFramebuffers(1,&fb);
 (*e)->CallVoidMethod(e,self,init,(jint)tex[0]);if((*e)->ExceptionCheck(e))return;
 int active=0,exit=0;
 while(!exit&&!(*e)->CallBooleanMethod(e,self,quit)){
 XrEventDataBuffer ev={XR_TYPE_EVENT_DATA_BUFFER};
 while(xrPollEvent(inst,&ev)==XR_SUCCESS){
 if(ev.type==XR_TYPE_EVENT_DATA_SESSION_STATE_CHANGED){
 XrSessionState st=((XrEventDataSessionStateChanged*)&ev)->state;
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
 float p[30]={0};
 XrActiveActionSet enabled={set,XR_NULL_PATH};XrActionsSyncInfo sync={XR_TYPE_ACTIONS_SYNC_INFO,NULL,1,&enabled};xrSyncActions(session,&sync);
 for(int j=0;j<2;j++){
 float *v=p+j*11;memcpy(v,&views[j].pose.position,12);memcpy(v+3,&views[j].pose.orientation,16);
 XrFovf f=views[j].fov;v[7]=tanf(f.angleLeft);v[8]=tanf(f.angleRight);v[9]=tanf(f.angleUp);v[10]=tanf(f.angleDown);
 XrSpaceLocation loc={XR_TYPE_SPACE_LOCATION};
 if(XR_SUCCEEDED(xrLocateSpace(hand[j],local,fs.predictedDisplayTime,&loc))&&(loc.locationFlags&XR_SPACE_LOCATION_POSITION_VALID_BIT)){memcpy(p+22+j*4,&loc.pose.position,12);p[25+j*4]=1;}
 }
 jfloatArray input=(*e)->NewFloatArray(e,30);(*e)->SetFloatArrayRegion(e,input,0,30,p);
 glActiveTexture(GL_TEXTURE0);glBindTexture(GL_TEXTURE_EXTERNAL_OES,tex[0]);
 jfloatArray out=(*e)->CallObjectMethod(e,self,tick,input,(jint)tex[1]);
 if((*e)->ExceptionCheck(e)||!out)return;
 float data[39];(*e)->GetFloatArrayRegion(e,out,0,39,data);(*e)->DeleteLocalRef(e,input);(*e)->DeleteLocalRef(e,out);
 glActiveTexture(GL_TEXTURE1);glBindTexture(GL_TEXTURE_2D,tex[1]);glActiveTexture(GL_TEXTURE0);glBindTexture(GL_TEXTURE_EXTERNAL_OES,tex[0]);
 glUseProgram(prog);glUniformMatrix4fv(glGetUniformLocation(prog,"trans"),1,GL_FALSE,data);glUniform1f(glGetUniformLocation(prog,"live"),data[38]);
 XrCompositionLayerProjectionView proj[2]={{XR_TYPE_COMPOSITION_LAYER_PROJECTION_VIEW},{XR_TYPE_COMPOSITION_LAYER_PROJECTION_VIEW}};
 for(int j=0;j<2;j++){
 float *v=(data[38]?data+16:p)+11*j;
 memcpy(&proj[j].pose.position,v,12);memcpy(&proj[j].pose.orientation,v+3,16);proj[j].fov=views[j].fov;
 proj[j].subImage=(XrSwapchainSubImage){chain[j],{{0,0},{dim,dim}},0};
 uint32_t idx;XrSwapchainImageAcquireInfo aq={XR_TYPE_SWAPCHAIN_IMAGE_ACQUIRE_INFO};XR(xrAcquireSwapchainImage(chain[j],&aq,&idx));
 XrSwapchainImageWaitInfo wait={XR_TYPE_SWAPCHAIN_IMAGE_WAIT_INFO,NULL,XR_INFINITE_DURATION};XR(xrWaitSwapchainImage(chain[j],&wait));
 glBindFramebuffer(GL_FRAMEBUFFER,fb);glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,images[j][idx].image,0);
 glViewport(0,0,dim,dim);glUniform1f(glGetUniformLocation(prog,"eye"),j);glUniform4fv(glGetUniformLocation(prog,"fov"),1,v+7);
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
