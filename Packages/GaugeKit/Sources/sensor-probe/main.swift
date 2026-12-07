// sensor-probe: developer CLI that dumps SMC keys and HID temperature sensors using
// SystemKit. Same flags and output layout as the smcdump prototype.

import ArgumentParser
import Foundation
import SystemKit

struct SensorProbe: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sensor-probe",
        abstract: "List SMC keys with type, size and value, or HID temperature sensors.")

    @Option(name: .shortAndLong, help: "Only keys starting with PREFIX (e.g. T = temps, F = fans).")
    var prefix: String?

    @Option(name: .shortAndLong, help: "Read a single 4-char key (pad with spaces, e.g. \"flt \").")
    var key: String?

    @Flag(name: .shortAndLong, help: "CSV output (key,type,size,value,hex).")
    var csv = false

    @Flag(name: [.customShort("t"), .long], help: "List HID temperature sensors (Apple Silicon).")
    var hid = false

    @Option(name: .shortAndLong, help: "Repeat every SECONDS (watch mode).")
    var watch: Int?

    func validate() throws {
        if let key, SMCKey(key) == nil {
            throw ValidationError("key must be exactly 4 ASCII characters: '\(key)'")
        }
        if let watch, watch <= 0 { throw ValidationError("watch interval must be positive") }
    }

    func run() throws {
        let smc = hid ? nil : try SMCConnection()
        repeat {
            if let smc { try probe(smc) } else { printHIDSensors() }
            guard let watch else { break }
            fflush(stdout)
            Thread.sleep(forTimeInterval: TimeInterval(watch))
            print("")
        } while true
    }

    private func probe(_ smc: SMCConnection) throws {
        if let key, let smcKey = SMCKey(key) {
            do {
                printValue(try smc.read(smcKey))
            } catch SystemKitError.keyNotFound {
                printError("key '\(key)' not found or unreadable")
                throw ExitCode.failure
            }
        } else {
            try dumpKeys(smc)
        }
    }

    private func dumpKeys(_ smc: SMCConnection) throws {
        let count = try smc.keyCount()
        print(csv ? "key,type,size,value,hex" : "# \(count) SMC keys")
        for index in 0..<count {
            let key: SMCKey
            do {
                key = try smc.key(at: index)
            } catch {
                printError("key at index \(index): \(error)")
                continue
            }
            if let prefix, !key.description.hasPrefix(prefix) { continue }
            do {
                printValue(try smc.read(key))
            } catch {
                if !csv { print("\(key)  (unreadable)") }
            }
        }
    }

    private func printValue(_ value: SMCValue) {
        let hex = value.bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
        let size = value.bytes.count
        let number = value.number
        if csv {
            let decoded = number.map { String(format: "%g", $0) } ?? ""
            print("\(value.key),\(value.type),\(size),\(decoded),\(hex)")
        } else {
            let decoded = number.map { String(format: "%14.4f", $0) } ?? String(repeating: " ", count: 14)
            print("\(value.key)  [\(value.type)] \(String(format: "%2d", size))  \(decoded)   \(hex)")
        }
    }

    private func printHIDSensors() {
        for sensor in HIDSensors.temperatures() {
            let name = sensor.name.padding(toLength: max(32, sensor.name.count), withPad: " ", startingAt: 0)
            print("\(name) \(String(format: "%8.2f", sensor.celsius)) °C")
        }
    }

    private func printError(_ message: String) {
        FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    }
}

SensorProbe.main()
