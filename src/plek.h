// De plek van het scherm bepalen uit de wifinetwerken in de buurt, via beaconDB
// (https://beacondb.net, vrije dienst zonder account). Alleen als je daar op het scherm om vraagt.
#pragma once

#include <Arduino.h>

namespace plek {

enum class Result { Ok, NotFound, Failed };

// `networks`: JSON-lijst van netwerkadressen en sterktes (netwerk::scanNearby). Blokkeert tot
// er antwoord is; aanroepen vanuit de ophaaltaak, met de klok op tijd (certificaatcontrole).
Result locate(const String &networks, double &lat, double &lon);

}  // namespace plek
