#include "ui_instellen.h"

#include <lvgl.h>
#include <stdio.h>
#include <string.h>

#include "fonts/fonts.h"
#include "plaatsen.h"
#include "taal.h"
#include "ui_delen.h"

namespace ui {

using namespace delen;

void renderSetup();  // ui.cpp: toont de naam van het netwerk en de plaats

namespace {

SetupCallbacks cb;
char wifi[33] = "";
char place[64] = "";

enum class Step { None, Networks, Name, Password, Connecting, Place, AskLocate, Locating };
Step step = Step::None;
lv_obj_t *screen = nullptr;  // alleen in het geheugen zolang hij open is
lv_obj_t *input = nullptr, *list = nullptr, *message = nullptr, *keys[4] = {};
int listTop = 0;

constexpr int MAX_NETWORKS = 24, MAX_MATCHES = 20;
WifiNetwork networks[MAX_NETWORKS];
int networkCount = 0;
bool scanning = false, scanFailed = false;
char ssid[33] = "", password[65] = "";  // waarmee verbonden wordt
bool openNetwork = false;
plaatsen::Match matches[MAX_MATCHES];
int matchCount = 0;

void show(Step next);

// ---- Opmaak ----------------------------------------------------------------------------
int rowW() { return wide ? 540 : small ? 296 : 330; }
int rowH() { return small ? 38 : wide ? 48 : 42; }
int listBottom() { return wide ? SCR_H - 10 : small ? SCR_H - 4 : 420; }

struct KeyRow {
  int y, w;
};
// De rijen van het toetsenbord volgen op het ronde scherm de rand.
const KeyRow KEYS_ROUND[4] = {{214, 456}, {264, 436}, {314, 404}, {364, 320}};
const KeyRow KEYS_WIDE[4] = {{228, 780}, {290, 780}, {352, 780}, {414, 780}};
const KeyRow KEYS_SMALL[4] = {{80, 318}, {120, 318}, {160, 318}, {200, 318}};
const KeyRow *keyRows() { return wide ? KEYS_WIDE : small ? KEYS_SMALL : KEYS_ROUND; }
int keyH() { return wide ? 60 : small ? 39 : 48; }

void title(const char *text) {
  if (small) lv_obj_set_pos(label(screen, &font_sb18, TEXT, text), 14, 10);
  else lv_obj_align(label(screen, &font_b22, TEXT, text), LV_ALIGN_TOP_MID, 0, wide ? 20 : 46);
}

void makeList(int top) {
  listTop = top;
  list = box(screen);
  lv_obj_set_size(list, rowW() + 16, listBottom() - top);
  lv_obj_set_pos(list, (SCR_W - rowW()) / 2 - 8, top);
  lv_obj_set_flex_flow(list, LV_FLEX_FLOW_COLUMN);
  lv_obj_set_flex_align(list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_set_style_pad_row(list, small ? 4 : 5, 0);
  lv_obj_add_flag(list, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_scroll_dir(list, LV_DIR_VER);
  lv_obj_set_scrollbar_mode(list, LV_SCROLLBAR_MODE_OFF);
}

void listText(const char *text) {
  lv_obj_t *l = label(list, fSmall, LEG, text);
  lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(l, rowW() - 20);
  lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_style_pad_ver(l, 6, 0);
}

void listRow(const char *name, const char *right, bool selected, lv_event_cb_t onClick, intptr_t data) {
  lv_obj_t *row = lv_btn_create(list);
  styleRoundButton(row, rowW(), rowH(), selected ? DONE : BTN);
  lv_obj_set_style_radius(row, rowH() / 2, 0);
  lv_obj_set_style_pad_ver(row, 0, 0);
  lv_obj_add_event_cb(row, onClick, LV_EVENT_CLICKED, (void *)data);
  if (!right) {  // actie ("Opnieuw zoeken")
    lv_obj_center(label(row, fLegend, MEAS, name));
    return;
  }
  lv_obj_t *r = label(row, fSmall, selected ? TEXT : STN, right);
  lv_obj_align(r, LV_ALIGN_RIGHT_MID, -4, 0);
  lv_obj_update_layout(r);
  lv_obj_t *n = label(row, fLegend, TEXT, name);
  lv_label_set_long_mode(n, LV_LABEL_LONG_DOT);
  lv_obj_set_size(n, rowW() - lv_obj_get_width(r) - (small ? 56 : 64), lv_font_get_line_height(fLegend));
  lv_obj_align(n, LV_ALIGN_LEFT_MID, small ? 0 : 4, 0);
}

// ---- Toetsenbord -------------------------------------------------------------------------
// Letters, hoofdletters en twee bladen met cijfers en leestekens: samen alle tekens die in een
// wifiwachtwoord mogen (ASCII 32 t/m 126).
#define KEY_BACK LV_SYMBOL_BACKSPACE
#define KEY_SHIFT LV_SYMBOL_UP
enum Layer { LOWER, UPPER, DIGITS, SYMBOLS, LAYERS };
const char *const K0[LAYERS][11] = {{"q", "w", "e", "r", "t", "y", "u", "i", "o", "p", ""},
                                    {"Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", ""},
                                    {"1", "2", "3", "4", "5", "6", "7", "8", "9", "0", ""},
                                    {"[", "]", "{", "}", "#", "%", "^", "*", "+", "=", ""}};
const char *const K1[LAYERS][10] = {{"a", "s", "d", "f", "g", "h", "j", "k", "l", ""},
                                    {"A", "S", "D", "F", "G", "H", "J", "K", "L", ""},
                                    {"-", "/", ":", ";", "(", ")", "$", "&", "@", ""},
                                    {"_", "\\", "|", "~", "<", ">", "`", ""}};
const char *const K2[LAYERS][10] = {{KEY_SHIFT, "z", "x", "c", "v", "b", "n", "m", KEY_BACK, ""},
                                    {KEY_SHIFT, "Z", "X", "C", "V", "B", "N", "M", KEY_BACK, ""},
                                    {"#+=", ".", ",", "?", "!", "'", "\"", KEY_BACK, ""},
                                    {"123", ".", ",", "?", "!", "'", "\"", KEY_BACK, ""}};
const char *const K3[2][4] = {{"123", " ", "OK", ""}, {"abc", " ", "OK", ""}};
Layer layer = LOWER;

void setLayer(Layer next) {
  layer = next;
  const char *const *maps[4] = {K0[layer], K1[layer], K2[layer], K3[layer >= DIGITS]};
  for (int r = 0; r < 4; ++r) {
    lv_btnmatrix_set_map(keys[r], (const char **)maps[r]);
    // Pas bij loslaten, zodat je nog naar de juiste toets kunt schuiven
    lv_btnmatrix_set_btn_ctrl_all(keys[r], LV_BTNMATRIX_CTRL_CLICK_TRIG | LV_BTNMATRIX_CTRL_NO_REPEAT);
  }
  int last = 0;
  while (*K2[layer][last + 1]) ++last;
  for (int i = 0; i <= last; ++i) lv_btnmatrix_set_btn_width(keys[2], i, i == 0 || i == last ? 3 : 2);
  lv_btnmatrix_clear_btn_ctrl(keys[2], last, LV_BTNMATRIX_CTRL_CLICK_TRIG | LV_BTNMATRIX_CTRL_NO_REPEAT);  // wissen herhaalt
  if (layer == UPPER) lv_btnmatrix_set_btn_ctrl(keys[2], 0, LV_BTNMATRIX_CTRL_CHECKED);
  lv_btnmatrix_set_btn_width(keys[3], 0, 2);
  lv_btnmatrix_set_btn_width(keys[3], 1, 5);
  lv_btnmatrix_set_btn_width(keys[3], 2, 2);
  lv_btnmatrix_set_btn_ctrl(keys[3], 2, LV_BTNMATRIX_CTRL_CHECKED);
}

void submit();

void onKey(lv_event_t *e) {
  lv_obj_t *m = lv_event_get_target(e);
  uint16_t id = lv_btnmatrix_get_selected_btn(m);
  const char *k = id == LV_BTNMATRIX_BTN_NONE ? nullptr : lv_btnmatrix_get_btn_text(m, id);
  if (!k || !input) return;
  if (strcmp(k, KEY_BACK) == 0) lv_textarea_del_char(input);
  else if (strcmp(k, KEY_SHIFT) == 0) setLayer(layer == UPPER ? LOWER : UPPER);
  else if (strcmp(k, "123") == 0) setLayer(DIGITS);
  else if (strcmp(k, "abc") == 0) setLayer(LOWER);
  else if (strcmp(k, "#+=") == 0) setLayer(SYMBOLS);
  else if (strcmp(k, "OK") == 0) submit();
  else {
    lv_textarea_add_text(input, k);
    if (layer == UPPER) setLayer(LOWER);  // hoofdletter geldt voor één teken
  }
}

void makeKeyboard() {
  const lv_font_t *font = wide ? &lv_font_montserrat_28 : small ? &lv_font_montserrat_16 : &lv_font_montserrat_20;
  for (int r = 0; r < 4; ++r) {
    lv_obj_t *m = keys[r] = lv_btnmatrix_create(screen);
    lv_obj_remove_style_all(m);
    lv_obj_set_size(m, keyRows()[r].w, keyH());
    lv_obj_set_pos(m, (SCR_W - keyRows()[r].w) / 2, keyRows()[r].y);
    lv_obj_set_style_pad_column(m, small ? 3 : 4, 0);
    lv_obj_set_style_text_font(m, font, LV_PART_ITEMS);
    lv_obj_set_style_text_color(m, c(TEXT), LV_PART_ITEMS);
    lv_obj_set_style_radius(m, small ? 6 : 10, LV_PART_ITEMS);
    lv_obj_set_style_bg_opa(m, LV_OPA_COVER, LV_PART_ITEMS);
    lv_obj_set_style_bg_color(m, c(BTN), LV_PART_ITEMS);
    lv_obj_set_style_bg_color(m, c(DONE), (lv_style_selector_t)LV_PART_ITEMS | LV_STATE_CHECKED);
    lv_obj_set_style_bg_color(m, c(BTN_PR), (lv_style_selector_t)LV_PART_ITEMS | LV_STATE_PRESSED);
    lv_obj_set_style_border_color(m, c(MEAS), (lv_style_selector_t)LV_PART_ITEMS | LV_STATE_PRESSED);
    lv_obj_set_style_border_width(m, 2, (lv_style_selector_t)LV_PART_ITEMS | LV_STATE_PRESSED);
    lv_obj_add_event_cb(m, onKey, LV_EVENT_VALUE_CHANGED, nullptr);
  }
  setLayer(LOWER);
}

void setKeyboardVisible(bool on) {
  for (lv_obj_t *m : keys) {
    if (on) lv_obj_clear_flag(m, LV_OBJ_FLAG_HIDDEN);
    else lv_obj_add_flag(m, LV_OBJ_FLAG_HIDDEN);
  }
  if (list) lv_obj_set_height(list, (on ? keyRows()[0].y - 4 : listBottom()) - listTop);
}

void onInputTap(lv_event_t *) { setKeyboardVisible(true); }

void makeInput(int y, const char *placeholder, const char *text, int maxLen) {
  const int w = wide ? 540 : small ? SCR_W - 54 : 330, h = wide ? 48 : small ? 32 : 40;
  input = lv_textarea_create(screen);
  lv_textarea_set_one_line(input, true);
  lv_textarea_set_max_length(input, maxLen);
  lv_textarea_set_placeholder_text(input, placeholder);
  lv_obj_set_style_text_font(input, fUnit, 0);
  lv_obj_set_style_text_color(input, c(TEXT), 0);
  lv_obj_set_style_text_color(input, c(DIM), LV_PART_TEXTAREA_PLACEHOLDER);
  lv_obj_set_style_bg_color(input, c(BG), 0);
  lv_obj_set_style_border_color(input, c(MEAS), 0);
  lv_obj_set_style_border_width(input, 2, 0);
  lv_obj_set_style_radius(input, 10, 0);
  lv_obj_set_style_pad_hor(input, 12, 0);
  lv_obj_set_style_pad_ver(input, (h - 4 - lv_font_get_line_height(fUnit)) / 2, 0);
  lv_obj_set_style_border_color(input, c(TEXT), (lv_style_selector_t)LV_PART_CURSOR | LV_STATE_FOCUSED);
  lv_obj_set_scrollbar_mode(input, LV_SCROLLBAR_MODE_OFF);
  lv_obj_set_size(input, w, h);
  lv_obj_set_pos(input, small ? 10 : (SCR_W - w) / 2, y);
  lv_obj_add_state(input, LV_STATE_FOCUSED);  // cursor laten zien
  lv_textarea_set_text(input, text);
}

void makeMessage(int y, uint32_t color, const char *text) {
  message = label(screen, fSmall, color, text);
  lv_label_set_long_mode(message, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(message, small ? SCR_W - 20 : wide ? 540 : 360);
  lv_obj_set_style_text_align(message, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_align(message, LV_ALIGN_TOP_MID, 0, y);
}

void setMessage(uint32_t color, const char *text) {
  if (!message) return;
  lv_obj_set_style_text_color(message, c(color), 0);
  lv_label_set_text(message, text);
}

// ---- Wifi ----------------------------------------------------------------------------------
const char *failure = nullptr;  // waarom het verbinden net mislukte

void connect() {
  failure = nullptr;
  show(Step::Connecting);
  if (cb.connect) cb.connect(ssid, password);
}

void startScan() {
  scanning = true;
  scanFailed = false;
  if (cb.scan) cb.scan();
}

constexpr intptr_t NET_OTHER = -1, NET_RESCAN = -2, NET_LANGUAGE = -3;

void onNetwork(lv_event_t *e) {
  intptr_t i = (intptr_t)lv_event_get_user_data(e);
  if (i == NET_RESCAN) {
    startScan();
    show(Step::Networks);
    return;
  }
  if (i == NET_LANGUAGE) {
    if (cb.languageChanged) cb.languageChanged(taal::huidig() == taal::NL ? taal::EN : taal::NL);
    return;
  }
  failure = nullptr;
  password[0] = 0;
  if (i == NET_OTHER) {
    ssid[0] = 0;
    openNetwork = false;
    show(Step::Name);
    return;
  }
  strlcpy(ssid, networks[i].ssid, sizeof(ssid));
  openNetwork = networks[i].open;
  if (openNetwork) connect();
  else show(Step::Password);
}

void buildNetworks() {
  title(L("Wifi kiezen"));
  makeList(wide ? 66 : small ? 42 : 80);
  if (scanning) {
    listText(L("Netwerken zoeken..."));
    return;
  }
  if (scanFailed) listText(L("Zoeken is niet gelukt."));
  else if (networkCount == 0) listText(L("Geen netwerken gevonden."));
  for (int i = 0; i < networkCount; ++i) {
    const WifiNetwork &n = networks[i];
    bool current = strcmp(n.ssid, wifi) == 0;
    const char *right = current ? L("ingesteld") : n.open ? L("open") : n.rssi >= -60 ? L("sterk") : n.rssi >= -75 ? L("goed") : L("zwak");
    listRow(n.ssid, right, current, onNetwork, i);
  }
  listRow(L("Ander netwerk"), nullptr, false, onNetwork, NET_OTHER);
  listRow(L("Opnieuw zoeken"), nullptr, false, onNetwork, NET_RESCAN);
  // Eerste start: hier al van taal wisselen, want de instellingen komen pas na wifi
  if (!wifi[0]) listRow(taal::huidig() == taal::NL ? "English" : "Nederlands", nullptr, false, onNetwork, NET_LANGUAGE);
#ifndef BOARD_WAVESHARE_C5_2_8
  listText(L("Staat je netwerk er niet bij? Dit scherm werkt alleen met wifi op 2,4 GHz."));
#endif
}

void buildText() {
  char buf[80];
  const bool pass = step == Step::Password;
  if (!small) title(pass ? L("Wachtwoord") : L("Naam van het netwerk"));
  makeInput(wide ? 66 : small ? 4 : 84, pass ? L("Wachtwoord") : L("Naam van het netwerk"), pass ? password : ssid,
            pass ? 63 : 32);
  if (failure) {
    makeMessage(wide ? 128 : small ? 40 : 134, ERR, failure);
  } else if (pass) {
    snprintf(buf, sizeof(buf), L("van %s"), ssid);
    makeMessage(wide ? 128 : small ? 40 : 134, STN, buf);
  } else {
    makeMessage(wide ? 128 : small ? 40 : 134, STN, L("Precies zoals hij heet, ook hoofdletters."));
  }
  makeKeyboard();
}

void centerText(const char *text) {
  lv_obj_t *l = label(screen, fUnit, TEXT);
  lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(l, rowW());
  lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
  lv_label_set_text(l, text);
  lv_obj_center(l);
}

void buildConnecting() {
  char buf[80];
  snprintf(buf, sizeof(buf), L("Verbinden met\n%s..."), ssid);
  centerText(buf);
}

// ---- Plaats -----------------------------------------------------------------------------------
void closeScreen();

void setPlace(const char *name, double lat, double lon) {
  strlcpy(place, name, sizeof(place));
  closeScreen();
  renderSetup();
  if (cb.placeChanged) cb.placeChanged(place, lat, lon);
}

void choosePlace(int i) {
  if (i < 0 || i >= matchCount) return;
  plaatsen::Match m = matches[i];
  setPlace(m.name, m.lat, m.lon);
}

void onAskLocate(lv_event_t *) { show(Step::AskLocate); }

void onLocate(lv_event_t *) {
  failure = nullptr;
  show(Step::Locating);
  if (cb.locate) cb.locate();
}

// Eerst zeggen wat er verstuurd wordt en naar wie
void buildAskLocate() {
  title(L("Locatie bepalen"));
  makeList(wide ? 90 : small ? 44 : 96);
  listText(L("Het scherm stuurt de wifinetwerken om je heen (adres en sterkte, geen namen) naar beacondb.net, "
             "een vrije dienst. Die zoekt op waar dat is en bewaart de netwerken niet."));
  listRow(L("Bepaal mijn locatie"), nullptr, false, onLocate, 0);
}

void onPlace(lv_event_t *e) { choosePlace((int)(intptr_t)lv_event_get_user_data(e)); }

void onPlaceInput(lv_event_t *) {
  lv_obj_clean(list);
  lv_obj_scroll_to_y(list, 0, LV_ANIM_OFF);
  const char *q = lv_textarea_get_text(input);
  matchCount = plaatsen::search(q, matches, MAX_MATCHES);
  for (int i = 0; i < matchCount; ++i) listRow(matches[i].name, matches[i].right, false, onPlace, i);
  if (matchCount) return;
  if (!*q) {
    if (failure) listText(failure);
    listRow(L("Bepaal via wifi in de buurt"), nullptr, false, onAskLocate, 0);
  }
  if (*q || (!small && !failure)) listText(*q ? (small ? L("Niets gevonden") : L("Niets gevonden. Probeer een grotere plaats in de buurt."))
                                : L("Of typ je meetpunt of plaats."));
}

void buildPlace() {
  if (!small) title(L("Meetpunt kiezen"));
  makeInput(wide ? 62 : small ? 4 : 78, small ? L("Of typ je meetpunt") : L("Je meetpunt"), "", 40);
  makeList(wide ? 118 : small ? 40 : 124);
  makeKeyboard();
  setKeyboardVisible(true);
  lv_obj_add_event_cb(input, onPlaceInput, LV_EVENT_VALUE_CHANGED, nullptr);
  lv_obj_add_event_cb(input, onInputTap, LV_EVENT_CLICKED, nullptr);  // toetsenbord terug
  onPlaceInput(nullptr);
}

// ---- Stappen ------------------------------------------------------------------------------------
// OK op het toetsenbord
void submit() {
  const char *t = lv_textarea_get_text(input);
  switch (step) {
    case Step::Name:
      if (!*t) return;
      strlcpy(ssid, t, sizeof(ssid));
      show(Step::Password);
      break;
    case Step::Password: {
      size_t n = strlen(t);
      // Een zelf ingetypt netwerk kan open zijn: dan mag het wachtwoord leeg blijven
      bool listed = false;
      for (int i = 0; i < networkCount; ++i) listed |= strcmp(networks[i].ssid, ssid) == 0;
      if (n < 8 && (n > 0 || listed)) {
        setMessage(ERR, L("Een wifiwachtwoord heeft minstens 8 tekens."));
        return;
      }
      strlcpy(password, t, sizeof(password));
      connect();
      break;
    }
    case Step::Place:
      if (matchCount == 1) choosePlace(0);
      else if (matchCount > 1) setKeyboardVisible(false);  // hele lijst laten zien
      break;
    default:
      break;
  }
}

void closeScreen() {
  if (screen) lv_obj_del_async(screen);  // kan vanuit een knop op dit scherm zelf komen
  screen = input = list = message = nullptr;
  for (lv_obj_t *&k : keys) k = nullptr;
  step = Step::None;
}

// Kruisje: vanuit het typen of verbinden terug naar de lijst, anders dicht.
void onClose(lv_event_t *) {
  Step was = step;
  if (was == Step::Name || was == Step::Password || was == Step::Connecting) {
    startScan();  // breekt ook een lopende poging af
    show(Step::Networks);
    return;
  }
  if (was == Step::AskLocate || was == Step::Locating) {
    failure = nullptr;
    show(Step::Place);
    return;
  }
  closeScreen();
  if (was == Step::Networks && cb.closed) cb.closed();
}

void show(Step next) {
  closeScreen();
  step = next;
  screen = overlay();
  switch (step) {
    case Step::Networks: buildNetworks(); break;
    case Step::Name:
    case Step::Password: buildText(); break;
    case Step::Connecting: buildConnecting(); break;
    case Step::Place: buildPlace(); break;
    case Step::AskLocate: buildAskLocate(); break;
    case Step::Locating: centerText(L("Je locatie bepalen...")); break;
    default: break;
  }
  placeClose(screen, onClose);
}

}  // namespace

void setSetupCallbacks(const SetupCallbacks &callbacks) { cb = callbacks; }

void openWifiSetup() {
  startScan();
  show(Step::Networks);
}

void openPlaceSetup() {
  failure = nullptr;
  show(Step::Place);
}

bool setupVisible() { return screen != nullptr; }

void setWifiNetworks(const WifiNetwork *found, int count) {
  scanning = false;
  scanFailed = count < 0;
  networkCount = count < 0 ? 0 : count > MAX_NETWORKS ? MAX_NETWORKS : count;
  for (int i = 0; i < networkCount; ++i) networks[i] = found[i];
  if (step == Step::Networks) show(Step::Networks);
}

void setWifiResult(WifiResult result) {
  if (step != Step::Connecting) return;  // intussen afgebroken
  if (result == WifiResult::Connected) {
    setWifiName(ssid);
    if (place[0]) closeScreen();
    else openPlaceSetup();  // eerste keer: meteen door
    return;
  }
  failure = result == WifiResult::WrongPassword ? L("Het wachtwoord klopt niet. Kijk het na en probeer het opnieuw.")
            : result == WifiResult::NotFound    ? L("Het netwerk is niet gevonden. Staat de router aan en dichtbij?")
                                                : L("Verbinden lukt niet. Probeer het opnieuw.");
  show(Step::Password);
}

void setLocateResult(const char *name, double lat, double lon, bool notFound) {
  if (step != Step::Locating) return;  // intussen afgebroken
  if (name) {
    setPlace(name, lat, lon);
    return;
  }
  failure = notFound ? L("Niet gevonden. Typ je meetpunt.")
                     : L("Geen antwoord. Typ je meetpunt.");
  show(Step::Place);
}

void setWifiName(const char *name) {
  strlcpy(wifi, name, sizeof(wifi));
  renderSetup();
}

void setPlaceName(const char *name) {
  strlcpy(place, name, sizeof(place));
  renderSetup();
}

const char *wifiName() { return wifi; }
const char *placeName() { return place; }

}  // namespace ui
