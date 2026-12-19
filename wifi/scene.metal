#include <metal_stdlib>
using namespace metal;
float box(float3 o,float3 d,float3 center,float s){
 float3 a=(center-o-s)/d,b=(center-o+s)/d;
 float tn=max3(min(a,b).x,min(a,b).y,min(a,b).z);
 float tf=min3(max(a,b).x,max(a,b).y,max(a,b).z);
 return tn<tf && tn>0.04?tn:1000.;
}
kernel void scene(texture2d<float, access::write> y [[texture(0)]],texture2d<float,access::write> uv [[texture(1)]],constant float *p [[buffer(0)]],uint2 xy [[thread_position_in_grid]]){
 uint w=y.get_height(),eye=xy.x/w,k=eye*11;
 float2 a=(float2(xy.x%w,xy.y)+.5)/float(w);
 float3 o=float3(p[k],p[k+1],p[k+2]),q=float3(p[k+3],p[k+4],p[k+5]);
 float3 d=float3(mix(p[k+7],p[k+8],a.x),mix(p[k+9],p[k+10],a.y),-1.);
 d+=2.*cross(q,cross(q,d)+p[k+6]*d);
 d=normalize(d)+1e-6;
 float3 c=float3(.035,.06,.105);
 float dist=100.;
 if(d.y<-.01){
 float t=(-1.5-o.y)/d.y;
 float2 grid=abs(fract((o+d*t).xz*2.+.5)-.5);
 float g=1.-smoothstep(.006,.01+.002*t,min(grid.x,grid.y));
 c+=float3(.12,.38,.43)*g*exp(-.10*t);dist=t;
 }
 for(int j=0;j<5;j++){
 float3 center=j==0?float3(-.85,-.16,-2.1):j==1?float3(.85,-.16,-2.1):float3(.22*sin(p[30]*2.),.15,-2.6);
 float3 color=j==0?float3(.2,.8,1.):j==1?float3(1.,.32,.16):float3(.37,1.,.51);
 float s=.23;
 if(j>=3){int h=22+(j-3)*4;if(p[h+3]<.5)continue;center=float3(p[h],p[h+1],p[h+2]);s=.045;color=j==3?float3(.1,1.,1.):float3(1.,.6,.1);}
 float t=box(o,d,center,s);
 if(t<dist){dist=t;float3 f=abs(o+t*d-center);c=color*(f.y>f.x&&f.y>f.z?1.:f.z>f.x?.82:.55);}
 }
 float l=dot(c,float3(.2126,.7152,.0722));
 y.write(float4(.06275+.859*l),xy);
 if(((xy.x|xy.y)&1)==0)uv.write(float4(.502+.473*(c.b-l),.502+.558*(c.r-l),0.,0.),xy/2);
}
