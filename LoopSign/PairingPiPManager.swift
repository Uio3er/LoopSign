import SwiftUI
import AVKit
import CoreVideo
import CoreMedia
import UIKit
import Combine

@MainActor
final class PairingPiPManager: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    @Published var pairingCode: String = ""
    @Published var isPiPActive: Bool = false
    @Published var pipFailedFallback: Bool = false
    
    private var pipController: AVPictureInPictureController?
    let displayLayer = AVSampleBufferDisplayLayer()
    
    override init() {
        super.init()
        setupAudioSession()
        setupPiP()
    }
    
    private func setupAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            pipFailedFallback = true
        }
    }
    
    private func setupPiP() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            pipFailedFallback = true
            return
        }
        
        let contentSource = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: displayLayer,
            playbackDelegate: self
        )
        
        pipController = AVPictureInPictureController(contentSource: contentSource)
        pipController?.delegate = self
        pipController?.canStartPictureInPictureAutomaticallyFromInline = true
    }
    
    func startPairing(with code: String) {
        self.pairingCode = code
        self.pipFailedFallback = false
        
        if let sampleBuffer = createSampleBuffer(for: code) {
            displayLayer.flush()
            displayLayer.enqueue(sampleBuffer)
        } else {
            pipFailedFallback = true
            return
        }
        
        if let pip = pipController, !pipFailedFallback {
            pip.startPictureInPicture()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self = self else { return }
                if !self.isPiPActive {
                    self.pipFailedFallback = true
                }
            }
        } else {
            pipFailedFallback = true
        }
    }
    
    func stopPairing() {
        pipController?.stopPictureInPicture()
        isPiPActive = false
        pipFailedFallback = false
    }
    
    private func createSampleBuffer(for code: String) -> CMSampleBuffer? {
        let width = 480
        let height = 220
        var pixelBuffer: CVPixelBuffer?
        let attrs = [
            kCVPixelBufferCGImageCompatibilityKey: kCFBooleanTrue!,
            kCVPixelBufferCGBitmapContextCompatibilityKey: kCFBooleanTrue!
        ] as CFDictionary
        
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32ARGB, attrs, &pixelBuffer) == kCVReturnSuccess,
              let buffer = pixelBuffer else { return nil }
        
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }
        
        UIGraphicsPushContext(context)
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1.0, y: -1.0)
        
        UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0).setFill()
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 20, weight: .medium),
            .foregroundColor: UIColor.lightGray
        ]
        let titleStr = "Код пары LoopSign (iOS 27)" as NSString
        titleStr.draw(at: CGPoint(x: 105, y: 35), withAttributes: titleAttrs)
        
        let codeAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 64, weight: .bold),
            .foregroundColor: UIColor.white
        ]
        let codeStr = code as NSString
        codeStr.draw(at: CGPoint(x: 115, y: 85), withAttributes: codeAttrs)
        UIGraphicsPopContext()
        
        var formatDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescriptionOut: &formatDesc)
        guard let format = formatDesc else { return nil }
        
        var timing = CMSampleTimingInfo(duration: CMTime(value: 600, timescale: 1), presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sampleBuffer)
        return sampleBuffer
    }
    
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPiPActive = true
            self.pipFailedFallback = false
        }
    }
    
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in
            self.isPiPActive = false
            self.pipFailedFallback = true
        }
    }
    
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPiPActive = false
        }
    }
}

extension PairingPiPManager: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {}
    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: CMTime(seconds: 600, preferredTimescale: 1))
    }
    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool { false }
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime) async {}
}
