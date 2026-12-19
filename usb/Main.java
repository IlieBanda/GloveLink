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
import java.util.concurrent.atomic.*;
import java.net.*;
import java.nio.*;
public class Main extends Activity {
 static {System.loadLibrary("openxr_loader");System.loadLibrary("link");}
 native void loop();
 volatile boolean done=false;
 boolean quitting(){return done;}
 volatile String state="Waiting for iPad",ip="USB ?";
 volatile Surface surface;
 SurfaceTexture texture;
 AtomicBoolean fresh=new AtomicBoolean();
 volatile float[] pose;
 volatile long time;
 volatile float recvFPS,viewFPS,xrFPS,loss,decode=-1,age=-1;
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
 texture=new SurfaceTexture(id);texture.setOnFrameAvailableListener(s->fresh.set(true));surface=new Surface(texture);
 bmp=Bitmap.createBitmap(1024,176,Bitmap.Config.ARGB_8888);canvas=new Canvas(bmp);paint=new Paint(3);paint.setTypeface(Typeface.MONOSPACE);paint.setTextSize(34);
 }
 float[] tick(float[] p,int hud){
 ticks++;long now=us();history.put(now,p);pose=p;time=now;
 if(history.size()>260)history.keySet().removeIf(t->t<now-1800000);
 if(fresh.getAndSet(false)){
 texture.updateTexImage();texture.getTransformMatrix(transform);
 long pts=texture.getTimestamp()/1000;
 float[] prev=history.get(pts);
 if(prev!=null){shownPose=prev;age=(us()-pts)/1000f;displayStamp=now;shown++;}
 }
 boolean live=shownPose!=null&&now-displayStamp<450000;
 if(now-lastHUD>200000){
 lastHUD=now;
 canvas.drawColor(0xff08141b);paint.setColor(0xff64f4cd);
 canvas.drawText("GLOVELINK  /  "+ip+"   UDP 48480",25,43,paint);
 paint.setColor(Color.WHITE);
 canvas.drawText(String.format(Locale.US,"%s   RX %.0f   TEX %.0f   XR %.0f",state,recvFPS,viewFPS,xrFPS),25,97,paint);
 canvas.drawText(String.format(Locale.US,"LOSS %.2f%%   DEC %.1f ms   AGE %.1f ms",loss,decode,age),25,148,paint);
 GLES30.glBindTexture(GLES30.GL_TEXTURE_2D,hud);GLUtils.texImage2D(GLES30.GL_TEXTURE_2D,0,bmp,0);
 }
 float[] data=new float[39];System.arraycopy(transform,0,data,0,16);
 if(live){System.arraycopy(shownPose,0,data,16,22);data[38]=1;}
 return data;
 }
 static class Frame {
 int id,count,flags,w,got,length;long stamp;
 byte[] data;boolean[] have;
 Frame(int i,int n,int f,int size,long t){id=i;count=n;flags=f;w=size;stamp=t;data=new byte[n*1200];have=new boolean[n];}
 }
 MediaCodec codec;
 boolean needKey=true;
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
 if(k<0){code=2;needKey=true;return;}
 ByteBuffer b=codec.getInputBuffer(k);b.clear();b.put(f.data,0,f.length);
 submitted.put(f.stamp,us());codec.queueInputBuffer(k,0,f.length,f.stamp,key?1:0);
 needKey=false;code=0;state="STREAM";
 }
 MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
 void drain(){
 if(codec==null)return;
 for(int k=codec.dequeueOutputBuffer(info,0);k>=0;k=codec.dequeueOutputBuffer(info,0)){
 Long start=submitted.remove(info.presentationTimeUs);
 if(start!=null)decode=(us()-start)/1000f;
 codec.releaseOutputBuffer(k,true);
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
 sock.setReceiveBufferSize(4194304);sock.setSoTimeout(3);
 byte[] bytes=new byte[1536];DatagramPacket in=new DatagramPacket(bytes,bytes.length);
 SocketAddress peer=null;long ping=0,prev=0,interval=0;
 int oldShown=0,oldTicks=0,oldFeed=0,high=-1,last=-1,all=0,got=0;
 Frame[] frames=new Frame[4];
 while(!done){
 long now=us();
 if(now-interval>1000000){
 float dt=(now-interval)/1e6f;interval=now;
 recvFPS=(feed-oldFeed)/dt;oldFeed=feed;viewFPS=(shown-oldShown)/dt;oldShown=shown;xrFPS=(ticks-oldTicks)/dt;oldTicks=ticks;
 if(cm.getLinkProperties(net)==null)return;
 if(peer!=null)Log.i("GLINK","USB RX "+recvFPS+" TEXTURE "+viewFPS+" age "+age);
 }
 if(peer!=null&&now-ping>2000000){peer=null;state="Waiting for iPad";clear();}
 long t=time;
 if(peer!=null&&t>prev&&pose!=null){
 prev=t;ByteBuffer out=ByteBuffer.allocate(176);out.putInt(0x474c5401).putInt(session).putLong(t);
 for(float v:history.getOrDefault(t,pose))out.putFloat(v);
 for(float v:new float[]{recvFPS,viewFPS,xrFPS,loss,decode,age,missing,code,feed,shown})out.putFloat(v);
 sock.send(new DatagramPacket(out.array(),176,peer));
 }
 try{drain();}catch(Exception e){code=3;state="Decoder reset";clear();}
 in.setLength(bytes.length);
 try{sock.receive(in);}catch(SocketTimeoutException timeout){continue;}
 if(in.getLength()<16)continue;
 ByteBuffer b=ByteBuffer.wrap(bytes);int kind=b.getInt(),sid=b.getInt();
 if(kind==0x474c5001&&in.getLength()==16){
 if(peer!=null&&!peer.equals(in.getSocketAddress())&&!((InetSocketAddress)peer).getAddress().equals(in.getAddress()))continue;
 if(peer==null||sid!=session){
 peer=in.getSocketAddress();session=sid;state="Connected";clear();frames=new Frame[4];high=last=-1;all=got=missing=0;loss=0;age=decode=-1;
 }
 ping=now;b.putInt(0,0x474c5201);sock.send(new DatagramPacket(bytes,16,peer));continue;
 }
 if(kind!=0x474c5601||sid!=session||!in.getSocketAddress().equals(peer)||in.getLength()<=32||in.getLength()>1232)continue;
 int id=b.getInt(),idx=b.getShort()&65535,n=b.getShort()&65535;long pts=b.getLong();int w=b.getInt(),flags=b.getInt();
 if(id<0||idx>=n||n>1700||id<=last||id<high-3||(w!=768&&w!=1024&&w!=1280&&w!=1600))continue;
 int slot=id%4;
 Frame f=frames[slot];
 if(f==null||f.id!=id){
 if(f!=null){all+=f.count;got+=f.got;loss=100f*(all-got)/all;}
 frames[slot]=f=new Frame(id,n,flags,w,pts);high=Math.max(high,id);
 }
 if(f.count!=n||f.have[idx])continue;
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
