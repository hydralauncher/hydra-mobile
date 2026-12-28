import Foundation
import MetricKit
import os

/// Crash and hang reports from MetricKit, written to the unified log (`log stream --predicate
/// 'subsystem == "gg.hydralauncher.mobile" && category == "Diagnostics"'`). Nothing is uploaded:
/// crashes reach us through Crashlytics (`CrashReports`). iOS delivers each report at most once a day, after the fact.
nonisolated final class Diagnostics: NSObject, MXMetricManagerSubscriber, Sendable {
    private static let logger = Logger(subsystem: "gg.hydralauncher.mobile", category: "Diagnostics")

    /// Call once at launch.
    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            log(payload)
        }
    }

    private func log(_ payload: MXDiagnosticPayload) {
        let window = "\(payload.timeStampBegin.formatted(.iso8601))–\(payload.timeStampEnd.formatted(.iso8601))"
        let crashes = payload.crashDiagnostics ?? []
        let hangs = payload.hangDiagnostics ?? []
        let cpu = payload.cpuExceptionDiagnostics ?? []
        let disk = payload.diskWriteExceptionDiagnostics ?? []
        let launches = payload.appLaunchDiagnostics ?? []
        Self.logger.notice(
            "Diagnostics \(window, privacy: .public): \(crashes.count) crashes, \(hangs.count) hangs, \(cpu.count) CPU, \(disk.count) disk writes, \(launches.count) slow launches"
        )
        for crash in crashes {
            let reason = [
                crash.exceptionType.map { "exception \($0)" },
                crash.exceptionCode.map { "code \($0)" },
                crash.signal.map { "signal \($0)" },
                crash.terminationReason,
                crash.virtualMemoryRegionInfo,
            ].compactMap(\.self).joined(separator: ", ")
            Self.logger.error("Crash in \(crash.metaData.applicationBuildVersion, privacy: .public): \(reason, privacy: .public)")
            logCallStack(crash.callStackTree)
        }
        for hang in hangs {
            Self.logger.error("Hang of \(hang.hangDuration.description, privacy: .public) in \(hang.metaData.applicationBuildVersion, privacy: .public)")
            logCallStack(hang.callStackTree)
        }
        for exception in cpu {
            Self.logger.warning("CPU exception: \(exception.totalCPUTime.description, privacy: .public) over \(exception.totalSampledTime.description, privacy: .public)")
        }
        for exception in disk {
            Self.logger.warning("Disk write exception: \(exception.totalWritesCaused.description, privacy: .public)")
        }
        for launch in launches {
            Self.logger.warning("Slow launch: \(launch.launchDuration.description, privacy: .public)")
        }
    }

    /// The symbolication input, for `atos` or Xcode's Organizer. It holds addresses, not personal data.
    private func logCallStack(_ tree: MXCallStackTree) {
        let json = String(decoding: tree.jsonRepresentation(), as: UTF8.self)
        Self.logger.debug("Call stacks: \(json, privacy: .public)")
    }
}
