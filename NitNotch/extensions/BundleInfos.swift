//
//  BundleInfos.swift
//  NitNotch
//

import Foundation

extension Bundle {
    /// "1.2.0".
    var releaseVersionNumber: String? { infoDictionary?["CFBundleShortVersionString"] as? String }
    /// The build number.
    var buildVersionNumber: String? { infoDictionary?["CFBundleVersion"] as? String }
}
