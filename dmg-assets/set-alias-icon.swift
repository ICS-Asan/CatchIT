import AppKit
import Foundation

guard CommandLine.arguments.count >= 3 else {
    print("usage: set-alias-icon.swift <icns-path> <alias-path>")
    exit(1)
}

let iconPath = CommandLine.arguments[1]
let target = CommandLine.arguments[2]

guard let icon = NSImage(contentsOfFile: iconPath) else {
    print("icon load failed at \(iconPath)")
    exit(1)
}

let ok = NSWorkspace.shared.setIcon(icon, forFile: target, options: [])
print("setIcon \(target): \(ok)")
exit(ok ? 0 : 1)
