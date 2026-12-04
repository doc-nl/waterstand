import SwiftUI

/// Instellingen: meetpunt, venster van de grafiek, alarm, scherm aan, meetpunten met alleen een
/// meting, en onderaan versie, maker, licentie en bron.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    NavigationLink {
                        StationPickerView(standalone: false)
                    } label: {
                        VStack(spacing: 4) {
                            Text(model.station?.naam ?? "Meetpunt kiezen")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(Theme.text)
                            Text(model.autoStation
                                 ? (model.hasHome ? "automatisch, dichtstbij" : "automatisch, locatie onbekend")
                                 : "zelf gekozen \(Format.dot) tik om te wijzigen")
                                .font(.system(size: 14))
                                .foregroundColor(Theme.dim)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)
                        .background(RoundedRectangle(cornerRadius: 24).fill(Theme.btn))
                    }
                    .buttonStyle(.plain)

                    StepperRow(name: "Uren terug", value: "\(model.hoursBack)") {
                        model.setWindow(model.hoursBack + $0, model.hoursAhead)
                    }
                    StepperRow(name: "Uren vooruit", value: "\(model.hoursAhead)") {
                        model.setWindow(model.hoursBack, model.hoursAhead + $0)
                    }
                    StepperRow(name: "Alarm", value: model.warnLabel) { model.stepWarn($0) }
                    Text(model.warnSub)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.dim)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)

                    Toggle(isOn: Binding(get: { model.keepOn }, set: { model.keepOn = $0 })) {
                        Text("Scherm aan laten").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small("Handig als vaste waterstandsklok aan de lader")

                    Toggle(isOn: Binding(get: { model.showBare }, set: { model.showBare = $0 })) {
                        Text("Meetpunten met alleen een meting").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small("\(Stations.all.filter { !$0.full }.count) extra meetpunten op meren, kanalen en bij sluizen, zonder verwachting of getij")

                    small("Grafiek: knijp met twee vingers om te zoomen, sleep om terug of vooruit te kijken, dubbeltik om terug te gaan naar nu. Tik op de maan voor zon en maan.")
                        .padding(.top, 16)

                    NavigationLink {
                        ChangelogView()
                    } label: {
                        Text("Wat is er nieuw")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Theme.meas)
                    }
                    .padding(.top, 16)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Waterstand \(model.versionName)")
                        Text("Gemaakt door \(AppModel.maker), met Claude (Claude Opus 5.5, Anthropic)")
                        Text("Vrije software onder de GPL-3.0-licentie")
                        Text("Gegevens: Rijkswaterstaat Waterwebservices")
                        Link(AppModel.repoURL.absoluteString.replacingOccurrences(of: "https://", with: ""),
                             destination: AppModel.repoURL)
                            .foregroundColor(Theme.meas)
                    }
                    .font(.system(size: 12))
                    .foregroundColor(Theme.dim)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .background(Theme.panel.ignoresSafeArea())
            .navigationTitle("Instellingen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { dismiss() }.foregroundColor(Theme.meas)
                }
            }
        }
        .tint(Theme.meas)
        .preferredColorScheme(.dark)
    }

    private func small(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 13))
            .foregroundColor(Theme.dim)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Rij "naam  [−]  waarde  [+]".
struct StepperRow: View {
    let name: String
    let value: String
    let step: (Int) -> Void

    var body: some View {
        HStack {
            Text(name).font(.system(size: 16)).foregroundColor(Theme.stn)
            Spacer()
            round(Format.minus) { step(-1) }
            Text(value)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.text)
                .frame(width: 72)
            round("+") { step(1) }
        }
        .padding(.top, 14)
    }

    private func round(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 22))
                .foregroundColor(Theme.text)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.btn))
        }
        .buttonStyle(.plain)
    }
}

/// "Wat is er nieuw": wijzigingen per versie, nieuwste eerst.
struct ChangelogView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Changelog.versions) { version in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Versie \(version.name)")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Theme.text)
                        ForEach(version.lines, id: \.self) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(Format.dot)
                                Text(line).fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(size: 14))
                            .foregroundColor(Theme.stn)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.panel.ignoresSafeArea())
        .navigationTitle("Wat is er nieuw")
        .navigationBarTitleDisplayMode(.inline)
    }
}
