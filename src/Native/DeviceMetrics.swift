import Foundation
import MetricKit

/// iOS's own launch, hang and crash reports (MetricKit), summarized into Diagnostics so
/// a bug report carries real numbers. iOS delivers them about once a day; nothing leaves
/// the device unless the user shares Diagnostics.
final class DeviceMetrics: NSObject, MXMetricManagerSubscriber {
    static let shared = DeviceMetrics()

    func start() {
        MXMetricManager.shared.add(self)
        // The last reports again, so Diagnostics shows them in every session, not only
        // the one they arrived in (the log is kept in memory only).
        record(MXMetricManager.shared.pastPayloads)
        record(MXMetricManager.shared.pastDiagnosticPayloads)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        record(payloads)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        record(payloads)
    }

    private func record(_ payloads: [MXMetricPayload]) {
        for payload in payloads {
            var parts: [String] = []
            if let launch = payload.applicationLaunchMetrics {
                if let summary = Self.summary(launch.histogrammedTimeToFirstDraw) {
                    parts.append("launch to first frame \(summary)")
                }
                if let summary = Self.summary(launch.histogrammedApplicationResumeTime) {
                    parts.append("resume \(summary)")
                }
            }
            if let hangs = payload.applicationResponsivenessMetrics,
               let summary = Self.summary(hangs.histogrammedApplicationHangTime) {
                parts.append("hangs \(summary)")
            }
            guard !parts.isEmpty else { continue }
            DiagnosticsLog.record("metrics", "\(Self.period(payload.timeStampBegin, payload.timeStampEnd)): \(parts.joined(separator: "; "))")
        }
    }

    private func record(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            var parts: [String] = []
            if let hangs = payload.hangDiagnostics, !hangs.isEmpty {
                let longest = hangs.map { $0.hangDuration.converted(to: .milliseconds).value }.max() ?? 0
                parts.append("\(hangs.count) hang report(s), longest \(Int(longest)) ms")
            }
            if let crashes = payload.crashDiagnostics, !crashes.isEmpty {
                let kinds = crashes.map { crash in
                    [crash.exceptionType.map { "exception \($0)" }, crash.signal.map { "signal \($0)" }]
                        .compactMap { $0 }.joined(separator: ", ")
                }
                parts.append("\(crashes.count) crash(es): \(kinds.joined(separator: "; "))")
            }
            guard !parts.isEmpty else { continue }
            DiagnosticsLog.record("metrics", "\(Self.period(payload.timeStampBegin, payload.timeStampEnd)): \(parts.joined(separator: "; "))")
        }
    }

    /// "avg 820 ms over 12" from a duration histogram, using each bucket's midpoint.
    static func summary(_ histogram: MXHistogram<UnitDuration>) -> String? {
        var total = 0
        var weighted = 0.0
        for case let bucket as MXHistogramBucket<UnitDuration> in histogram.bucketEnumerator {
            let start = bucket.bucketStart.converted(to: .milliseconds).value
            let end = bucket.bucketEnd.converted(to: .milliseconds).value
            total += bucket.bucketCount
            weighted += (start + end) / 2 * Double(bucket.bucketCount)
        }
        guard total > 0 else { return nil }
        return "avg \(Int((weighted / Double(total)).rounded())) ms over \(total)"
    }

    private static func period(_ begin: Date, _ end: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return "\(formatter.string(from: begin))–\(formatter.string(from: end))"
    }
}
