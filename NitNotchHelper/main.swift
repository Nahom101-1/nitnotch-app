//
//  main.swift
//  NitNotchHelper
//

import Foundation

/// Accepts NitNotch's connections and hands each the helper.
final class HelperListener: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: NitNotchHelperProtocol.self)
        connection.exportedObject = NitNotchHelper()
        connection.resume()
        return true
    }
}

let helperListener = HelperListener()
let listener = NSXPCListener.service()
listener.delegate = helperListener
listener.resume()
