#include <assert.h>
#include "Rate.h"
int main(void){
 int modes[]={72,80,90,120},fps[]={36,45,60,72,90},autoHz[]={72,90,120,72,90};
 for(int i=0;i<5;i++){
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
