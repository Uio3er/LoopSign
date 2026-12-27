import SwiftUI
import Network
import Darwin
import Combine

@MainActor
final class TunnelMonitor: ObservableObject {
    @Published var isTunnelConnected: Bool = false
    @Published var isExternalVPNActive: Bool = false
    
    var statusText: String {
        isTunnelConnected ? "Туннель подключён" : "Туннель отключён"
    }
    
    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.loopsign.tunnelmonitor")
    
    init() {
        startMonitoring()
    }
    
    func startMonitoring() {
        pathMonitor.pathUpdateHandler = { [weak self] _ in
            let state = Self.inspectTunnelInterfaces()
            Task { @MainActor in
                self?.isTunnelConnected = state.isLoopbackActive
                self?.isExternalVPNActive = state.isOtherVPNActive
            }
        }
        pathMonitor.start(queue: monitorQueue)
        
        let initialState = Self.inspectTunnelInterfaces()
        self.isTunnelConnected = initialState.isLoopbackActive
        self.isExternalVPNActive = initialState.isOtherVPNActive
    }
    
    nonisolated private static func inspectTunnelInterfaces() -> (isLoopbackActive: Bool, isOtherVPNActive: Bool) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return (false, false) }
        defer { freeifaddrs(ifaddr) }
        
        var loopbackFound = false
        var otherVPNFound = false
        
        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                let flags = Int32(interface.ifa_flags)
                let isUp = (flags & IFF_UP) == IFF_UP
                let isRunning = (flags & IFF_RUNNING) == IFF_RUNNING
                
                if name.hasPrefix("utun") && isUp && isRunning {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(interface.ifa_addr, socklen_t(interface.ifa_addr.pointee.sa_len),
                                &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
                    let ipAddress = String(cString: hostname)
                    
                    if ipAddress.hasPrefix("10.7.0.") {
                        loopbackFound = true
                    } else {
                        otherVPNFound = true
                    }
                }
            }
        }
        return (loopbackFound, otherVPNFound)
    }
    
    deinit {
        pathMonitor.cancel()
    }
}
