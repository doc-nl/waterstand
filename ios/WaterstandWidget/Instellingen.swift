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

/// Hoeveel uur de grafiek terugkijkt.
enum Terug: String, AppEnum {
    case standaard, drie, zes, twaalf, vierentwintig

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Uren terug"
    static var caseDisplayRepresentations: [Terug: DisplayRepresentation] = [
        .standaard: "Standaard",
        .drie: "3 uur",
        .zes: "6 uur",
        .twaalf: "12 uur",
        .vierentwintig: "24 uur",
    ]

    /// nil = standaard
    var uren: Int? {
        switch self {
        case .standaard: return nil
        case .drie: return 3
        case .zes: return 6
        case .twaalf: return 12
        case .vierentwintig: return 24
        }
    }
}

/// Hoeveel uur de grafiek vooruitkijkt.
enum Vooruit: String, AppEnum {
    case standaard, zes, twaalf, vierentwintig, achtenveertig

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Uren vooruit"
    static var caseDisplayRepresentations: [Vooruit: DisplayRepresentation] = [
        .standaard: "Standaard",
        .zes: "6 uur",
        .twaalf: "12 uur",
        .vierentwintig: "24 uur",
        .achtenveertig: "48 uur",
    ]

    /// nil = standaard
    var uren: Int? {
        switch self {
        case .standaard: return nil
        case .zes: return 6
        case .twaalf: return 12
        case .vierentwintig: return 24
        case .achtenveertig: return 48
        }
    }
}

/// Oude instelling (t/m 4.0): één bereik voor terug en vooruit samen. Niet meer te kiezen, maar
/// widgets die er al stonden hebben hem nog opgeslagen en houden zo hun bereik. Nieuwe widgets
/// krijgen `.los`. De namen van de keuzes niet veranderen: die staan in de opgeslagen widgets.
enum Bereik: String, AppEnum {
    case los, standaard, drie, zes, twaalf, vierentwintig

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Grafiek"
    static var caseDisplayRepresentations: [Bereik: DisplayRepresentation] = [
        .los: "Standaard",
        .standaard: "Standaard (klein 6 uur, breed 12 uur)",
        .drie: "3 uur terug en vooruit",
        .zes: "6 uur terug en vooruit",
        .twaalf: "12 uur terug en vooruit",
        .vierentwintig: "24 uur terug en vooruit",
    ]

    /// Uren terug en vooruit zolang er bij de widget niets los gekozen is.
    func uren(breed: Bool) -> (terug: Int, vooruit: Int) {
        switch self {
        case .los: return (6, 12)
        case .standaard: return breed ? (12, 12) : (6, 6)
        case .drie: return (3, 3)
        case .zes: return (6, 6)
        case .twaalf: return (12, 12)
        case .vierentwintig: return (24, 24)
        }
    }
}

/// Het tijdvenster van de grafiek zoals ingesteld bij de widget.
struct Venster {
    var terug = Terug.standaard
    var vooruit = Vooruit.standaard
    var oud = Bereik.los

    func uren(breed: Bool) -> (terug: Int, vooruit: Int) {
        let std = oud.uren(breed: breed)
        return (terug.uren ?? std.terug, vooruit.uren ?? std.vooruit)
    }
}

/// Wat elke widget-instelling heeft: een meetpunt, en eventueel het venster van de grafiek.
protocol WaterIntent: WidgetConfigurationIntent {
    var meetpuntCode: String { get }
    var venster: Venster { get }
}

struct MeetpuntIntent: WaterIntent {
    static var title: LocalizedStringResource = "Meetpunt"
    static var description = IntentDescription("Kies het meetpunt van deze widget.")

    @Parameter(title: "Meetpunt")
    var meetpunt: MeetpuntEntity?

    init() {}

    var meetpuntCode: String { meetpunt?.id ?? "" }
    var venster: Venster { Venster() }
}

struct GrafiekIntent: WaterIntent {
    static var title: LocalizedStringResource = "Meetpunt en grafiek"
    static var description = IntentDescription("Kies het meetpunt en hoeveel uur de grafiek terug en vooruit kijkt. Standaard is 6 uur terug en 12 uur vooruit.")

    @Parameter(title: "Meetpunt")
    var meetpunt: MeetpuntEntity?

    @Parameter(title: "Uren terug", default: .standaard)
    var terug: Terug

    @Parameter(title: "Uren vooruit", default: .standaard)
    var vooruit: Vooruit

    /// Oude instelling, zie `Bereik`. Staat niet in `parameterSummary` en is dus niet zichtbaar.
    @Parameter(title: "Grafiek", default: .los)
    var bereik: Bereik

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$meetpunt
            \.$terug
            \.$vooruit
        }
    }

    init() {}

    var meetpuntCode: String { meetpunt?.id ?? "" }
    var venster: Venster { Venster(terug: terug, vooruit: vooruit, oud: bereik) }
}
