import os,plistlib,struct,zlib,math
a='Payload/GloveLink.app/'
def icon(n):
 def chunk(t,d):return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
 data=bytearray()
 for j in range(n):
  data.append(0)
  for i in range(n):
   x=abs((i+.5)/n-.5)
   y=(j+.5)/n-.5
   r=math.hypot(max(x-.22,0),max(abs(y)-.05,0))
   inside=r<.15 and y<.21-.11*math.exp(-100*x*x)
   eye=math.hypot(x-.169,y+.01)
   data.extend((87,243,198) if inside and eye>.098 or eye<.037 else (9,19,32))
 open(a+f'Icon{n}.png','wb').write(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',n,n,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b''))
for n in [152,167]:icon(n)
d=dict(CFBundleIdentifier='dev.glovelink.diagnostics',CFBundleExecutable='GloveLink',CFBundleName='GloveLink',CFBundleDisplayName='GloveLink',CFBundleVersion='2',CFBundleShortVersionString='0.2.0',CFBundlePackageType='APPL',CFBundleInfoDictionaryVersion='6.0',CFBundleSupportedPlatforms=['iPhoneOS'],UIDeviceFamily=[2],MinimumOSVersion='18.0',LSRequiresIPhoneOS=True,UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientation'+i for i in ['Portrait','PortraitUpsideDown','LandscapeLeft','LandscapeRight']],UIApplicationSceneManifest=dict(UIApplicationSupportsMultipleScenes=False),CFBundleIcons=dict(CFBundlePrimaryIcon=dict(CFBundleIconFiles=['Icon152','Icon167'])))
d['CFBundleIcons~ipad']=d['CFBundleIcons']
plistlib.dump(d,open(a+'Info.plist','wb'))
plistlib.dump({'com.apple.developer.kernel.'+k:True for k in ['increased-memory-limit','extended-virtual-addressing']},open('../dist/Memory.entitlements','wb'))
