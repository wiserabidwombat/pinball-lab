// Window Seat alone in a Mac window the size of an iPhone, to look at its menus without a Simulator.
import SwiftUI
import SpriteKit
struct LabStat { let label: String, value: String }
struct LabNote { let title: String, detail: String }
final class HeadlessLabView: UIView { init(scene: SKScene) { super.init(frame: .zero) }; required init?(coder: NSCoder) { fatalError() } }
@main struct WsApp: App {
    var body: some Scene { WindowGroup { WsTableView().frame(width: 440, height: 956).onAppear {
        for case let s as UIWindowScene in UIApplication.shared.connectedScenes { s.sizeRestrictions?.minimumSize = CGSize(width: 440, height: 956); s.sizeRestrictions?.maximumSize = CGSize(width: 440, height: 956); s.titlebar?.titleVisibility = .hidden; s.titlebar?.toolbar = nil }
        if let f = UserDefaults.standard.string(forKey: "wsSnap") {
            DispatchQueue.main.asyncAfter(deadline: .now() + (UserDefaults.standard.object(forKey: "wsWait") == nil ? 3 : UserDefaults.standard.double(forKey: "wsWait"))) {
                let ws = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
                print("windows", ws.map(\.bounds), WsHostView.pace)
                guard let w = ws.first else { exit(1) }
                if WsRobot.mode == "guide" {
                    let h = UIHostingController(rootView: WsGuideView()); h.view.frame = CGRect(x: 0, y: 0, width: 440, height: 9000); w.addSubview(h.view)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        let fm = UIGraphicsImageRendererFormat(); fm.scale = 1.5
                        let img = UIGraphicsImageRenderer(bounds: h.view.bounds, format: fm).image { _ in h.view.drawHierarchy(in: h.view.bounds, afterScreenUpdates: true) }
                        try? img.jpegData(compressionQuality: 0.85)?.write(to: URL(fileURLWithPath: f)); exit(0)
                    }
                    return
                }
                let img = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in for q in ws { q.drawHierarchy(in: q.bounds, afterScreenUpdates: true) } }
                try? img.jpegData(compressionQuality: 0.9)?.write(to: URL(fileURLWithPath: f)); exit(0)
            }
        } } } }
}
