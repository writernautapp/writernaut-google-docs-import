import WriternautKit

/// Factory function called by the Writernaut plugin loader via dlsym.
/// Returns an unmanaged pointer to a GoogleDocsImportPlugin instance.
@_cdecl("createWriternautPlugin")
public func createWriternautPlugin() -> UnsafeMutableRawPointer {
    let plugin = GoogleDocsImportPlugin()
    return Unmanaged.passRetained(plugin as AnyObject).toOpaque()
}
