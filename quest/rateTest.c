#include "Warp.h"
#include <assert.h>
#include "Rate.h"
int main(void){
 float eye[4]={0,0,0,1},right[4]={0,.70710678f,0,.70710678f},q[4];
 relativeEye(q,right,right);assert(fabsf(q[3]-1)<.00001f&&fabsf(q[1])<.00001f);
 relativeEye(q,eye,right);assert(fabsf(q[1]-right[1])<.00001f);
 relativeEye(q,right,eye);assert(fabsf(q[1]+right[1])<.00001f);
 int modes[]={72,80,90,120},fps[]={36,45,60,72,90,120},autoHz[]={72,90,120,72,90,120};
 for(int i=0;i<6;i++){
 assert(pickHz(0,fps[i],15)==autoHz[i]);
 for(int m=0;m<16;m++){
 int got=pickHz(0,fps[i],m),ok=!m&&!got;
 for(int k=0;k<4;k++){
 assert(pickHz(modes[k],fps[i],m)==((m&(1<<k))?modes[k]:0));
 if((m&(1<<k))&&modes[k]==got)ok=1;
 }
 assert(ok);
 }}
}
