#version 450
layout(location=0) out vec4 c;
void main(){
 bool right=gl_FragCoord.x>=256.;
 vec2 p=vec2(mod(gl_FragCoord.x,256.),gl_FragCoord.y)/128.-1.;
 p.x+=right?.12:-.12;
 float f=length(p)<.44?1.:0.;
 c=vec4(right?0.:1.,f,right?1.:0.,1.);
}
