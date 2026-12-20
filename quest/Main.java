package dev.glovelink.quest;
import android.app.Activity;
import android.os.Bundle;
import android.graphics.*;
import android.view.*;
import android.media.*;
import android.opengl.*;
import android.util.Log;
import java.util.*;
import java.util.concurrent.*;

import java.net.*;
import java.nio.*;
public class Main extends Activity {
 static {System.loadLibrary("openxr_loader");System.loadLibrary("link");}
 native void loop();
 volatile boolean done=false;
 boolean quitting(){return done;}
 volatile String state="Waiting for host",ip="USB ?";
 volatile Surface surface;
 SurfaceTexture texture;
 long latchedNs;
 volatile int repeats,unmatched;
 volatile float[] pose;
 volatile long time;
 volatile boolean warp;
 volatile int wantedHz=-1,streamFPS,leadMs;
 volatile float recvFPS,viewFPS,xrFPS,loss,decode=-1,age=-1;
 volatile boolean legacy,hudEnabled;
 volatile int missing,code,shown,ticks,feed,session;
 long lastHUD,displayStamp;
 float[] shownPose,transform=new float[16];
 ConcurrentHashMap<Long,float[]> history=new ConcurrentHashMap<>();
 Bitmap bmp;Canvas canvas;Paint paint;
 protected void onCreate(Bundle b){
 super.onCreate(b);getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
 new Thread(this::network,"LinkUDP").start();
 new Thread(()->{try{loop();}catch(Throwable t){Log.e("GLINK","XR",t);}finally{done=true;runOnUiThread(this::finish);}},"LinkXR").start();
 }
 protected void onDestroy(){done=true;super.onDestroy();}
 static long us(){return System.nanoTime()/1000;}
 void init(int id){
 texture=new SurfaceTexture(id);surface=new Surface(texture);
 bmp=Bitmap.createBitmap(1024,176,Bitmap.Config.ARGB_8888);canvas=new Canvas(bmp);paint=new Paint(3);paint.setTypeface(Typeface.MONOSPACE);paint.setTextSize(34);
 }
 float[] tick(float[] p,int hud){
 ticks++;long now=us();history.put(now,p);pose=p;time=now;
 if(history.size()>260)history.keySet().removeIf(t->t<now-1800000);
 // Latch on the XR thread without waiting for a main-looper callback.
 texture.updateTexImage();texture.getTransformMatrix(transform);
 long stampNs=texture.getTimestamp();
 if(stampNs>0 && stampNs!=latchedNs){
 latchedNs=stampNs;
 long pts=stampNs/1000;
 float[] prev=history.get(pts);
 if(prev==null){shownPose=null;unmatched++;}
 if(prev!=null){shownPose=prev;age=(us()-pts)/1000f;displayStamp=now;shown++;}
 }
 boolean live=shownPose!=null&&now-displayStamp<450000;
 if(live&&displayStamp!=now)repeats++;
 if(now-lastHUD>200000){
 lastHUD=now;
 canvas.drawColor(0xff17191e);
 paint.setColor(0xffff9f2d);canvas.drawRect(0,0,9,176,paint);
 paint.setTypeface(Typeface.DEFAULT_BOLD);paint.setTextSize(34);
 canvas.drawText("GloveLink",40,50,paint);
 paint.setTextSize(24);paint.setColor(0xffafb4bf);
 canvas.drawText("QUEST 3    /    USB",736,48,paint);
 paint.setColor(Color.WHITE);paint.setTextSize(35);
 boolean connected=ip!=null&&ip.contains("169.");
 String headline=live?String.format(Locale.US,"%.0f FPS     %s     %.1f ms",viewFPS,p[48]>0?Math.round(p[48])+" Hz":"— Hz",age):
 (needKey&&feed>0?"Recovering video":"Connected".equals(state)?"Host connected":connected?"Waiting for host":"Connect a USB-C cable");
 canvas.drawText(headline,40,103,paint);
 paint.setTypeface(Typeface.DEFAULT);paint.setTextSize(25);paint.setColor(0xffced1d9);
 canvas.drawText(live?String.format(Locale.US,"Decode %.1f ms     Packet loss %.2f%%",decode,loss):
 "Connected".equals(state)?"Waiting for video. Keep GloveLink open on the host.":connected?"Start a session in GloveLink on your iPad or Mac.":"Check the USB cable and Ethernet connection.",40,148,paint);
 GLES30.glBindTexture(GLES30.GL_TEXTURE_2D,hud);GLUtils.texImage2D(GLES30.GL_TEXTURE_2D,0,bmp,0);
 }
 float[] data=new float[43];data[42]=leadMs;data[41]=warp?1:0;data[39]=wantedHz;data[40]=streamFPS;System.arraycopy(transform,0,data,0,16);
 if(live){System.arraycopy(shownPose,0,data,16,22);data[38]=(legacy?1:2)+(hudEnabled?2:0);}
 return data;
 }
 static class Frame {
 int id,count,flags,w,got,length;long stamp;
 byte[] data;boolean[] have;
 void reset(int i,int n,int f,int size,long t){
 id=i;count=n;flags=f;w=size;stamp=t;got=length=0;
 if(data==null||data.length<n*1200){
 int cap=Math.min(1700,Math.max(128,n*2));data=new byte[cap*1200];have=new boolean[cap];
 }else java.util.Arrays.fill(have,0,n,false);
 }
 }
 MediaCodec codec;
 volatile boolean needKey=true;
 HashMap<Long,Long> submitted=new HashMap<>();
 void clear(){
 if(codec!=null){try{codec.release();}catch(Exception ignore){}codec=null;}
 submitted.clear();needKey=true;
 }
 void submit(Frame f)throws Exception{
 boolean key=(f.flags&256)!=0;
 if(surface==null||needKey&&!key)return;
 if(codec==null){
 String mime=(f.flags&255)==2?"video/avc":"video/hevc";
 MediaFormat fmt=MediaFormat.createVideoFormat(mime,2*f.w,f.w);
 fmt.setInteger("low-latency",1);fmt.setInteger("priority",0);fmt.setInteger("max-input-size",2097152);
 codec=MediaCodec.createDecoderByType(mime);codec.configure(fmt,surface,null,0);codec.start();
 }
 int k=codec.dequeueInputBuffer(0);
 if(k<0){drain();k=codec.dequeueInputBuffer(1500);}
 if(k<0){code=2;needKey=true;return;}
 ByteBuffer b=codec.getInputBuffer(k);b.clear();b.put(f.data,0,f.length);
 submitted.put(f.stamp,us());codec.queueInputBuffer(k,0,f.length,f.stamp,key?1:0);
 hudEnabled=(f.flags&1024)!=0;legacy=(f.flags&512)!=0;needKey=false;code=0;state="STREAM";
 }
 MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
 void drain(){
 if(codec==null)return;
 for(int k=codec.dequeueOutputBuffer(info,0);k>=0;){
 Long start=submitted.remove(info.presentationTimeUs);
 if(start!=null)decode=(us()-start)/1000f;
 int newer=codec.dequeueOutputBuffer(info,0);
 codec.releaseOutputBuffer(k,newer<0);
 k=newer;
 }
 }
 void network(){
 while(!done){
 try{
 android.net.ConnectivityManager cm=getSystemService(android.net.ConnectivityManager.class);
 android.net.Network selected=null;
 for(android.net.Network net:cm.getAllNetworks()){
 android.net.LinkProperties lp=cm.getLinkProperties(net);
 if(lp!=null&&"usb0".equals(lp.getInterfaceName()))selected=net;
 }
 if(selected==null){ip="USB ?";state="No NCM";Thread.sleep(500);continue;}
 transfer(selected,cm);
 Thread.sleep(500);
 }catch(Exception ex){Log.e("GLINK","USB",ex);android.os.SystemClock.sleep(1000);}
 }
 }
 void transfer(android.net.Network net,android.net.ConnectivityManager cm){
 try(DatagramSocket sock=new DatagramSocket(null)){
 net.bindSocket(sock);
 sock.bind(new InetSocketAddress(InetAddress.getByName("169.254.77.2"),48480));
 ip="USB 169.254.77.2";state="Waiting";Log.i("GLINK","USB bound "+net);
 sock.setReceiveBufferSize(4194304);sock.setSoTimeout(1);
 byte[] bytes=new byte[1536];DatagramPacket in=new DatagramPacket(bytes,bytes.length);
 SocketAddress peer=null;long ping=0,prev=0,interval=0,lastDrain=0;
 int oldShown=0,oldTicks=0,oldFeed=0,high=-1,last=-1,all=0,got=0;
 int testId=0,testCount=0;
 java.util.BitSet received=new java.util.BitSet(100000);
 ByteBuffer b=ByteBuffer.wrap(bytes);
 Frame[] frames=new Frame[4];
 while(!done){
 long now=us();
 if(now-interval>1000000){
 float dt=(now-interval)/1e6f;interval=now;
 recvFPS=(feed-oldFeed)/dt;oldFeed=feed;viewFPS=(shown-oldShown)/dt;oldShown=shown;xrFPS=(ticks-oldTicks)/dt;oldTicks=ticks;
 if(cm.getLinkProperties(net)==null)return;
 if(peer!=null)Log.i("GLINK","USB RX "+recvFPS+" TEXTURE "+viewFPS+" age "+age+" repeatsTotal "+repeats+" unmatchedTotal "+unmatched);
 }
 if(peer!=null&&now-ping>2000000){peer=null;state="Waiting for host";clear();}
 long t=time;
 if(peer!=null&&t>prev&&pose!=null){
 prev=t;boolean extended=(session>>>24)==0x51;ByteBuffer out=ByteBuffer.allocate(extended?248:176);out.putInt(0x474c5401).putInt(session).putLong(t);
 float[] snap=history.get(t);if(snap==null)continue;for(int i=0;i<30;i++)out.putFloat(snap[i]);
 for(float v:new float[]{recvFPS,viewFPS,xrFPS,loss,decode,age,missing,needKey&&feed>0?5:code,feed,shown})out.putFloat(v);
 if(extended)for(int i=30;i<48;i++)out.putFloat(snap[i]);sock.send(new DatagramPacket(out.array(),out.position(),peer));
 }
 if(now-lastDrain>=1000){lastDrain=now;try{drain();}catch(Exception e){code=3;state="Decoder reset";clear();}}
 in.setLength(bytes.length);
 try{sock.receive(in);}catch(SocketTimeoutException timeout){continue;}
 if(in.getLength()<16)continue;
 b.clear();int kind=b.getInt(),sid=b.getInt();
 if(kind==0x474c4208 && (in.getLength()==16||in.getLength()==1216)){
 if(peer!=null&&!((InetSocketAddress)peer).getAddress().equals(in.getAddress()))continue;
 int seq=b.getInt();
 if(testId!=sid){testId=sid;received.clear();testCount=0;}
 if(in.getLength()==1216){
 if(seq>=0&&seq<100000&&!received.get(seq)){received.set(seq);testCount++;}
 }else{
 b.putInt(0,0x474c4108);b.putInt(8,testCount);
 sock.send(new DatagramPacket(bytes,16,in.getSocketAddress()));
 }
 continue;
 }
 if(kind==0x474c5001&&in.getLength()==16){
 if(peer!=null&&!peer.equals(in.getSocketAddress())&&!((InetSocketAddress)peer).getAddress().equals(in.getAddress()))continue;
 if(peer==null||sid!=session){
 leadMs=0;warp=false;wantedHz=-1;streamFPS=0;peer=in.getSocketAddress();session=sid;state="Connected";clear();frames=new Frame[4];high=last=-1;all=got=missing=0;loss=0;age=decode=-1;
 }
 ping=now;b.putInt(0,0x474c5201);sock.send(new DatagramPacket(bytes,16,peer));continue;
 }
 if(kind==0x474c4809&&sid==session&&in.getLength()==24&&in.getSocketAddress().equals(peer)){
 int hz=b.getInt(),fps=b.getInt();
 if((hz==0||hz==72||hz==80||hz==90||hz==120)&&fps>=30&&fps<=120){
 leadMs=Math.max(0,Math.min(40,b.getInt(20)));warp=b.getInt(16)==1;streamFPS=fps;wantedHz=hz;
 float[] snapshot=pose;
 if(snapshot!=null){b.putInt(0,0x474c4909);for(int i=0;i<4;i++)b.putInt(8+i*4,Math.round(snapshot[48+i]));
 b.putInt(24,warp?1:0);b.putInt(28,leadMs);
 sock.send(new DatagramPacket(bytes,32,peer));}
 }
 continue;
 }
 if(kind!=0x474c5601||sid!=session||!in.getSocketAddress().equals(peer)||in.getLength()<=32||in.getLength()>1232)continue;
 int id=b.getInt(),idx=b.getShort()&65535,n=b.getShort()&65535;long pts=b.getLong();int w=b.getInt(),flags=b.getInt();
 if((idx<n-1&&in.getLength()!=1232)||id<0||idx>=n||n>1700||id<=last||id<high-3||(w!=768&&w!=1024&&w!=1280&&w!=1600))continue;
 int slot=id%4;
 Frame f=frames[slot];
 if(f==null||f.id!=id){
 if(f!=null){all+=f.count;got+=f.got;loss=100f*(all-got)/all;}
 if(f==null)frames[slot]=f=new Frame();f.reset(id,n,flags,w,pts);high=Math.max(high,id);
 }
 if(f.count!=n||f.stamp!=pts||f.w!=w||f.flags!=flags||f.have[idx])continue;
 f.have[idx]=true;f.got++;System.arraycopy(bytes,32,f.data,idx*1200,in.getLength()-32);
 if(idx==n-1)f.length=idx*1200+in.getLength()-32;
 if(f.got==n){
 feed++;if(id>last+1){missing+=id-last-1;needKey=true;}last=id;
 try{submit(f);}catch(Exception e){Log.e("GLINK","Decoder",e);state="Codec error";code=1;clear();}
 }
 }
 }catch(Exception e){state="UDP error";code=4;Log.e("GLINK","UDP",e);}finally{clear();}
 }
}
