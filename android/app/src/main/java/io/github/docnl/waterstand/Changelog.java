package io.github.docnl.waterstand;

import android.graphics.Typeface;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.RelativeSizeSpan;
import android.text.style.StyleSpan;

/**
 * Wat de app kan en, vanaf de volgende versie, de wijzigingen per versie (nieuwste eerst).
 * Getoond via "Over deze versie" in de instellingen. De eerste versie beschrijft alle functies.
 */
final class Changelog {
    private Changelog() {
    }

    /** Per versie: naam, inleiding (leeg = geen) en de regels. In de taal van de app (daarom een methode en geen vaste tabel). */
    static String[][] versions() {
        return new String[][] {
        {"2026.12.1", L.t("De eerste versie. Dit kan de app:"),
                L.t("Waterstand van het dichtstbijzijnde meetpunt, met de trend in cm per uur, de opzet en het volgende hoog- en laagwater, ook bij een agger (dubbel laagwater)."),
                L.t("Grafiek met de meting, de verwachting en het astronomisch getij, tot 48 uur terug en 48 uur vooruit. Tik op een tijdstip of sleep de lijn, en knijp met twee vingers om te zoomen."),
                L.t("Ruim 300 meetpunten van Rijkswaterstaat, langs de kust, de rivieren en de meren en op de Noordzee. Kies er een uit de lijst of op de kaart, of veeg over de naam naar het volgende meetpunt. Meetpunten met alleen een meting, en die in België en Duitsland, zet je aan in de instellingen."),
                L.t("Getijkalender: hoog- en laagwater, getijverschil, maanfasen, springtij en doodtij voor elke dag die je kiest, nu tot en met eind 2027."),
                L.t("Zon en maan: op- en ondergang, schemering, maanfase, getijklok en het getijverschil voor de komende vier weken."),
                L.t("Alarm: de grenzen van Rijkswaterstaat of een eigen grens, als lijn in de grafiek. Als je wilt met een pushmelding als het water een grens passeert, tot 3 uur van tevoren."),
                L.t("Wind bij het meetpunt, watertemperatuur in de buurt en de afvoer van Rijn en Maas, elk apart aan of uit te zetten."),
                L.t("Hoogte t.o.v. ALAT, het vlak van de zeekaart, bij 77 meetpunten. Vul de kaartdiepte van je locatie in en je ziet de echte waterdiepte."),
                L.t("Drie widgets voor je beginscherm, elk met een eigen meetpunt. Bij een widget met grafiek kies je ook hoeveel uur hij terug en vooruit kijkt."),
                L.t("Nachtmodus: rood en gedimd. Het scherm kan aan blijven, handig als waterstandsklok aan de lader."),
                L.t("Toegankelijk: TalkBack leest de grafiek en de getijkalender voor, de tekst groeit mee en de lijnen zijn ook zonder kleur te onderscheiden."),
                L.t("In het Nederlands en het Engels, met een handleiding en uitleg over het getij achter de i-knop."),
                L.t("De laatste gegevens blijven bewaard, dus de grafiek staat er ook zonder internet. Geen account, geen reclame en geen tracking.")},
        };
    }

    static CharSequence text() {
        SpannableStringBuilder sb = new SpannableStringBuilder();
        for (String[] v : versions()) {
            if (sb.length() > 0) sb.append("\n\n");
            int kop = sb.length();
            sb.append(L.t("Versie {0}", v[0]));
            sb.setSpan(new StyleSpan(Typeface.BOLD), kop, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
            if (!v[1].isEmpty()) regel(sb, v[1]);
            for (int i = 2; i < v.length; ++i) regel(sb, Format.DOT + " " + v[i]);
        }
        return sb;
    }

    /** Nieuwe regel met een kleine witregel ervoor, zodat de punten uit elkaar te houden zijn. */
    private static void regel(SpannableStringBuilder sb, String tekst) {
        sb.append("\n");
        int wit = sb.length();
        sb.append("\n");
        sb.setSpan(new RelativeSizeSpan(0.4f), wit, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        sb.append(tekst);
    }
}
