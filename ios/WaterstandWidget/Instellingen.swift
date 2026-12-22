import AppIntents
import WidgetKit

/// Meetpunt in de instellingen van een widget. Lege code = automatisch (dichtstbijzijnde).
struct MeetpuntEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Meetpunt"
    static var defaultQuery = MeetpuntQuery()

    let id: String
    let naam: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(naam)") }

    /// In de taal van het toestel, net als de rest van het instelscherm van iOS.
    static var automatisch: MeetpuntEntity {
        MeetpuntEntity(id: "", naam: Taal.toestel.vertaal("Automatisch (dichtstbij)"))
    }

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

/// Hoeveel uur de grafiek terugkijkt. De namen van de keuzes niet veranderen: die staan in de
/// opgeslagen widgets. T/m 4.5 bestond ook "standaard"; zo'n widget valt terug op de default.
enum Terug: String, AppEnum {
    case drie, zes, twaalf, vierentwintig

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Uren terug"
    static var caseDisplayRepresentations: [Terug: DisplayRepresentation] = [
        .drie: "3 uur",
        .zes: "6 uur",
        .twaalf: "12 uur",
        .vierentwintig: "24 uur",
    ]

    var uren: Int {
        switch self {
        case .drie: return 3
        case .zes: return 6
        case .twaalf: return 12
        case .vierentwintig: return 24
        }
    }
}

/// Hoeveel uur de grafiek vooruitkijkt. Zie `Terug` voor de namen van de keuzes.
enum Vooruit: String, AppEnum {
    case zes, twaalf, vierentwintig, achtenveertig

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Uren vooruit"
    static var caseDisplayRepresentations: [Vooruit: DisplayRepresentation] = [
        .zes: "6 uur",
        .twaalf: "12 uur",
        .vierentwintig: "24 uur",
        .achtenveertig: "48 uur",
    ]

    var uren: Int {
        switch self {
        case .zes: return 6
        case .twaalf: return 12
        case .vierentwintig: return 24
        case .achtenveertig: return 48
        }
    }
}

/// Het tijdvenster van de grafiek zoals ingesteld bij de widget.
struct Venster {
    var terug = Terug.zes
    var vooruit = Vooruit.twaalf

    var uren: (terug: Int, vooruit: Int) { (terug.uren, vooruit.uren) }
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
    static var description = IntentDescription("Kies het meetpunt en hoeveel uur de grafiek terug en vooruit kijkt.")

    @Parameter(title: "Meetpunt")
    var meetpunt: MeetpuntEntity?

    @Parameter(title: "Uren terug", default: .zes)
    var terug: Terug

    @Parameter(title: "Uren vooruit", default: .twaalf)
    var vooruit: Vooruit

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$meetpunt
            \.$terug
            \.$vooruit
        }
    }

    init() {}

    var meetpuntCode: String { meetpunt?.id ?? "" }
    var venster: Venster { Venster(terug: terug, vooruit: vooruit) }
}
