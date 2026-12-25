// Gedeelde bouwstenen van de schermen: kleuren, opmaak per schermmaat, labels, knoppen en het
// sluitkruisje. Alleen voor ui.cpp en ui_instellen.cpp.
#pragma once

#include <lvgl.h>
#include <stddef.h>
#include <stdint.h>
#include <time.h>

namespace ui {
namespace delen {

// ---- Kleuren (uit de mockup) ------------------------------------------------------
inline lv_color_t c(uint32_t hex) { return lv_color_hex(hex); }
const uint32_t BG = 0x061018, TEXT = 0xEAF2F6, STN = 0x9FB2C0, DIM = 0x8599A8, LEG = 0xC8D6DF;
const uint32_t WARN = 0xF6C04F, ERR = 0xFF7A6B, UP = 0x5EE0A0, DOWN = 0x7CC8FF;
const uint32_t MEAS = 0x38BDF8, FCST = 0xFF7A59, ASTRO = 0x8A9AA8;
const uint32_t GRID = 0x162A38, ZERO = 0x547086, BTN = 0x13293A, BTN_PR = 0x1E4560, DONE = 0x0A6E9C,
               GEAR = 0x8FA6B6;

// ---- Opmaak (gezet door begin() in ui.cpp) -------------------------------------------
extern int SCR_W, SCR_H;
extern bool wide;   // breed rechthoekig scherm
extern bool small;  // klein liggend scherm (320x240)
// Lettertypes; op het brede scherm groter.
extern const lv_font_t *fSmall, *fLegend, *fUnit;

// ---- Getallen en tijden ------------------------------------------------------------------
extern const char *const MINUS;  // echt minteken (U+2212)
extern const char *const DOT;    // middenpunt
void fmtSigned(char *buf, size_t len, int v);     // "+12", "−5" of "0"
void fmtClock(time_t t, char *buf, size_t len);   // "02:20"
// "02:20" als t vandaag is, anders met de dag: "za 02:20".
void fmtDayClock(time_t t, time_t now, char *buf, size_t len);
const char *weekday(int wday);  // 0 = zondag: "zo"
const char *monthName(int mon);  // 0 = januari: "jan"

// ---- Hoogte t.o.v. NAP of ALAT -------------------------------------------------------------
// Alle gegevens zijn in cm NAP; alleen bij het tonen komt er de afstand tot ALAT bij.
int alatShift();             // 0 als ALAT uit staat of dit meetpunt het niet heeft
int display(int nap);        // de waarde zoals hij getoond wordt
const char *unitShown();     // "cm NAP", "cm ALAT" of "cm MSL"

// ---- Onderdelen ------------------------------------------------------------------------
lv_obj_t *label(lv_obj_t *parent, const lv_font_t *font, uint32_t color, const char *text = "");
lv_obj_t *box(lv_obj_t *parent);
// Gekozen vakje van een rij keuzes: andere kleur en een rand (niet alleen kleur).
void styleChoice(lv_obj_t *b, bool on);
void styleRoundButton(lv_obj_t *b, int w, int h, uint32_t bg);
// Leeg scherm over alles heen; tikken gaan niet door naar wat eronder ligt.
lv_obj_t *overlay();
// Hetzelfde, maar dan een pagina die verticaal schuift.
lv_obj_t *scrollPage();
// Kruisje op de vaste plek van dit scherm; maak het als laatste.
void placeClose(lv_obj_t *parent, lv_event_cb_t onClick = nullptr);

}  // namespace delen
}  // namespace ui
