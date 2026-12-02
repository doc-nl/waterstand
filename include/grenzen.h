// Automatisch gegenereerd door tools/genereer_grenzen.py. Niet met de hand aanpassen.
// Grenswaarden van Rijkswaterstaat (Waterinfo) in cm NAP; 0 = geen grens.
#pragma once

#include <stdint.h>

struct Grenzen {
  const char *code;
  int16_t lichtVerhoogd, verhoogd, hoogwater, extreem;
};

static const Grenzen GRENZEN[] = {
  {"ameland.nes", 230, 245, 310, 380},
  {"brouwersdam.brouwershavensegat.2", 240, 260, 320, 380},
  {"dalem", 200, 240, 375, 485},
  {"delfzijl", 260, 300, 380, 475},
  {"denhelder.marsdiep", 170, 190, 260, 345},
  {"dordrecht.oudemaas.benedenmerwede", 175, 200, 250, 275},
  {"gouda.hollandscheijssel", 210, 230, 250, 285},
  {"hagestein.beneden", 250, 300, 400, 555},
  {"hank.bergschemaas", 140, 190, 235, 260},
  {"hansweert", 340, 360, 415, 480},
  {"haringvliet.10", 220, 240, 0, 0},
  {"harlingen.waddenzee", 240, 270, 330, 390},
  {"heesbeen", 210, 230, 300, 410},
  {"heinenoord.goidschalxoord", 180, 200, 230, 260},
  {"hellevoetsluis", 130, 151, 191, 221},
  {"hoekvanholland", 200, 220, 280, 365},
  {"huibertgat", 195, 220, 270, 330},
  {"ijmuiden.buitenhaven", 180, 200, 280, 340},
  {"ijmuiden.noordersluis.west", 180, 200, 280, 345},
  {"kloosterzande.baalhoek", 370, 390, 0, 0},
  {"krimpenaandeijssel.hollandscheijssel", 180, 200, 260, 310},
  {"krimpenaandelek.lek", 210, 230, 280, 310},
  {"lauwersoog.waddenzee", 230, 250, 340, 400},
  {"maassluis", 190, 210, 280, 310},
  {"marollegat", 290, 320, 350, 380},
  {"moerdijk", 0, 180, 210, 235},
  {"nieuwestatenzijl.dollard", 300, 345, 440, 540},
  {"oosterschelde.11", 0, 270, 0, 0},
  {"oosterschelde.14", 240, 270, 0, 0},
  {"oosterschelde.4", 250, 270, 0, 0},
  {"oosterschelde.roompotsluis.buiten", 250, 270, 300, 400},
  {"rilland.bath", 390, 405, 470, 535},
  {"rotterdam.nieuwemaas.boerengat", 200, 220, 290, 325},
  {"scheveningen", 190, 210, 280, 350},
  {"schiermonnikoog.waddenzee", 230, 250, 320, 390},
  {"schoonhoven", 200, 220, 300, 370},
  {"stavenisse", 270, 300, 330, 370},
  {"stellendam.buitenhaven", 270, 300, 345, 410},
  {"terneuzen", 330, 350, 400, 460},
  {"terschelling.noordzee", 190, 205, 255, 315},
  {"terschelling.west", 200, 220, 280, 340},
  {"texel.noordzee", 180, 210, 260, 315},
  {"texel.oudeschild", 195, 205, 270, 345},
  {"vlaardingen", 190, 220, 280, 310},
  {"vlaktevanderaan", 270, 295, 0, 0},
  {"vlieland.haven", 200, 215, 275, 335},
  {"vlissingen", 309, 330, 370, 410},
  {"werkendam.nieuwemerwede", 170, 200, 250, 300},
  {"westkapelle", 290, 310, 350, 400},
  {"wierumergronden", 200, 215, 275, 335},
  {"willemstad.hollandschdiep", 0, 175, 200, 225},
  {"yerseke", 290, 310, 340, 370},
};

static const int AANTAL_GRENZEN = sizeof(GRENZEN) / sizeof(GRENZEN[0]);
