#version 450
void main(){
 vec2 a=vec2((gl_VertexIndex<<1)&2,gl_VertexIndex&2);
 gl_Position=vec4(a*2.-1.,0.,1.);
}
