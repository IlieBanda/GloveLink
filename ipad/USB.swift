import AVFoundation
import SwiftUI

struct USBPanel: View {
  var game = false
  @State var intro = false
  @State var full = false
  @State var mirror = true
  let ip = "169.254.77.2"
  @AppStorage("eyeWidth") var size = 1280
  @AppStorage("reprojectHz") var warp = 0
  @AppStorage("leadMs") var leadMs = 0
  @AppStorage("questHz") var questHz = 0
  @AppStorage("streamHz") var fps = 60
  @AppStorage("videoRate") var hevc = 50
  @AppStorage("avcRate") var avc = 100
  @AppStorage("fixedRate") var fixed = false
  @State var testing = false
  var rate: Int {
    get { codec == 2 ? avc : hevc }
    nonmutating set { if codec == 2 { avc = newValue } else { hevc = newValue } }
  }
  @AppStorage("questStats") var questStats = false
  @AppStorage("legacyColor") var legacy = false
  @AppStorage("showFPS") var showFPS = true
  var meter: String {
    busy && !testing && showFPS ? String(status.prefix(while: { $0 != "\n" })) : ""
  }
  @AppStorage("streamCodec") var codec = 1
  @State var busy = false
  @State var paused = false
  @State var existing = hasAlyxSession()
  @State var status = "Соедини Quest и iPad кабелем USB-C. Дождись появления Ethernet."
  @State var report = UserDefaults.standard.string(forKey: "last") ?? ""
  @Environment(\.scenePhase) var phase
  let mint = Color(red: 1, green: 0.624, blue: 0.18)
  func select(_ title: String, _ options: [Int], _ value: Binding<Int>) -> some View {
    HStack {
      Text(title).frame(width: 110, alignment: .leading)
      Picker(title, selection: value) { ForEach(options, id: \.self) { Text(String($0)) } }
        .pickerStyle(.segmented)
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Image(systemName: "vision.pro").foregroundStyle(mint)
          Text("GloveLink").bold()
          Spacer()
          Text(game ? "ALYX  /  0.10.1" : "USB  /  0.10.1").font(.caption.monospaced())
        }.font(.largeTitle)
        HStack {
          Toggle("Зеркало", isOn: $mirror)
          Spacer()
          Toggle("Счётчик FPS", isOn: $showFPS)
        }.tint(mint)
        if !meter.isEmpty {
          Text(meter).font(.system(.headline, design: .rounded)).monospacedDigit().foregroundStyle(
            mint
          ).lineLimit(1).minimumScaleFactor(0.65)
        }

        if busy && !testing && mirror && !full {
          Mirror().aspectRatio(1, contentMode: .fit).frame(maxHeight: 340).overlay(
            alignment: .topTrailing
          ) {
            Button("На весь экран", systemImage: "arrow.up.left.and.arrow.down.right") {
              full = true
            }.buttonStyle(.borderedProminent).padding()
          }
        }
        VStack(alignment: .leading, spacing: 12) {
          Text("Quest 3   /   USB-C").foregroundStyle(mint)
          if game {
            if existing {
              Text("Alyx в памяти. Разрешение стрима можно менять. Для смены стартовой карты перезапусти приложение.")
            } else {
            Picker("Запуск", selection: $intro) {
              Text("Обычный запуск").tag(false)
              Text("Первая карта").tag(true)
            }.pickerStyle(.segmented)
            Text(
              "Экспериментальный запуск Source 2 после получения позы Quest. Пауза сохраняет связь. Остановка отключает Quest и оставляет игру на паузе."
            ).foregroundStyle(.orange)
            }
          }
          Picker("Кодек", selection: $codec) {
            Text("HEVC").tag(1)
            Text("H.264").tag(2)
          }.pickerStyle(.segmented)
          Picker(
            "Профиль",
            selection: Binding(
              get: {
                warp != 0 ? 3 : size == 1024 && fps == 45 && rate == 15
                  ? 0
                  : size == 1280 && fps == 60 && rate == 50
                    ? 1 : size == 1280 && fps == 90 && rate == 80 ? 2 : 3
              },
              set: { v in
                warp = 0
                if v == 0 {
                  size = 1024
                  fps = 45
                  rate = 15
                }
                if v == 1 {
                  size = 1280
                  fps = 60
                  rate = 50
                }
                if v == 2 {
                  size = 1280
                  fps = 90
                  rate = 80
                }
              })
          ) {
            Text("Эконом").tag(0)
            Text("Баланс").tag(1)
            Text("90 FPS").tag(2)
            Text("Свой").tag(3)
          }.pickerStyle(.segmented)
          select("На глаз", [768, 1024, 1280, 1600], $size)
          Picker("Репроекция", selection: $warp) {
            Text("OpenXR").tag(0)
            Text("45 → 90").tag(90)
            Text("60 → 120").tag(120)
          }.pickerStyle(.segmented)
          if warp == 0 {
            select("Кадр/с", [36, 45, 60, 72, 90, 120], $fps)
            if fps == 120 {
              Text("120 кадров/с · запрос 120 Гц. Начните с 1024 на глаз.").font(.caption)
            } else {
              HStack {
                Text("Экран, Гц").frame(width: 110, alignment: .leading)
                Picker("Экран Quest", selection: $questHz) {
                  Text("Авто").tag(0)
                  ForEach([72, 80, 90, 120], id: \.self) { Text(String($0)).tag($0) }
                }.pickerStyle(.segmented)
              }
            }
          } else {
            Text("Игра и видео — \(warp / 2) FPS. Quest обновляет поворот головы на каждом такте экрана (цель \(warp) Гц). При резких поворотах возможны тёмные края.").font(.caption)
          }
          select("Прогноз, мс", [0, 10, 20, 30, 40], $leadMs)
          Text("Дополнительно к прогнозу OpenXR. Начните с 0 мс. При перелёте после остановки головы уменьшите значение.").font(.caption).foregroundStyle(.secondary)
          HStack {
            Text("Битрейт")
            Spacer()
            Text("\(rate) Мбит/с").monospacedDigit().foregroundStyle(mint)
          }
          Slider(
            value: Binding(get: { Double(rate) }, set: { rate = Int($0) }),
            in: 15...(codec == 2 ? 500.0 : 300.0), step: 5
          ).tint(mint)
          Toggle(
            "Снижать битрейт при потерях", isOn: Binding(get: { !fixed }, set: { fixed = !$0 })
          ).tint(mint)
          if rate > 100 {
            Text("Экспериментальный режим. Перед игрой проверьте USB.").font(.caption)
              .foregroundStyle(.orange)
          }
          Button("1600 × 1600 · 90 FPS · HEVC 150 Мбит/с") {
            warp = 0
            codec = 1
            hevc = 150
            size = 1600
            fps = 90
          }.foregroundStyle(mint)
          Toggle("Статистика в шлеме", isOn: $questStats).tint(mint)
          Picker("Цвет Quest", selection: $legacy) {
            Text("sRGB").tag(false)
            Text("Как в 0.5").tag(true)
          }.pickerStyle(.segmented)
          Text("Для управления экраном нужен GloveLink 0.10 на Quest.").font(.caption)
            .foregroundStyle(.secondary)
        }.padding(16).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 20))
          .disabled(busy)
        HStack {
          if game && busy && !testing {
            Button(paused ? "Продолжить" : "Пауза") {
              paused.toggle()
              pauseLink(paused)
            }.buttonStyle(.bordered)
          }
          Button(busy ? "Остановить" : (game ? (existing ? "Продолжить Alyx" : "Запустить Alyx") : "Подключить")) {
            if busy { stopLink() } else { start() }
          }.buttonStyle(.borderedProminent).tint(busy ? .orange : mint).foregroundStyle(.black)
          Spacer()
          if !busy { Button("Тест USB") { start(test: true) }.buttonStyle(.bordered) }
          if !report.isEmpty {
            ShareLink(item: report) { Label("Отчёт", systemImage: "square.and.arrow.up") }.tint(
              mint)
          }
        }
        Text(paused ? "Пауза · связь с Quest сохраняется" : status).font(.system(.body, design: .monospaced)).lineSpacing(5).textSelection(
          .enabled
        ).frame(maxWidth: .infinity, alignment: .leading).padding(20).background(
          .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
        Text(
          "Только доверенная локальная сеть. Поза → текстура измеряется на Quest до вывода на дисплей. Δ RTT — изменение между соседними ответами."
        ).foregroundStyle(.secondary)
      }.frame(maxWidth: 720).padding(28).frame(maxWidth: .infinity)
    }.background(Color(red: 0.075, green: 0.075, blue: 0.085).ignoresSafeArea()).fullScreenCover(
      isPresented: $full
    ) { Spectator(meter: meter) }.onAppear { existing = hasAlyxSession() }.onDisappear { if !full { stopLink() } }.onChange(of: phase) {
      _, v in if v == .background { stopLink() }
    }
  }
  func start(test: Bool = false) {
    testing = test
    if game && !test {
      let root = LauncherModel.defaultInstallRoot
      for path in ["hlvr/gameinfo.gi", "hlvr/pak01_dir.vpk"] {
        guard
          let bytes = try? root.appendingPathComponent(path).resourceValues(forKeys: [.fileSizeKey])
            .fileSize, bytes > 0
        else {
          status = "Проверь файлы игры · " + path
          return
        }
      }
    }
    UIApplication.shared.sendAction(
      #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    UserDefaults.standard.set(intro, forKey: "introMap")
    resetLink()
    busy = true
    UIApplication.shared.isIdleTimerDisabled = true
    let game = self.game && !test
    let host = ip.trimmingCharacters(in: .whitespacesAndNewlines)
    let w = Int32(size)
    let f = Int32(warp == 0 ? fps : warp / 2)
    let r = Int32(rate)
    let c = Int32(test ? 0 : codec)
    status = "Подключение…"
    report = ""
    DispatchQueue.global(qos: .userInitiated).async {
      let text = runLink(host, w, f, r, c, game) { s in
        DispatchQueue.main.async {
          status = s
          report = "GloveLink 0.10.1 · \(Date())\n" + s
        }
      }
      DispatchQueue.main.async {
        testing = false
        full = false
        busy = false
        paused = false
        existing = hasAlyxSession()
        status = game && existing && text.hasPrefix("STOP") ? "Стрим остановлен · Alyx на паузе" : text
        report = "GloveLink 0.10.1 · \(Date())\n" + text
        UserDefaults.standard.set(report, forKey: "last")
        UIApplication.shared.isIdleTimerDisabled = false
      }
    }
  }
}
struct BootLog: View {
  @State var log = ""
  var body: some View {
    ScrollView {
      Text(log.isEmpty ? "Журнал появится после подключения Quest в режиме Alyx" : log).font(
        .caption.monospaced()
      ).textSelection(.enabled).padding()
    }
    .navigationTitle("Source 2").toolbar { ShareLink(item: log) }.onAppear {
      for file in ["alyx-start.log", "alyx-crash.log", "alyx/assets/hlvr/console.log"] {
        guard
          let f = try? FileHandle(
            forReadingFrom: URL.documentsDirectory.appendingPathComponent(file))
        else { continue }
        defer { try? f.close() }
        if let n = try? f.seekToEnd(), n > 16384 {
          try? f.seek(toOffset: n - 16384)
        } else {
          try? f.seek(toOffset: 0)
        }
        if let data = try? f.read(upToCount: 16384) {
          log += "\n" + file + "\n" + String(decoding: data, as: UTF8.self)
        }
      }
    }
  }
}
