import SwiftUI
import UniformTypeIdentifiers

struct SignedAppItem: Identifiable, Codable {
    var id = UUID()
    let name: String
    let bundleID: String
    var signedDate: Date
    
    var daysLeft: Int {
        let exp = Calendar.current.date(byAdding: .day, value: 7, to: signedDate) ?? Date()
        let hours = Calendar.current.dateComponents([.hour], from: Date(), to: exp).hour ?? 0
        return max(0, Int(ceil(Double(hours) / 24.0)))
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var tunnel = TunnelMonitor()
    @StateObject private var pip = PairingPiPManager()
    
    @State private var apps: [SignedAppItem] = []
    @State private var appleID = ""
    @State private var isPaired = false
    @State private var isWaiting = false
    @State private var showIPA = false
    @State private var showPairFile = false
    @State private var alertMsg: String?
    @State private var copied = false
    @State private var tick = Date()

    private var isIOS27OrNewer: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    }

    var body: some View {
        TabView {
            // 1. Установка
            NavigationStack {
                ScrollView {
                    VStack(spacing: 16) {
                        TunnelQuickSetupView(monitor: tunnel)
                        VStack(spacing: 12) {
                            Image(systemName: "signature").font(.system(size: 48)).foregroundStyle(.blue)
                            Text("Подпись и установка IPA").font(.title3.bold())
                            Text("Выберите неподписанный .ipa для подписи через локальный туннель.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            Button { showIPA = true } label: {
                                Label("Выбрать .IPA файл", systemImage: "folder.badge.plus").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                            }.buttonStyle(.borderedProminent).disabled(!tunnel.isTunnelConnected || !isPaired)
                        }.padding().background(Color(.secondarySystemGroupedBackground)).clipShape(RoundedRectangle(cornerRadius: 16))
                    }.padding()
                }.background(Color(.systemGroupedBackground)).navigationTitle("LoopSign")
                .fileImporter(isPresented: $showIPA, allowedContentTypes: [.data]) { res in
                    if case .success(let url) = res {
                        let item = SignedAppItem(name: url.deletingPathExtension().lastPathComponent, bundleID: "com.loopsign.\(Int.random(in: 100...999))", signedDate: Date())
                        apps.append(item)
                        saveApps()
                        alertMsg = "Файл \(item.name).ipa добавлен в очередь подписи."
                    }
                }
            }.tabItem { Label("Установить", systemImage: "plus.square.fill") }

            // 2. Мои приложения
            NavigationStack {
                List {
                    Section { TunnelStatusBadge(monitor: tunnel) }
                    Section("Установленные (\(apps.count)/3)") {
                        ForEach(apps) { app in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(app.name).font(.headline)
                                    Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("\(app.daysLeft) дн.") {
                                    if let idx = apps.firstIndex(where: { $0.id == app.id }) {
                                        apps[idx].signedDate = Date()
                                        saveApps()
                                        alertMsg = "Подпись \(app.name) продлена на 7 дней."
                                    }
                                }
                                .id(tick)
                                .buttonStyle(.bordered).tint(app.daysLeft <= 2 ? .red : .blue).disabled(!tunnel.isTunnelConnected)
                            }
                        }
                        .onDelete { indexSet in
                            apps.remove(atOffsets: indexSet)
                            saveApps()
                        }
                    }
                }.navigationTitle("Приложения")
            }.tabItem { Label("Приложения", systemImage: "square.stack.3d.up.fill") }

            // 3. Сертификаты и сопряжение
            NavigationStack {
                Form {
                    Section("Туннель") { TunnelStatusBadge(monitor: tunnel) }
                    Section {
                        HStack {
                            Text("Статус пары")
                            Spacer()
                            Label(isPaired ? "Активна" : "Не создана", systemImage: isPaired ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(isPaired ? .green : .orange)
                        }
                        if isIOS27OrNewer {
                            if isWaiting {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(pip.isPiPActive ? "Код в мини-окне PiP:" : "Код для Настроек:").font(.caption).foregroundStyle(.secondary)
                                            Text(pip.pairingCode).font(.system(size: 32, weight: .bold, design: .monospaced)).foregroundStyle(.blue).textSelection(.enabled)
                                        }
                                        Spacer()
                                        Button {
                                            UIPasteboard.general.string = pip.pairingCode
                                            copied = true
                                        } label: {
                                            Label(copied ? "Готово" : "Копия", systemImage: copied ? "checkmark" : "doc.on.doc").font(.caption.bold())
                                        }.buttonStyle(.bordered)
                                    }
                                    Text("Откройте Настройки → Конфиденциальность и безопасность → Режим разработчика → Создать пару с LoopSign.").font(.caption).foregroundStyle(.secondary)
                                    HStack {
                                        Button("Настройки") {
                                            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                                        }.buttonStyle(.borderedProminent)
                                        Button("Готово") { pip.stopPairing(); isWaiting = false; isPaired = true; copied = false }.buttonStyle(.bordered)
                                    }
                                }
                            } else {
                                Button {
                                    let code = String(format: "%06d", Int.random(in: 0...999999))
                                    copied = false; isWaiting = true; pip.startPairing(with: code)
                                } label: {
                                    Label("Создать пару без ПК (iOS 27)", systemImage: "iphone.gen3.radiowaves.left.and.right")
                                }.disabled(!tunnel.isTunnelConnected)
                            }
                        } else {
                            Button { showPairFile = true } label: {
                                Label("Импорт файла пары (.mobiledevicepairing / .plist)", systemImage: "doc.badge.plus")
                            }
                        }
                    } header: {
                        Text("Сопряжение с устройством")
                    } footer: {
                        if !isIOS27OrNewer {
                            Text("На iOS 26 и старше сопряжение через Настройки недоступно. Сгенерируйте файл .mobiledevicepairing или .plist на компьютере (через JitterbugPair / idevicepair) и загрузите сюда.")
                        }
                    }
                    Section("Apple ID (7 дней)") {
                        TextField("Email Apple ID", text: $appleID).textInputAutocapitalization(.never).keyboardType(.emailAddress)
                        Button("Получить сертификат") { alertMsg = "Подключение к Apple ID..." }.disabled(!tunnel.isTunnelConnected || !isPaired || appleID.isEmpty)
                    }
                }.navigationTitle("Сертификаты")
                .fileImporter(isPresented: $showPairFile, allowedContentTypes: [.data, .propertyList]) { res in
                    if case .success = res { isPaired = true }
                }
            }.tabItem { Label("Сертификаты", systemImage: "checkmark.seal.fill") }
        }
        .onAppear { loadApps() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { tick = Date() } }
        .alert("LoopSign", isPresented: Binding(get: { alertMsg != nil }, set: { if !$0 { alertMsg = nil } })) {
            Button("ОК", role: .cancel) {}
        } message: { Text(alertMsg ?? "") }
    }

    private func saveApps() {
        if let data = try? JSONEncoder().encode(apps) {
            UserDefaults.standard.set(data, forKey: "saved_signed_apps")
        }
    }

    private func loadApps() {
        if let data = UserDefaults.standard.data(forKey: "saved_signed_apps"),
           let decoded = try? JSONDecoder().decode([SignedAppItem].self, from: data) {
            apps = decoded
        } else {
            apps = [SignedAppItem(name: "LoopSign", bundleID: "com.loopsign.app", signedDate: Date())]
            saveApps()
        }
    }
}
