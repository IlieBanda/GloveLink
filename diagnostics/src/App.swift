import SwiftUI
import Metal

func signature() -> String {
    guard let url = Bundle.main.executableURL, let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return "Подпись недоступна" }
    func read(_ p:Int, big:Bool = true) -> Int {
        guard p >= 0, p+4 <= data.count else { return 0 }
        let v = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset:p,as:UInt32.self) }
        return Int(big ? v.bigEndian : v.littleEndian)
    }
    var off = 32
    for _ in 0..<min(read(16,big:false),1024) {
        if read(off,big:false) == 29 {
            let base = read(off+8,big:false)
            for i in 0..<min(read(base+8),128) where read(base+12+i*8) == 5 {
                let b = base+read(base+16+i*8), end = b+read(b+4)
                if end > b+8, end <= data.count, let dict = try? PropertyListSerialization.propertyList(from:data[(b+8)..<end],format:nil) as? [String:Any] {
                    return ["increased-memory-limit","extended-virtual-addressing"].map { k in
                        k+"   "+((dict["com.apple.developer.kernel."+k] as? Bool) == true ? "✓" : "—")
                    }.joined(separator:"\n")
                }
            }
        }
        off += read(off+4,big:false)
    }
    return "XML-права подписи не найдены"
}
func thermal() -> String {
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: return "норма"
    case .fair: return "умеренный"
    case .serious: return "высокий"
    default: return "критический"
    }
}
@main struct GloveLink: App {
    var body: some Scene { WindowGroup { Dashboard().preferredColorScheme(.dark) } }
}
struct Dashboard: View {
    @State private var lab = 0
    @State private var seconds = 10
    @State private var size = 1
    @State private var progress = 0.0
    @State private var running = false
    @State private var status = ""
    @State private var ram = memoryInfo()
    @State private var rights = signature()
    @State private var reports = UserDefaults.standard.stringArray(forKey:"v2labs") ?? ["","",""]
    @State private var cancelled = false
    @Environment(\.scenePhase) var phase
    let mint = Color(red:0.36,green:0.95,blue:0.78)
    let names = ["Encoder","Vulkan","Memory"]
    let icons = ["film.stack","cube","memorychip"]
    let modes = ["HEVC Standard","HEVC LL","H.264 LL"]
    let runs = [(0,45),(1,45),(1,60),(1,90),(2,45),(2,60),(2,90)]
    var report: String { reports.filter{!$0.isEmpty}.joined(separator:"\n\n") }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                HStack {
                    Image(systemName:"vision.pro").font(.largeTitle).foregroundStyle(mint)
                    Text("GloveLink").font(.largeTitle.bold())
                    Spacer()
                    Text("DIAGNOSTICS  /  0.2").font(.caption.monospaced().bold()).foregroundStyle(mint)
                }
                Text("iPadOS "+UIDevice.current.systemVersion+"   ·   "+(MTLCreateSystemDefaultDevice()?.name ?? "Metal недоступен")).foregroundStyle(.secondary)
                Text(ram+"\n"+rights).font(.system(.subheadline,design:.monospaced)).lineSpacing(5)
                Picker("Лаборатория",selection:$lab) {
                    ForEach(0..<3,id:\.self) { i in Text(names[i]).tag(i) }
                }.pickerStyle(.segmented).disabled(running)
                VStack(alignment:.leading,spacing:16) {
                    Label(names[lab]+" Lab",systemImage:icons[lab]).font(.title2.bold()).foregroundStyle(mint)
                    options.disabled(running)
                    if running {
                        Text(status).monospacedDigit()
                        ProgressView(value:progress).tint(mint)
                        Button("Остановить",role:.destructive){cancel()}.buttonStyle(.bordered)
                    } else {
                        Button { run(false) } label: {
                            Text(lab==0 ? "Сравнить 7 режимов" : "Запустить тест").font(.headline).frame(maxWidth:.infinity).padding(.vertical,6)
                        }.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)
                        Button("Все три лаборатории · память 1 GiB"){run(true)}.buttonStyle(.bordered).tint(mint)
                    }
                }.padding(22).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:20))
                if !report.isEmpty {
                    ShareLink(item:report){Label("Поделиться общим отчётом",systemImage:"square.and.arrow.up")}.buttonStyle(.bordered).tint(mint)
                }
                if !reports[lab].isEmpty {
                    Text(reports[lab]).font(.system(.subheadline,design:.monospaced)).lineSpacing(4).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(18).background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:18))
                }
            }.frame(maxWidth:820).padding(28).frame(maxWidth:.infinity)
        }.background(Color(red:0.035,green:0.067,blue:0.105).ignoresSafeArea())
        .onChange(of:phase){ _,p in if running && p == .background {cancel()} }
    }
    @ViewBuilder var options: some View {
        switch lab {
        case 0:
            Text("3200 × 1600  ·  NV12  ·  цель 80 Мбит/с")
            Text("HEVC Standard при 45 кадр/с. HEVC и H.264 с низкой задержкой при 45, 60 и 90 кадр/с. Длительность одного режима").foregroundStyle(.secondary)
            Picker("Длительность",selection:$seconds){ForEach([5,10,30,60],id:\.self){Text("\($0) с")}}.pickerStyle(.segmented)
        case 1:
            Text("MoltenVK 1.4.2 → Metal")
            Text("Проверка возможностей GPU, форматов, расширений и графического конвейера. Два ракурса в одной текстуре. Проверка цветов и смещения после экспорта в Metal.").foregroundStyle(.secondary)
        default:
            Text("Выделение и заполнение блоками по 32 MiB")
            Picker("Объём",selection:$size){ForEach([1,2,4,6],id:\.self){Text("\($0) GiB")}}.pickerStyle(.segmented)
            Text("Сохрани работу в других приложениях. При нехватке памяти iPadOS может завершить процессы до сигнала об остановке. Начни с 1 GiB.").foregroundStyle(.orange)
        }
    }
    func cancel(){cancelled=true;stopLab();status="Остановка…"}
    func save(){UserDefaults.standard.set(reports,forKey:"v2labs")}
    func run(_ all:Bool){
        resetLab();running=true;cancelled=false;progress=0
        UIApplication.shared.isIdleTimerDisabled=true
        let jobs=all ? [1,0,2] : [lab]
        let limit=Int32((all ? 1:size)*1024), length=Int32(seconds)
        if all {reports=["","",""]}
        Task { @MainActor in
            defer {ram=memoryInfo();running=false;UIApplication.shared.isIdleTimerDisabled=false;save()}
            for j in jobs {
                if cancelled {break}
                lab=j;ram=memoryInfo();progress=0
                reports[j]="GloveLink 0.2 · \(names[j]) Lab · \(Date())\niPadOS \(UIDevice.current.systemVersion) · \(MTLCreateSystemDefaultDevice()?.name ?? "GPU?")\n\(rights)\n\(ram)\nНагрев: \(thermal())\n"
                if j==0 {reports[j]+="3200×1600 NV12 · цель 80 Мбит/с · \(length) с на режим\n"}
                let count=j==0 ? 7:1
                for index in 0..<count {
                    if cancelled {break}
                    let (m,r)=runs[index]
                    status=j==0 ? "\(index+1)/7 · \(modes[m]) · \(r) FPS" : names[j]+" Lab"
                    reports[j]+="\n"+status+"\n"
                    save()
                    let value = await Task.detached(priority:.userInitiated) {
                        let update: @Sendable (Double)->Void = { p in
                            DispatchQueue.main.async { progress=(Double(index)+p)/Double(count) }
                        }
                        if j==1 {return vulkanInfo()}
                        if j==2 {return memoryRun(limit,update)}
                        return benchmark(Int32(r),length,Int32(m),update)
                    }.value
                    reports[j]+=value+"\nНагрев: "+thermal()+"\n"
                    if ProcessInfo.processInfo.thermalState.rawValue>=2 {cancel()}
                    if cancelled {reports[j]+="Прервано\n"}
                    save()
                }
            }
        }
    }
}
