import SwiftUI

/// Het ene sluitkruisje van de app: rond grijs vlakje met een wit kruis, rechtsboven op elk
/// scherm en elk blad (instellingen, informatie, temperatuur, meetpunt kiezen, maan, planner,
/// getijkalender). Overal hetzelfde symbool, dezelfde grootte en hetzelfde label "Sluiten".
struct Sluitknop: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Theme.text)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.15)))
                .frame(width: 44, height: 44)   // groter tikvlak
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Sluiten"))
    }
}

/// Het sluitkruisje rechtsboven in een navigatiebalk. Vanaf iOS 26 zonder het glazen vlak dat
/// iOS om knoppen in de balk zet, zodat het er net zo uitziet als op schermen zonder balk.
struct SluitToolbarItem: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarTrailing) { Sluitknop(action: action) }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing) { Sluitknop(action: action) }
        }
    }
}
