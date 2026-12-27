import Foundation

/// Finds a sound by name. The app's sounds ship as FLAC, which holds exactly the same samples as WAV in less than half the
/// space (tools/shrink_assets.py). A .wav is looked for first, so a clip fresh from its tool plays before it's converted.
extension Bundle {
    nonisolated func soundURL(_ name: String) -> URL? {
        for ext in ["wav", "flac", "caf", "m4a"] {
            if let url = url(forResource: name, withExtension: ext) { return url }
        }
        return nil
    }
}
