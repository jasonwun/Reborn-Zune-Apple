import AppKit
import CoreGraphics
import ScreenCaptureKit
import CoreMedia
import ImageIO
import Foundation
final class Observer: NSObject, SCStreamOutput, @unchecked Sendable {
 let dest:String
 var frames:[(Double,CGImage)] = []
 init(_ dest:String){self.dest=dest}
 func stream(_ stream:SCStream,didOutputSampleBuffer sb: CMSampleBuffer,of type:SCStreamOutputType){
 guard let b=sb.imageBuffer,let att=(CMSampleBufferGetSampleAttachmentsArray(sb,createIfNecessary:false) as? [[SCStreamFrameInfo:Any]])?.first, let st=att[.status] as? Int, st==0 else{return}
 CVPixelBufferLockBaseAddress(b,.readOnly)
 defer{CVPixelBufferUnlockBaseAddress(b,.readOnly)}
 let h=CVPixelBufferGetHeight(b), stride=CVPixelBufferGetBytesPerRow(b)
 let data=Data(bytes:CVPixelBufferGetBaseAddress(b)!,count:h*stride)
 let im=CGImage(width:CVPixelBufferGetWidth(b),height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:stride,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:[.byteOrder32Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue)],provider:CGDataProvider(data:data as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
 frames.append((sb.presentationTimeStamp.seconds,im))
 if frames.count==1 {FileManager.default.createFile(atPath:dest+".ready",contents:nil)}
 }
}
@main struct Capture {
 static func main() async throws {
 NSApplication.shared.setActivationPolicy(.prohibited)
 let args=CommandLine.arguments
 let obs=Observer(args[2])
 let content=try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
 guard let win=content.windows.first(where:{$0.windowID==UInt32(args[1]) && $0.owningApplication?.processID==Int32(args[3])}) else{return}
 let config=SCStreamConfiguration()
 config.showsCursor=false
 config.ignoreShadowsSingleWindow=true
 config.width=Int(win.frame.width)*2; config.height=Int(win.frame.height)*2
 config.minimumFrameInterval=CMTime(value:1,timescale:40)
 config.pixelFormat=kCVPixelFormatType_32BGRA
 let stream=SCStream(filter:SCContentFilter(desktopIndependentWindow:win),configuration:config,delegate:nil)
 let queue=DispatchQueue(label:"frames")
 try stream.addStreamOutput(obs,type:.screen,sampleHandlerQueue:queue)
 try await stream.startCapture()
 try await Task.sleep(for:.seconds(1.65))
 try await stream.stopCapture()
 queue.sync{}
 for (i,frame) in obs.frames.enumerated(){
 let f=String(format:"%@.%03d.png",args[2],i)
 print(f,Int(((frame.0-obs.frames[0].0)*1000).rounded()),frame.1.width,frame.1.height)
 let dst=CGImageDestinationCreateWithURL(URL(fileURLWithPath:f) as CFURL,"public.png" as CFString,1,nil)!
 CGImageDestinationAddImage(dst,frame.1,nil); CGImageDestinationFinalize(dst)
 }
 }
}
