#pragma once
#include <math.h>
// Rotate a ray from the current eye into the frame's original eye coordinates.
// Quaternion order is xyzw, matching OpenXR.
static void relativeEye(float out[4],const float a[4],const float b[4]){
 float x=a[3]*b[0]-a[0]*b[3]-a[1]*b[2]+a[2]*b[1];
 float y=a[3]*b[1]-a[1]*b[3]-a[2]*b[0]+a[0]*b[2];
 float z=a[3]*b[2]-a[2]*b[3]-a[0]*b[1]+a[1]*b[0];
 float w=a[3]*b[3]+a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
 float n=sqrtf(x*x+y*y+z*z+w*w);
 if(!(n>.5f&&n<1.5f)){out[0]=out[1]=out[2]=0;out[3]=1;return;}
 out[0]=x/n;out[1]=y/n;out[2]=z/n;out[3]=w/n;
}
