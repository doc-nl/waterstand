import MapKit
import SwiftUI
import UIKit

/// Kaart met meetpunten om er een te kiezen. Tik op een speld voor naam en water, en dan op
/// Kies. Dichtbij elkaar liggende spelden worden samengevoegd tot een bolletje met het aantal;
/// inzoomen splitst ze weer. Kleur: blauw = Nederland, oranje = Duitsland, geel = België,
/// grijs = alleen een meting, groen met vinkje = het meetpunt dat nu gekozen is.
struct StationMapView: UIViewRepresentable {
    let stations: [Stations.Station]
    let selected: Stations.Station?
    /// Bekende locatie, of nil.
    let home: CLLocationCoordinate2D?
    let subtitle: (Stations.Station) -> String?
    let onPick: (Stations.Station) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.overrideUserInterfaceStyle = .dark
        map.pointOfInterestFilter = .excludingAll
        map.showsUserLocation = home != nil
        map.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: Coordinator.markerID)
        map.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: Coordinator.clusterID)
        let center = selected.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
            ?? home ?? CLLocationCoordinate2D(latitude: 52.1, longitude: 5.3)
        let span = selected != nil || home != nil ? 0.7 : 3.5
        map.setRegion(MKCoordinateRegion(center: center,
                                         span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span * 1.6)),
                      animated: false)
        // Het gekozen meetpunt niet meteen openklappen: dat gaf een half getekend vakje ("gek")
        // op een klein stipje. Het staat groen met een vinkje in het midden van de kaart.
        context.coordinator.update(map)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.update(map)
    }

    final class StationAnnotation: NSObject, MKAnnotation {
        let station: Stations.Station
        let coordinate: CLLocationCoordinate2D
        let title: String?
        let subtitle: String?

        init(_ s: Stations.Station, subtitle: String?) {
            station = s
            coordinate = CLLocationCoordinate2D(latitude: s.lat, longitude: s.lon)
            title = s.naam
            self.subtitle = subtitle
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        static let markerID = "meetpunt"
        static let clusterID = "meetpunten"
        var parent: StationMapView
        private var shownKey = ""
        private var byCode = [String: StationAnnotation]()

        init(_ parent: StationMapView) {
            self.parent = parent
        }

        func annotation(for s: Stations.Station) -> StationAnnotation? { byCode[s.code] }

        /// Spelden alleen vervangen als de lijst of de keuze echt veranderd is (zoeken, land aan/uit).
        func update(_ map: MKMapView) {
            let key = (parent.selected?.code ?? "-") + "|" + parent.stations.map(\.code).joined(separator: ",")
            if key == shownKey { return }
            shownKey = key
            map.removeAnnotations(Array(byCode.values))
            byCode = [:]
            for s in parent.stations { byCode[s.code] = StationAnnotation(s, subtitle: parent.subtitle(s)) }
            map.addAnnotations(Array(byCode.values))
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let cluster = annotation as? MKClusterAnnotation {
                let v = mapView.dequeueReusableAnnotationView(withIdentifier: Coordinator.clusterID, for: cluster)
                if let m = v as? MKMarkerAnnotationView {
                    m.markerTintColor = .systemGray
                    m.glyphText = "\(cluster.memberAnnotations.count)"
                    m.glyphImage = nil
                    m.canShowCallout = false
                }
                return v
            }
            guard let a = annotation as? StationAnnotation else { return nil }  // eigen locatie: standaard
            let v = mapView.dequeueReusableAnnotationView(withIdentifier: Coordinator.markerID, for: a)
            guard let m = v as? MKMarkerAnnotationView else { return v }
            let s = a.station
            let isSelected = s === parent.selected
            m.clusteringIdentifier = isSelected ? nil : Coordinator.markerID
            m.markerTintColor = isSelected ? .systemGreen
                : !s.full ? .systemGray
                : s.land == .de ? .systemOrange : s.land == .be ? .systemYellow : UIColor(Theme.meas)
            m.glyphImage = UIImage(systemName: isSelected ? "checkmark" : "water.waves")
            m.glyphText = nil
            m.displayPriority = isSelected ? .required : s.full ? .defaultHigh : .defaultLow
            m.canShowCallout = true
            if isSelected {
                m.rightCalloutAccessoryView = nil  // al gekozen: alleen naam en water
            } else {
                let kies = UIButton(type: .system)
                kies.setTitle(L("Kies"), for: .normal)
                kies.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
                kies.sizeToFit()
                m.rightCalloutAccessoryView = kies
            }
            return m
        }

        func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView,
                     calloutAccessoryControlTapped control: UIControl) {
            guard let a = view.annotation as? StationAnnotation else { return }
            parent.onPick(a.station)
        }
    }
}
