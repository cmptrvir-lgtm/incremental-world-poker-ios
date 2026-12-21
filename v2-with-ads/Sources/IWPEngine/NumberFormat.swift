import Foundation

public enum NumberFormat {
    private static func group(_ v: Int64) -> String {
        let neg = v < 0
        var digits = String(v.magnitude)
        var out = ""
        while digits.count > 3 {
            out = "," + digits.suffix(3) + out
            digits = String(digits.dropLast(3))
        }
        return (neg ? "-" : "") + digits + out
    }

    private static func f(_ v: Double, _ places: Int, _ suffix: String) -> String {
        let p = pow(10.0, Double(places))
        let r = (v * p).rounded() / p
        var s = String(r)
        // Fixed decimal places, no locale dependence.
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        let intPart = String(parts[0])
        var frac = parts.count > 1 ? String(parts[1]) : ""
        while frac.count < places { frac += "0" }
        frac = String(frac.prefix(places))
        s = places > 0 ? intPart + "." + frac : intPart
        return s + suffix
    }

    public static func fmt(_ value: Int64) -> String { fmt(Double(value), exactInt: value) }

    public static func fmt(_ value: Double) -> String { fmt(value, exactInt: nil) }

    private static func fmt(_ value: Double, exactInt: Int64?) -> String {
        guard value.isFinite else { return "-" }
        let a = abs(value)
        if a >= 1e12 { return f(value / 1e12, 2, "T") }
        if a >= 1e9 { return f(value / 1e9, 2, "B") }
        if a >= 1e6 { return f(value / 1e6, 2, "M") }
        if a >= 1e4 { return f(value / 1e3, 1, "K") }
        return group(exactInt ?? Int64(value))
    }

    public static func fmtMult(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return "×" + f(rounded, 1, "") }
        return "×" + f(rounded, 2, "")
    }
}
