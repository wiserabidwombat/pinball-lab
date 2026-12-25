// The Naturalist alone in a Mac window the size of an iPhone, to look at its screens without a Simulator.
//   Nat -natSnap out.jpg [-natScreen menu|play|pause|over|journal|creature|goals|guide] [-natWait 3] [-natTall 9000]
import SwiftUI
import SpriteKit
struct TableSKView: UIViewRepresentable {
    let scene: SKScene; let preferredFramesPerSecond: Int
    func makeUIView(context: Context) -> SKView { let v = SKView(); v.preferredFramesPerSecond = preferredFramesPerSecond; v.presentScene(scene); return v }
    func updateUIView(_ v: SKView, context: Context) {}
}
@main struct NatApp: App {
    var body: some Scene { WindowGroup { root.frame(width: NatSnap.size.width, height: NatSnap.size.height).onAppear {
        for case let s as UIWindowScene in UIApplication.shared.connectedScenes { s.sizeRestrictions?.minimumSize = NatSnap.size; s.sizeRestrictions?.maximumSize = NatSnap.size; s.titlebar?.titleVisibility = .hidden; s.titlebar?.toolbar = nil }
        let d = UserDefaults.standard
        guard let f = d.string(forKey: "natSnap") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (d.object(forKey: "natWait") == nil ? 2.5 : d.double(forKey: "natWait"))) {
            let ws = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            guard let w = ws.first else { exit(1) }
            let tall = d.double(forKey: "natTall")
            if tall > 0, let v = NatSnap.view() {
                let h = UIHostingController(rootView: v); h.view.frame = CGRect(x: 0, y: 0, width: 440, height: tall); w.addSubview(h.view)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    let fm = UIGraphicsImageRendererFormat(); fm.scale = 1.5
                    let img = UIGraphicsImageRenderer(bounds: h.view.bounds, format: fm).image { _ in h.view.drawHierarchy(in: h.view.bounds, afterScreenUpdates: true) }
                    try? img.jpegData(compressionQuality: 0.85)?.write(to: URL(fileURLWithPath: f)); exit(0)
                }
                return
            }
            let img = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in for q in ws { q.drawHierarchy(in: q.bounds, afterScreenUpdates: true) } }
            try? img.jpegData(compressionQuality: 0.9)?.write(to: URL(fileURLWithPath: f)); exit(0)
        }
    } } }
    @ViewBuilder private var root: some View { if let v = NatSnap.view() { v } else { NatTableView() } }
}
enum NatSnap {
    static let size = CGSize(width: UserDefaults.standard.object(forKey: "natW") == nil ? 440 : UserDefaults.standard.double(forKey: "natW"), height: UserDefaults.standard.object(forKey: "natH") == nil ? 956 : UserDefaults.standard.double(forKey: "natH"))
    static func view() -> AnyView? {
        let j = FieldJournal(saves: false)
        for c in j.roster.filter({ $0.rarity < 3 && $0.id != "fogOwl" }) + j.roster.filter({ $0.id == "geodeBear" }) { j.record(c) }
        _ = j.complete(.ten); _ = j.complete(.pond); j.toggleCompanion(j.creature("lanternFrog")!); j.toggleCompanion(j.creature("compassHare")!)
        switch UserDefaults.standard.string(forKey: "natScreen") {
        case "journal": return AnyView(NatJournalView(journal: j))
        case "creature": return AnyView(NatJournalView(journal: j, startOn: .habitat(.cave), detail: j.creature("geodeBear")))
        case "goals": return AnyView(NatJournalView(journal: j, startOn: .research))
        case "guide": return AnyView(NatGuideView())
        default: return nil
        }
    }
}
