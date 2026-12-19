import SwiftUI
@main struct Host: App {
 var body: some Scene {WindowGroup{Panel().preferredColorScheme(.dark)}}
}
struct Panel:View {
 @AppStorage("ip") var ip=""
 @State var size=1024
 @State var fps=45
 @State var rate=15
 @State var codec=1
 @State var busy=false
 @State var status="Открой GloveLink в Quest и введи IP со шлема."
 @State var report=UserDefaults.standard.string(forKey:"last") ?? ""
 @Environment(\.scenePhase) var phase
 let mint=Color(red:0.35,green:0.94,blue:0.78)
 func select(_ title:String,_ options:[Int],_ value:Binding<Int>)->some View {
 HStack {Text(title).frame(width:110,alignment:.leading)
 Picker(title,selection:value){ForEach(options,id:\.self){Text(String($0))}}.pickerStyle(.segmented)}
 }
 var body: some View {
 ScrollView {
 VStack(alignment:.leading,spacing:18){
 HStack{Image(systemName:"vision.pro").foregroundStyle(mint);Text("GloveLink").bold();Spacer();Text("HOST  /  0.1").font(.caption.monospaced())}.font(.largeTitle)
 VStack(alignment:.leading,spacing:12){
 TextField("IPv4 Quest · 192.168.1.25",text:$ip).keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
 Picker("Кодек",selection:$codec){Text("HEVC").tag(1);Text("H.264").tag(2)}.pickerStyle(.segmented)
 select("На глаз",[768,1024,1280,1600],$size)
 select("Кадр/с",[36,45,60,90],$fps)
 select("Мбит/с",[8,15,30,50,80],$rate)
 }.disabled(busy)
 HStack{
 Button(busy ? "Остановить":"Подключить"){if busy {stopLink()}else{start()}}.buttonStyle(.borderedProminent).tint(busy ? .orange:mint).foregroundStyle(.black)
 Spacer()
 if !report.isEmpty{ShareLink(item:report){Label("Отчёт",systemImage:"square.and.arrow.up")}.tint(mint)}
 }
 Text(status).font(.system(.body,design:.monospaced)).lineSpacing(5).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(20).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:20))
 Text("Только доверенная локальная сеть. Поза → текстура измеряется на Quest до вывода на дисплей. Δ RTT — изменение между соседними ответами.").foregroundStyle(.secondary)
 }.frame(maxWidth:720).padding(28).frame(maxWidth:.infinity)
 }.background(Color(red:0.03,green:0.06,blue:0.10).ignoresSafeArea()).onChange(of:phase){_,v in if v == .background {stopLink()}}
 }
 func start(){
 UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
 resetLink();busy=true;UIApplication.shared.isIdleTimerDisabled=true
 let host=ip.trimmingCharacters(in:.whitespacesAndNewlines),w=Int32(size),f=Int32(fps),r=Int32(rate),c=Int32(codec)
 status="Подключение…";report=""
 DispatchQueue.global(qos:.userInitiated).async{
 let text=runLink(host,w,f,r,c){s in DispatchQueue.main.async{status=s;report="GloveLink 0.1 · \(Date())\n"+s}}
 DispatchQueue.main.async{busy=false;status=text;report="GloveLink 0.1 · \(Date())\n"+text;UserDefaults.standard.set(report,forKey:"last");UIApplication.shared.isIdleTimerDisabled=false}
 }
 }
}
