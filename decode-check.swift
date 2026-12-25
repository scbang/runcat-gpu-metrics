import Foundation
struct CustomMetric: Codable { var title: String; var formattedValue: String; var normalizedValue: Double? }
struct CustomMetricsSnapshot: Codable {
    var title: String; var symbol: String?; var metricsBarValue: String?
    var metrics: [CustomMetric]; var lastUpdatedDate: Date
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let data = try Data(contentsOf: url)
let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601
let snap = try decoder.decode(CustomMetricsSnapshot.self, from: data)
print("Foundation JSONDecoder OK — bytes=\(data.count) title=\(snap.title) bar=\(snap.metricsBarValue ?? "-") rows=\(snap.metrics.count) date=\(snap.lastUpdatedDate)")
