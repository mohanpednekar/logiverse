import Foundation

/// Native builds use SwiftPM's bundle. Browser WASI builds embed the exact same
/// resource bytes at build time because browser WASI has no native app bundle.
func bundledPuzzleResource(_ name: String) -> Data? {
#if os(WASI)
    return wasiBundledResource(name)
#else
    guard let url = Bundle.module.url(forResource: name, withExtension: "json") else { return nil }
    return try? Data(contentsOf: url)
#endif
}
