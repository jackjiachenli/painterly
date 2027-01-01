import Foundation

extension Bundle {
    /// Use this rather than `Bundle.module`. When the app is built with the Command Line Tools,
    /// `Bundle.module` doesn't look inside the .app, so it only works on the Mac that built it.
    static let resources: Bundle = {
        let packaged = Bundle.main.url(forResource: "Painterly_Painterly", withExtension: "bundle")
        return packaged.flatMap(Bundle.init(url:)) ?? .module
    }()
}
