import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum LocalTunnelApp: String, CaseIterable, Identifiable {
    case stosVPN = "StosVPN"
    case localDevVPN = "LocalDevVPN"
    case wireGuard = "WireGuard"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .stosVPN: return "shield.lefthalf.filled"
        case .localDevVPN: return "hammer.circle.fill"
        case .wireGuard: return "network.badge.shield.half.filled"
        }
    }
    
    var urlScheme: String {
        switch self {
        case .stosVPN: return "stosvpn://"
        case .localDevVPN: return "localdevvpn://"
        case .wireGuard: return "wireguard://"
        }
    }
}

struct TunnelStatusBadge: View {
    @ObservedObject var monitor: TunnelMonitor
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(monitor.isTunnelConnected ? Color.green : Color.red)
                .frame(width: 10, height: 10)
            
            Text(monitor.statusText)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(monitor.isTunnelConnected ? .green : .red)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background((monitor.isTunnelConnected ? Color.green : Color.red).opacity(0.12))
        .clipShape(Capsule())
    }
}

struct TunnelQuickSetupView: View {
    @ObservedObject var monitor: TunnelMonitor
    @State private var showConfPicker = false
    @State private var showShareSheet = false
    @State private var selectedConfURL: URL?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TunnelStatusBadge(monitor: monitor)
                Spacer()
            }
            
            if !monitor.isTunnelConnected {
                if monitor.isExternalVPNActive {
                    Text("Обнаружен обычный VPN для обхода блокировок — он не подходит. Переключитесь на локальный туннель:")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    Text("Включите один из локальных туннелей для работы с iOS:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                // Быстрый запуск приложений туннелей
                HStack(spacing: 8) {
                    Button {
                        openTunnelApp(.stosVPN)
                    } label: {
                        Label("StosVPN", systemImage: LocalTunnelApp.stosVPN.icon)
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    
                    Button {
                        openTunnelApp(.localDevVPN)
                    } label: {
                        Label("LocalDevVPN", systemImage: LocalTunnelApp.localDevVPN.icon)
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    
                    Button {
                        openTunnelApp(.wireGuard)
                    } label: {
                        Label("WireGuard", systemImage: LocalTunnelApp.wireGuard.icon)
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                
                // Кнопки для получения и импорта официального Loopback.conf
                HStack(spacing: 8) {
                    Link(destination: URL(string: "https://sideinstaller.net")!) {
                        Label("Скачать Loopback.conf", systemImage: "arrow.down.circle")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    
                    Button {
                        showConfPicker = true
                    } label: {
                        Label("Импорт .conf", systemImage: "square.and.arrow.up")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .fileImporter(isPresented: $showConfPicker, allowedContentTypes: [.data]) { result in
            if case .success(let url) = result {
                self.selectedConfURL = url
                self.showShareSheet = true
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let url = selectedConfURL {
                ShareSheet(items: [url])
            }
        }
    }
    
    private func openTunnelApp(_ app: LocalTunnelApp) {
        if let url = URL(string: app.urlScheme), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
