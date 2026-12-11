import AppIntents
import WidgetKit

/// Meetpunt in de instellingen van een widget. Lege code = automatisch (dichtstbijzijnde).
struct MeetpuntEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Meetpunt"
    static var defaultQuery = MeetpuntQuery()

    let id: String
    let naam: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(naam)") }

    static var automatisch: MeetpuntEntity { MeetpuntEntity(id: "", naam: L("Automatisch (dichtstbij)")) }

    init(id: String, naam: String) {
        self.id = id
        self.naam = naam
    }

    init(_ st: Stations.Station) {
        self.init(id: st.code, naam: st.naam)
    }
}

struct MeetpuntQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [MeetpuntEntity] {
        identifiers.compactMap { id in
            id.isEmpty ? MeetpuntEntity.automatisch : Stations.find(id).map(MeetpuntEntity.init)
        }
    }

    func entities(matching string: String) async throws -> [MeetpuntEntity] {
        let q = string.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return try await suggestedEntities() }
        return Stations.all
            .filter { $0.naam.localizedCaseInsensitiveContains(q) || $0.code.localizedCaseInsensitiveContains(q) }
            .sorted { $0.naam.localizedCompare($1.naam) == .orderedAscending }
            .map(MeetpuntEntity.init)
    }

    /// Automatisch bovenaan, daarna de meetpunten met verwachting of astronomisch getij op naam.
    func suggestedEntities() async throws -> [MeetpuntEntity] {
        [MeetpuntEntity.automatisch] + Stations.all
            .filter { $0.full }
            .sorted { $0.naam.localizedCompare($1.naam) == .orderedAscending }
            .map(MeetpuntEntity.init)
    }

    func defaultResult() async -> MeetpuntEntity? { MeetpuntEntity.automatisch }
}

/// Hoe ver de grafiek terug en vooruit kijkt.
enum Bereik: String, AppEnum {
    case standaard, drie, zes, twaalf, vierentwintig

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Grafiek"
    static var caseDisplayRepresentations: [Bereik: DisplayRepresentation] = [
        .standaard: "Standaard (klein 6 uur, breed 12 uur)",
        .drie: "3 uur terug en vooruit",
        .zes: "6 uur terug en vooruit",
        .twaalf: "12 uur terug en vooruit",
        .vierentwintig: "24 uur terug en vooruit",
    ]

    func uren(standaard: Int) -> Int {
        switch self {
        case .standaard: return standaard
        case .drie: return 3
        case .zes: return 6
        case .twaalf: return 12
        case .vierentwintig: return 24
        }
    }
}

/// Wat elke widget-instelling heeft: een meetpunt, en eventueel het bereik van de grafiek.
protocol WaterIntent: WidgetConfigurationIntent {
    var meetpuntCode: String { get }
    var bereikKeuze: Bereik { get }
}

struct MeetpuntIntent: WaterIntent {
    static var title: LocalizedStringResource = "Meetpunt"
    static var description = IntentDescription("Kies het meetpunt van deze widget.")

    @Parameter(title: "Meetpunt")
    var meetpunt: MeetpuntEntity?

    init() {}

    var meetpuntCode: String { meetpunt?.id ?? "" }
    var bereikKeuze: Bereik { .standaard }
}

struct GrafiekIntent: WaterIntent {
    static var title: LocalizedStringResource = "Meetpunt en grafiek"
    static var description = IntentDescription("Kies het meetpunt en hoe ver de grafiek terug en vooruit kijkt.")

    @Parameter(title: "Meetpunt")
    var meetpunt: MeetpuntEntity?

    @Parameter(title: "Grafiek", default: .standaard)
    var bereik: Bereik

    init() {}

    var meetpuntCode: String { meetpunt?.id ?? "" }
    var bereikKeuze: Bereik { bereik }
}
