import Foundation

struct ProductDraft: Equatable {
    var title: String
    var brand: String
    var description: String
    var price: String
    var currency: String

    init(_ product: Product, locale: Locale = .current) {
        title = product.title ?? ""
        brand = product.brand ?? ""
        description = product.description ?? ""
        price = product.price.map { Self.format(price: $0, locale: locale) } ?? ""
        currency = product.currency
    }

    subscript(field: OverridableField) -> String {
        get {
            switch field {
            case .title: title
            case .brand: brand
            case .description: description
            case .price: price
            case .currency: currency
            }
        }
        set {
            switch field {
            case .title: title = newValue
            case .brand: brand = newValue
            case .description: description = newValue
            case .price: price = newValue
            case .currency: currency = newValue
            }
        }
    }

    func errors(locale: Locale = .current) -> [OverridableField: String] {
        var errors: [OverridableField: String] = [:]
        for (field, limit) in [(OverridableField.title, 300), (.brand, 120), (.description, 5000)]
        where self[field].trimmed.utf16.count > limit {
            errors[field] = "\(field.rawValue.capitalized) can be up to \(limit) characters."
        }
        if !price.trimmed.isEmpty, Self.parse(price: price, locale: locale) == nil {
            errors[.price] = "Enter a valid price"
        }
        if currency.trimmed.uppercased().wholeMatch(of: /[A-Z]{3}/) == nil {
            errors[.currency] = "3-letter code (e.g. USD)"
        }
        return errors
    }

    func patch(from baseline: ProductDraft, locale: Locale = .current) -> ProductPatch {
        var patch = ProductPatch()
        for field in [OverridableField.title, .brand, .description]
        where self[field].trimmed != baseline[field].trimmed {
            let value = self[field].trimmed
            patch.changes[field] = value.isEmpty ? .null : .string(value)
        }
        if price.trimmed != baseline.price.trimmed {
            patch.changes[.price] = JSONValue(Self.parse(price: price, locale: locale))
        }
        if currency.trimmed.uppercased() != baseline.currency.trimmed.uppercased() {
            patch.changes[.currency] = .string(currency.trimmed.uppercased())
        }
        return patch
    }

    static func parse(price: String, locale: Locale) -> Double? {
        let decimal = locale.decimalSeparator ?? "."
        let grouping = locale.groupingSeparator ?? ","
        let parts = price.trimmed.components(separatedBy: decimal)
        guard parts.count <= 2 else { return nil }

        let groups = parts[0].components(separatedBy: grouping)
        let isGrouped = groups.count > 1
        if isGrouped {
            guard (1...3).contains(groups[0].count), groups.dropFirst().allSatisfy({ $0.count == 3 }) else {
                return nil
            }
        }
        let whole = groups.joined()
        let fraction = parts.count == 2 ? parts[1] : ""
        let digits = whole + fraction
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Double("\(whole.isEmpty ? "0" : whole).\(fraction.isEmpty ? "0" : fraction)")
    }

    private static func format(price: Double, locale: Locale) -> String {
        price.formatted(
            .number.grouping(.never).precision(.fractionLength(0...4))
                .locale(Locale(identifier: "en_US_POSIX"))
        ).replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

func productURL(from input: String) -> String? {
    let trimmed = input.trimmed
    guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
    let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
    guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(),
          ["http", "https"].contains(scheme), url.host()?.contains(".") == true
    else { return nil }
    return url.absoluteString
}
