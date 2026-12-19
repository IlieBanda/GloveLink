static int pickHz(int wanted,int fps,int mask){
 int modes[]={72,80,90,120},best=0,bestCost=999;
 for(int i=0;i<4;i++){
  if(!(mask&(1<<i)))continue;
  int h=modes[i];
  if(wanted){if(h==wanted)return h;continue;}
  int cost=h==fps?0:h==fps*2?1:h<fps?400+fps-h:100+h-fps;
  if(cost<bestCost){best=h;bestCost=cost;}
 }
 return best;
}
