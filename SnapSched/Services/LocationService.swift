import MapKit

/// The result of a location lookup: formatted display text plus map coordinates.
struct ResolvedLocation {
    /// "Place Name\nStreet, City, State ZIP, Country"
    let displayText: String
    /// Map coordinates for EKStructuredLocation.
    let coordinate: CLLocationCoordinate2D
}

/// Resolves a place name or partial address to a full postal address + coordinates
/// using Apple Maps (MKLocalSearch).
struct LocationService {

    static func resolveAddress(for query: String) async -> ResolvedLocation? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query

        guard let response = try? await MKLocalSearch(request: request).start(),
              let item = response.mapItems.first,
              let address = formatted(item.placemark)
        else { return nil }

        return ResolvedLocation(
            displayText: address,
            coordinate: item.placemark.coordinate
        )
    }

    /// Builds "street, city, state ZIP, country" from a placemark.
    static func formatted(_ placemark: MKPlacemark) -> String? {
        var parts: [String] = []

        if let number = placemark.subThoroughfare,
           let street = placemark.thoroughfare {
            parts.append("\(number) \(street)")
        } else if let street = placemark.thoroughfare {
            parts.append(street)
        }

        if let city = placemark.locality { parts.append(city) }

        // State and ZIP share one segment — no comma between them.
        let state = placemark.administrativeArea
        let zip   = placemark.postalCode
        switch (state, zip) {
        case (let s?, let z?): parts.append("\(s) \(z)")
        case (let s?, nil):    parts.append(s)
        case (nil,    let z?): parts.append(z)
        default: break
        }

        if let country = placemark.country { parts.append(country) }

        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
