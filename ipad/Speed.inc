static int probeCount(int fd,uint32_t sid,int attempts){
 uint8_t q[16]={0},a[512];put(q,0,0x474c4208);put(q,4,sid);
 for(int i=0;i<attempts&&!stopped;i++){
 put(q,12,i);send(fd,q,16,0);
 double until=CACurrentMediaTime()+.055;
 while(CACurrentMediaTime()<until){
 ssize_t n=recv(fd,a,sizeof a,0);
 if(n<0){usleep(600);continue;}
 if(n==16&&get(a,0)==0x474c4108&&get(a,4)==sid&&get(a,12)==i)return (int)get(a,8);
 }
 }
 return -1;
}
static NSString *speedTest(int fd,void (^update)(NSString *)){
 NSMutableString *result=[NSMutableString stringWithString:@"USB · iPad → Quest · UDP без видео\nЦель / отправлено / принято · Мбит/с · потери\n"];
 int best=0;
 for(int target=50;target<=500;target+=target==50?50:100){
 uint32_t sid=arc4random()|1;
 if(probeCount(fd,sid,12)<0)return stopped?@"Замер остановлен":[result stringByAppendingString:@"Нет ответа. Открой GloveLink 0.8 на Quest."];
 update([result stringByAppendingFormat:@"\nПроверяю %d Мбит/с…",target]);
 uint8_t packet[1216]={0};put(packet,0,0x474c4208);put(packet,4,sid);
 int sent=0,failed=0;
 double start=CACurrentMediaTime();
 while(!stopped){
 double dt=CACurrentMediaTime()-start;
 if(dt>=1.2)break;
 int budget=MIN(32,(int)(dt*target*1e6/9600)-sent-failed);
 if(budget<=0){usleep(150);continue;}
 for(int j=0;j<budget;j++){
 put(packet,8,sent);
 if(send(fd,packet,sizeof packet,0)==sizeof packet)sent++;else {failed++;usleep(150);break;}
 }
 }
 double elapsed=CACurrentMediaTime()-start;
 if(stopped)return [result stringByAppendingString:@"Замер остановлен"];
 usleep(80000);
 int got=probeCount(fd,sid,8);
 if(got<0||!sent||got>sent)return [result stringByAppendingString:@"Не удалось получить счётчик Quest"];
 double rx=got*.0096/elapsed,loss=100.*(sent-got)/sent;
 [result appendFormat:@"%3d / %5.1f / %5.1f · %.2f%%\n",target,sent*.0096/elapsed,rx,loss];
 if(loss<.1&&rx>best)best=(int)rx;
 if(loss>3||rx<target*.75)break;
 }
 return [result stringByAppendingFormat:@"Лучший приём с потерями < 0,1%% · %d Мбит/с\nДекодирование в тест не входит.",best];
}
