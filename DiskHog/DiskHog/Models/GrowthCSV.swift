import Foundation

enum GrowthCSV {
    /// The overview supplies its sorted matches before applying the display limit.
    static func data(report: SpaceInsightsReport, rows: [SpaceCulprit], timeZone: TimeZone = .current) -> Data {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        let metadata = [
            formatter.string(from: report.current.date),
            report.baseline.map { formatter.string(from: $0.date) } ?? "",
            report.current.analysis?.scope.joined(separator: "、") ?? "",
            report.current.analysis?.metric ?? ""
        ].map(textCell).joined(separator: ",")

        // UTF-8 BOM for Excel. Keep byte counts numeric, including negative deltas.
        var csv = "\u{FEFF}对象,分类,当前占用（字节）,基准占用（字节）,净增减（字节）,当前采集时间,基准采集时间,扫描范围,计量口径\r\n"
        for row in rows {
            let previous = report.baseline == nil ? nil : row.previousSize
            let delta = report.baseline == nil ? nil : row.delta
            csv += [
                textCell(row.name), textCell(row.category.shortTitle), String(row.currentSize),
                previous.map(String.init) ?? "", delta.map(String.init) ?? "", metadata
            ].joined(separator: ",") + "\r\n"
        }
        return Data(csv.utf8)
    }

    private static func textCell(_ value: String) -> String {
        // Quoting alone does not disarm spreadsheet formulas. Guard leading whitespace,
        // controls and full-width operators too, without trimming the original text.
        let needsPrefix = value.unicodeScalars.first.map {
            $0.properties.isWhitespace || CharacterSet.controlCharacters.contains($0)
                || "=+-@＝＋－＠".unicodeScalars.contains($0)
        } ?? false
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"", options: .literal)
        return "\"" + (needsPrefix ? "'" : "") + escaped + "\""
    }
}
