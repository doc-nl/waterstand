# Meetpunten in de Waterstand-app (versie 1.2)

> Momentopname van 4 december 2026. Sindsdien zijn er meetpunten bijgekomen, waaronder 12 platforms en meetpalen op de Noordzee en Kralendijk op Bonaire (cm MSL), en Epen Geul Cottessen; de apps en de schermen hebben er nu 323. De actuele lijst staat in `include/stations.h`, `Stations.java` en `Stations.swift`.

Alle meetpunten waar Rijkswaterstaat op 4 december 2026 de waterhoogte t.o.v. NAP mat, met welke gegevens er toen werden geleverd. Gecontroleerd per meetpunt bij de Waterwebservices: meting in de laatste 6 uur, verwachting en astronomisch getij voor de komende 24 uur.

| Groep | Aantal | Wat je in de app ziet |
|---|---:|---|
| Meting, verwachting en astronomisch getij | 60 | Alles: grafiek met drie lijnen, opzet, hoog- en laagwater |
| Meting en verwachting | 86 | Meting en verwachting, hoog- en laagwater uit de verwachting; meestal geen opzet (bij een paar getijstations, zoals IJmuiden noordersluis west, komt het getij van een buur) |
| Meting en astronomisch getij | 9 | Meting en getij, opzet, hoog- en laagwater uit het getij; geen verwachting |
| Alleen meting | 152 | Alleen de gemeten lijn; geen hoog- en laagwater (meestal meren, kanalen en sluizen) |

Totaal: 307 meetpunten. Zes daarvan (in de eerste groep, gemarkeerd met *) leverden op 4 december tijdelijk geen meting of geen astronomisch getij, maar staan in de catalogus als getijstation en zitten er daarom wel in. RWS-grenzen = de app kan waarschuwen met de grenswaarden van Waterinfo.

## Meting, verwachting en astronomisch getij (60)

| Meetpunt | Meting | Verwachting | Astronomisch | RWS-grenzen | Code |
|---|:-:|:-:|:-:|:-:|---|
| Ameland, Nes | ja | ja | ja | ja | `ameland.nes` |
| Brouwersdam Brouwershavense Gat 2 * | – | ja | ja | ja | `brouwersdam.brouwershavensegat.2` |
| Dalem | ja | ja | ja | ja | `dalem` |
| Delfzijl | ja | ja | ja | ja | `delfzijl` |
| Den Helder, Marsdiep | ja | ja | ja | ja | `denhelder.marsdiep` |
| Den Oever, Waddenzee voorhaven | ja | ja | ja | – | `denoever.waddenzee.voorhaven` |
| Dordrecht Oude Maas, Beneden Merwede | ja | ja | ja | ja | `dordrecht.oudemaas.benedenmerwede` |
| Eemshaven, haven * | – | ja | ja | – | `eemshaven.haven` |
| Gouda Hollandsche IJssel | ja | ja | ja | ja | `gouda.hollandscheijssel` |
| Hagestein, beneden | ja | ja | ja | ja | `hagestein.beneden` |
| Hansweert | ja | ja | ja | ja | `hansweert` |
| Haringvliet, punt 10 | ja | ja | ja | ja | `haringvliet.10` |
| Harlingen, Waddenzee | ja | ja | ja | ja | `harlingen.waddenzee` |
| Heesbeen | ja | ja | ja | ja | `heesbeen` |
| Heinenoord, Goidschalxoord | ja | ja | ja | ja | `heinenoord.goidschalxoord` |
| Hellevoetsluis | ja | ja | ja | ja | `hellevoetsluis` |
| Hoek van Holland | ja | ja | ja | ja | `hoekvanholland` |
| Huibertgat | ja | ja | ja | ja | `huibertgat` |
| IJmuiden, buitenhaven | ja | ja | ja | ja | `ijmuiden.buitenhaven` |
| Kats, Zandkreeksluis * | – | ja | ja | – | `kats.zandkreeksluis` |
| Keizersveer | ja | ja | ja | ja | `hank.bergschemaas` |
| Kloosterzande, Baalhoek | ja | ja | ja | ja | `kloosterzande.baalhoek` |
| Kornwerderzand Waddenzee buitenhaven | ja | ja | ja | – | `kornwerderzand.waddenzee.buitenhaven` |
| Krimpen aan de IJssel, Hollandsche IJssel | ja | ja | ja | ja | `krimpenaandeijssel.hollandscheijssel` |
| Krimpen aan de Lek, Lek | ja | ja | ja | ja | `krimpenaandelek.lek` |
| Lauwersoog, Waddenzee | ja | ja | ja | ja | `lauwersoog.waddenzee` |
| Lith beneden | ja | ja | ja | – | `lith.beneden` |
| Maassluis | ja | ja | ja | ja | `maassluis` |
| Maasvlakte, Hartelhaven | ja | ja | ja | – | `maasvlakte.hartelhaven` |
| Marollegat | ja | ja | ja | ja | `marollegat` |
| Moerdijk | ja | ja | ja | ja | `moerdijk` |
| Nieuwe Statenzijl, Dollard | ja | ja | ja | ja | `nieuwestatenzijl.dollard` |
| Oosterschelde Roompotsluis binnen | ja | ja | ja | – | `oosterschelde.roompotsluis.binnen` |
| Oosterschelde Roompotsluis buiten | ja | ja | ja | ja | `oosterschelde.roompotsluis.buiten` |
| Oosterschelde, 11 * | – | ja | ja | ja | `oosterschelde.11` |
| Oosterschelde, 13 * | – | ja | ja | – | `oosterschelde.13` |
| Oosterschelde, 14 | ja | ja | ja | ja | `oosterschelde.14` |
| Oosterschelde, 15 * | – | ja | ja | – | `oosterschelde.15` |
| Oosterschelde, 4 | ja | ja | ja | ja | `oosterschelde.4` |
| Rilland, Bath | ja | ja | ja | ja | `rilland.bath` |
| Rotterdam, Nieuwe Maas, Boerengat | ja | ja | ja | ja | `rotterdam.nieuwemaas.boerengat` |
| Scheveningen | ja | ja | ja | ja | `scheveningen` |
| Schiermonnikoog, Waddenzee | ja | ja | ja | ja | `schiermonnikoog.waddenzee` |
| Schoonhoven | ja | ja | ja | ja | `schoonhoven` |
| Stavenisse | ja | ja | ja | ja | `stavenisse` |
| Stellendam, buitenhaven | ja | ja | ja | ja | `stellendam.buitenhaven` |
| Terneuzen | ja | ja | ja | ja | `terneuzen` |
| Terschelling, Noordzee | ja | ja | ja | ja | `terschelling.noordzee` |
| Terschelling, west | ja | ja | ja | ja | `terschelling.west` |
| Texel, Noordzee | ja | ja | ja | ja | `texel.noordzee` |
| Texel, Oudeschild | ja | ja | ja | ja | `texel.oudeschild` |
| Vlaardingen | ja | ja | ja | ja | `vlaardingen` |
| Vlakte van de Raan | ja | ja | ja | ja | `vlaktevanderaan` |
| Vlieland, haven | ja | ja | ja | ja | `vlieland.haven` |
| Vlissingen | ja | ja | ja | ja | `vlissingen` |
| Werkendam, Nieuwe Merwede | ja | ja | ja | ja | `werkendam.nieuwemerwede` |
| Westkapelle | ja | ja | ja | ja | `westkapelle` |
| Wierumergronden | ja | ja | ja | ja | `wierumergronden` |
| Willemstad, Hollandsch Diep | ja | ja | ja | ja | `willemstad.hollandschdiep` |
| Yerseke | ja | ja | ja | ja | `yerseke` |

## Meting en verwachting (86)

| Meetpunt | Meting | Verwachting | Astronomisch | RWS-grenzen | Code |
|---|:-:|:-:|:-:|:-:|---|
| Almere, Hollandse brug | ja | ja | – | – | `almere.hollandsebrug` |
| Amerongen, beneden | ja | ja | – | – | `amerongen.beneden` |
| Amerongen, boven | ja | ja | – | – | `amerongen.boven` |
| Amsterdam, Schellingwouderbrug | ja | ja | – | – | `amsterdam.schellingwouderbrug` |
| Antwerpen | ja | ja | – | – | `antwerpen` |
| Arnemuiden Oranjeplaat | ja | ja | – | – | `arnemuiden.oranjeplaat` |
| Belfeld beneden | ja | ja | – | – | `steyl` |
| Belfeld, boven | ja | ja | – | – | `belfeld.boven` |
| Bommenede | ja | ja | – | – | `bommenede` |
| Borgharen Dorp | ja | ja | – | – | `maastricht.borgharen.maas.beneden` |
| Borssele | ja | ja | – | – | `borssele` |
| Breskens, Handelshaven | ja | ja | – | – | `breskens.handelshaven` |
| Brouwershavensche Gat 08 | ja | ja | – | – | `brouwershavensche.gat.08` |
| Bruinisse Krammersluis, Oosterschelde | ja | ja | – | – | `bruinisse.krammersluis.oosterschelde.2` |
| Buggenum Hanssumerweerd | ja | ja | – | – | `buggenum` |
| Cadzand, 1 | ja | ja | – | – | `cadzand.1` |
| Culemborg | ja | ja | – | – | `culemborg` |
| De Steeg | ja | ja | – | – | `desteeg` |
| Den Oever, IJsselmeer binnenhaven | ja | ja | – | – | `denoever.ijsselmeer.binnenhaven` |
| Deventer | ja | ja | – | – | `deventer` |
| Dodewaard | ja | ja | – | – | `dodewaard` |
| Doesburg, IJssel | ja | ja | – | – | `doesburg.ijssel` |
| Driel, beneden | ja | ja | – | – | `driel.beneden` |
| Driel, boven | ja | ja | – | – | `driel.boven` |
| Edam | ja | ja | – | – | `edam` |
| Eefde, sluis, beneden | ja | ja | – | – | `eefde.sluis.beneden` |
| Eijsden, grens | ja | ja | – | – | `eijsden.grens` |
| Eisden-Mazenhoven | ja | ja | – | – | `eisdenmazenhove.maas` |
| Elsloo | ja | ja | – | – | `elsloo.maas` |
| Gennep | ja | ja | – | – | `gennep` |
| Grave, beneden | ja | ja | – | – | `grave.beneden` |
| Grave, boven | ja | ja | – | – | `grave.boven` |
| Hagestein, boven | ja | ja | – | – | `hagestein.boven` |
| Hasselt, Zwarte Water | ja | ja | – | – | `hasselt.zwartewater` |
| Heel beneden | ja | ja | – | – | `heel.maas` |
| Heel boven | ja | ja | – | – | `heel.kanaal` |
| Huissen, Nederrijn | ja | ja | – | – | `huissen.nederrijn` |
| IJmuiden, noordersluis, west | ja | ja | – | ja | `ijmuiden.noordersluis.west` |
| Kadoelen, Zwanediep | ja | ja | – | – | `kadoelen.zwanediep` |
| Kampen, IJssel | ja | ja | – | – | `kampen.ijssel` |
| Kampen, Keteldiep | ja | ja | – | – | `kampen.keteldiep` |
| Ketelhaven, Ketelmeer | ja | ja | – | – | `ketelhaven.ketelmeer` |
| Kornwerderzand, IJsselmeer binnenhaven | ja | ja | – | – | `kornwerderzand.ijsselmeer.binnenhaven` |
| Krabbersgat, IJsselmeer | ja | ja | – | – | `krabbersgat.ijsselmeer` |
| Krabbersgat, Markermeer | ja | ja | – | – | `krabbersgat.markermeer` |
| Lanaken-Smeermaas | ja | ja | – | – | `lanaken` |
| Lelystad, Houtribsluis, noord | ja | ja | – | – | `lelystad.houtribsluis.noord` |
| Lelystad, Houtribsluis, zuid | ja | ja | – | – | `lelystad.houtribsluis.zuid` |
| Lemmer, IJsselmeer | ja | ja | – | – | `lemmer.ijsselmeer` |
| Linne beneden | ja | ja | – | – | `linne.stuw.beneden` |
| Lith, boven | ja | ja | – | – | `lith.boven` |
| Lobith, Bovenrijn, Tolkamer | ja | ja | – | – | `lobith.bovenrijn.tolkamer` |
| Maaseik | ja | ja | – | – | `maaseik` |
| Maastricht, Borgharen, Julianakanaal | ja | ja | – | – | `maastricht.borgharen.julianakanaal` |
| Maasvlakte Europahaven | ja | ja | – | – | `maasvlakte.europahaven` |
| Meeswijk veer | ja | ja | – | – | `meeswijk` |
| Megen Dorp | ja | ja | – | – | `megen.maas` |
| Millingen a/d Rijn Pannerdense Kop | ja | ja | – | – | `millingenaanderijn.pannerdensekop` |
| Mook | ja | ja | – | – | `mook` |
| Neer | ja | ja | – | – | `neer` |
| Negenoord | ja | ja | – | – | `negenoord.oost` |
| Nieuw-Vossemeer | ja | ja | – | – | `nieuwvossemeer` |
| Nijkerk, Nijkerkernauw | ja | ja | – | – | `nijkerk.nijkerkernauw` |
| Nijmegen, Waal | ja | ja | – | – | `nijmegen.waal` |
| Olst | ja | ja | – | – | `olst` |
| Ramspolbrug, Ramsdiep | ja | ja | – | – | `ramspolbrug.ramsdiep` |
| Rhenen Grebbeberg | ja | ja | – | – | `rhenen.grebbeberg` |
| Roermond, boven | ja | ja | – | – | `roermond.boven` |
| Rotem | ja | ja | – | – | `rotem` |
| Sambeek, beneden | ja | ja | – | – | `sambeek.beneden` |
| Sambeek, boven | ja | ja | – | – | `sambeek.boven` |
| Sint Pieter Noord | ja | ja | – | – | `maastricht.sintpieter` |
| Stevensweert | ja | ja | – | – | `stevensweert` |
| Swifterbant, Ketelmeer | ja | ja | – | – | `swifterbant.ketelmeer` |
| Tiel Sluis, Waal | ja | ja | – | – | `tiel.sluis.waal` |
| Uikhoven | ja | ja | – | – | `uikhoven` |
| Venlo | ja | ja | – | – | `venlo` |
| Well dorp | ja | ja | – | – | `well` |
| Westervoort IJsselkop | ja | ja | – | – | `westervoort.ijsselkop` |
| Westervoort, 2 | ja | ja | – | – | `westervoort.2` |
| Wijhe | ja | ja | – | – | `wijhe` |
| Zaltbommel | ja | ja | – | – | `zaltbommel` |
| Zutphen, IJssel | ja | ja | – | – | `zutphen.ijssel` |
| Zwartsluis, Zwarte Water | ja | ja | – | – | `zwartsluis.zwartewater` |
| Zwolle, IJssel | ja | ja | – | – | `zwolle.ijssel` |
| Zwolle, Zwarte Water, kanaal | ja | ja | – | – | `zwolle.zwartewater.kanaal` |

## Meting en astronomisch getij (9)

| Meetpunt | Meting | Verwachting | Astronomisch | RWS-grenzen | Code |
|---|:-:|:-:|:-:|:-:|---|
| Botlek Geulhaven | ja | – | ja | – | `botlek.geulhaven` |
| Europoort, Hartelbrug | ja | – | ja | – | `europoort.hartelbrug` |
| IJGeul, 1 | ja | – | ja | – | `ijgeul.1` |
| Maasvlakte Amaliahaven | ja | – | ja | – | `maasvlakte.amaliahaven` |
| Ossenisse | ja | – | ja | – | `ossenisse` |
| Schaar van de Noord | ja | – | ja | – | `schaarvandenoord` |
| Spijkenisse, Oude Maas | ja | – | ja | – | `spijkenisse.oudemaas` |
| Tholen, Bergse Diepsluis, buiten | ja | – | ja | – | `tholen.bergsediepsluis.buiten` |
| Walsoorden | ja | – | ja | – | `walsoorden` |

## Alleen meting (152)

| Meetpunt | Meting | Verwachting | Astronomisch | RWS-grenzen | Code |
|---|:-:|:-:|:-:|:-:|---|
| Aadorp | ja | – | – | – | `aadorp` |
| Aarle Rixtel, Schabbert, beneden | ja | – | – | – | `aarlerixtel.schabbert.beneden` |
| Aarle Rixtel, Schabbert, boven | ja | – | – | – | `aarlerixtel.schabbert.boven` |
| Almen | ja | – | – | – | `almen` |
| Amsterdam, Surinamekade | ja | – | – | – | `amsterdam.surinamekade` |
| Arnhem, Nederrijn | ja | – | – | – | `arnhem.nederrijn` |
| Beek en donk, sluis 6, beneden | ja | – | – | – | `beekendonk.sluis6.beneden` |
| Beek en donk, sluis 6, boven | ja | – | – | – | `beekendonk.sluis6.boven` |
| Breda | ja | – | – | – | `breda` |
| Brouwersdam spuisluis binnen schuif6 | ja | – | – | – | `brouwersdam.spui.binnen.schuif6` |
| Brouwersdam spuisluis buiten schuif2 | ja | – | – | – | `brouwersdam.spui.buiten.schuif2` |
| Buitenhuizen | ja | – | – | – | `buitenhuizen` |
| Bunde, kanaal | ja | – | – | – | `bunde.kanaal` |
| Burgum Burgumerdaam boezem | ja | – | – | – | `burgum.burgumerdaam.boezem` |
| Dalfsen, Vechterweerd | ja | – | – | – | `dalfsen.vechterweerd` |
| Dantziggat Piet Scheveplaat zuid | ja | – | – | – | `dantziggat.pietscheveplaat.zuid` |
| Delden, sluis, beneden | ja | – | – | – | `delden.sluis.beneden` |
| Delden, sluis, boven | ja | – | – | – | `delden.sluis.boven` |
| Delfzijl Oude Eemskanaal Spuisluis | ja | – | – | – | `delfzijl.oudeeemskanaal.spuisluis` |
| Den Helder, veersteiger | ja | – | – | – | `denhelder.veersteiger` |
| Dronten Reevesluis noord | ja | – | – | – | `dronten.reevesluis.vossemeer` |
| Dronten Reevesluis zuid | ja | – | – | – | `dronten.reevesluis.drontermeer` |
| Echt | ja | – | – | – | `echt.kanaal` |
| Eefde, sluis, boven | ja | – | – | – | `eefde.sluis.boven` |
| Eemdijk | ja | – | – | – | `eemdijk` |
| Eibersburen | ja | – | – | – | `eibersburen` |
| Elburg Elburgerbrug | ja | – | – | – | `elburg.elburgerbrug` |
| Empel beneden | ja | – | – | – | `shertogenbosch.empel.maas` |
| Empel, kanaal | ja | – | – | – | `shertogenbosch.empel.kanaal` |
| Erp, sluis 5, beneden | ja | – | – | – | `erp.sluis5.beneden` |
| Erp, sluis 5, boven | ja | – | – | – | `erp.sluis5.boven` |
| Genemuiden | ja | – | – | – | `genemuiden` |
| Grijpskerk Gaarkeuken oost | ja | – | – | – | `grijpskerk.gaarkeuken.oost` |
| Grijpskerk Gaarkeuken west | ja | – | – | – | `grijpskerk.gaarkeuken.west` |
| Groningen | ja | – | – | – | `groningen` |
| Haghorst, sluis 4, beneden | ja | – | – | – | `haghorst.sluis4.beneden` |
| Haghorst, sluis 4, boven | ja | – | – | – | `haghorst.sluis4.boven` |
| Haghorst, sluis 4, schuif1 | ja | – | – | – | `haghorst.sluis4.schuif1` |
| Helmond, aflaat, boven | ja | – | – | – | `helmond.aflaat.boven` |
| Helmond, sluis, aflaat 1 | ja | – | – | – | `helmond.sluis.aflaat1` |
| Helmond, sluis, boven | ja | – | – | – | `helmond.sluis.boven` |
| Hengelo, Koppelleiding | ja | – | – | – | `hengelo.koppelleiding` |
| Hengelo, sluis, beneden | ja | – | – | – | `hengelo.sluis.beneden` |
| Hengelo, sluis, boven | ja | – | – | – | `hengelo.sluis.boven` |
| 's-Hertogenbosch Crevecoeur | ja | – | – | – | `shertogenbosch.crevecoeur` |
| 's-Hertogenbosch Engelen | ja | – | – | – | `shertogenbosch.engelen` |
| 's-Hertogenbosch, Poeldonk, aa | ja | – | – | – | `shertogenbosch.poeldonk.aa` |
| 's-Hertogenbosch, Poeldonk, Zuid-Willemsvaart | ja | – | – | – | `shertogenbosch.poeldonk.zuidwillemsvaart` |
| Holtheme Vecht | ja | – | – | – | `holtheme.vecht` |
| Holwerd vaargeul | ja | – | – | – | `holwerd.vaargeul` |
| IJmuiden, noordersluis, oost | ja | – | – | – | `ijmuiden.noordersluis.oost` |
| Kamperland, Schotsman | ja | – | – | – | `kamperland.schotsman` |
| Kast Zanskreeksluis kolk1 | ja | – | – | – | `kats.zandkreeksluis.kolk1` |
| Lemmer IJsselmeer Woudagemaal | ja | – | – | – | `lemmer.ijsselmeer.woudagemaal` |
| Lemmer stroomkanaal Woudagemaal | ja | – | – | – | `lemmer.woudagemaal.stroomkanaal` |
| Lierop ZuidWillemsvaart Sluis 9 boven | ja | – | – | – | `lierop.sluis9.boven` |
| Lierop, sluis 10, beneden | ja | – | – | – | `lierop.sluis10.beneden` |
| Lierop, sluis 10, boven | ja | – | – | – | `lierop.sluis10.boven` |
| Lixhe Bief Aval | ja | – | – | – | `lixhebiefaval` |
| Lobith, Bovenrijn, haven | ja | – | – | – | `lobith.bovenrijn.haven` |
| Maarssen, kanaal | ja | – | – | – | `maarssen.kanaal` |
| Maasbeemder Greend | ja | – | – | – | `eisdenmazenhove.maesbempdergreend` |
| Maaseik Herenlaak | ja | – | – | – | `herenlaak` |
| Maastricht Sint Pieter zuid | ja | – | – | – | `maastricht.sintpieter.zuid` |
| Malden Maaswaalkanaal Inlaat Teersesluispolder | ja | – | – | – | `malden.maaswaalkanaal.inlaatteersesluispolder` |
| Markelo | ja | – | – | – | `markelo` |
| Markermeer Trintelzand | ja | – | – | – | `markermeer.trintelzand` |
| Markermeer, midden | ja | – | – | – | `markermeer.midden` |
| Maurik Mauriksewetering | ja | – | – | – | `maurik.mauriksewetering` |
| Meijel Stuw Katsberg beneden | ja | – | – | – | `meijel.kanaal.beneden` |
| Meijel Stuw Katsberg boven | ja | – | – | – | `meijel.kanaal.boven` |
| Meppel, hoofdvaart | ja | – | – | – | `meppel.hoofdvaart` |
| Nederweert, sluis 15, boven | ja | – | – | – | `nederweert.sluis15.boven` |
| Nederweert, sluis 15, voedingskanaal | ja | – | – | – | `nederweert.sluis15.voedingskanaal` |
| Nederweert-Eind | ja | – | – | – | `nederweerteind.noordervaart` |
| Negenoord, west | ja | – | – | – | `negenoord.west` |
| Nieuwegein, Doorslag | ja | – | – | – | `nieuwegein.doorslag` |
| Nieuwegein, lekkanaal | ja | – | – | – | `nieuwegein.lekkanaal` |
| Nijkerk, Nuldernauw | ja | – | – | – | `nijkerk.nuldernauw` |
| Nijmegen Maaswaalkanaal Inlaat Landsweijer | ja | – | – | – | `nijmegen.maaswaalkanaal.inlaatlandsweijer` |
| Nijmegen Maaswaalkanaal Inlaat Weurt | ja | – | – | – | `nijmegen.maaswaalkanaal.inlaatweurt` |
| Ommen, Ommerkanaal | ja | – | – | – | `ommen.ommerkanaal` |
| Ommen, Vecht | ja | – | – | – | `ommen.vecht` |
| Oosterhout, Marksluis, beneden | ja | – | – | – | `oosterhout.marksluis.beneden` |
| Oosterhout, Marksluis, boven | ja | – | – | – | `oosterhout.marksluis.boven` |
| Oosterhout, sluis 1, boven | ja | – | – | – | `oosterhout.sluis1.boven` |
| Oosterhout, sluis 1, spuikanaal | ja | – | – | – | `oosterhout.sluis1.spuikanaal` |
| Panheel boven | ja | – | – | – | `panheel.sluis.boven` |
| Pannerden, regelwerk, beneden | ja | – | – | – | `pannerden.regelwerk.beneden` |
| Pannerden, regelwerk, boven | ja | – | – | – | `pannerden.regelwerk.boven` |
| Ramspolkering Ketelmeerzijde | ja | – | – | – | `ramspolkering.ketelmeer` |
| Rijswijk Drielandenpunt | ja | – | – | – | `rijswijk.drielandenpunt` |
| Rijswijk, Betuwepand | ja | – | – | – | `rijswijk.betuwepand` |
| Rilland Bathse spuisluis binnen | ja | – | – | – | `rilland.bathsespuisluis.binnen` |
| Rilland Bathse spuisluis buiten | ja | – | – | – | `rilland.bathsespuisluis.buiten` |
| Rilland, Antwerps kanaalpand | ja | – | – | – | `rilland.antwerpskanaalpand` |
| Rilland, Bathsebrug | ja | – | – | – | `rilland.bathsebrug` |
| Roggebotbrug | ja | – | – | – | `roggebotsluis.roggebotbrug` |
| Rosmalen Hinthamsluis beneden | ja | – | – | – | `rosmalen.hinthamsluis.beneden` |
| Rosmalen Hinthamsluis boven | ja | – | – | – | `rosmalen.hinthamsluis.boven` |
| Rotterdam IJzerwerkerkade | ja | – | – | – | `rotterdam.ijzerwerkerkade` |
| Rotterdamsehoek IJsselmeer | ja | – | – | – | `rotterdamsehoek.ijsselmeer` |
| Sas van Gent | ja | – | – | – | `sasvangent` |
| Schijndel, sluis, beneden | ja | – | – | – | `schijndel.sluis.beneden` |
| Schijndel, sluis, boven | ja | – | – | – | `schijndel.sluis.boven` |
| Schijndel, sluis, spuikanaal | ja | – | – | – | `schijndel.sluis.spuikanaal` |
| Slochtersluis | ja | – | – | – | `slochtersluis.boven` |
| Smeermaas, Zuid-Willemsvaart | ja | – | – | – | `smeermaas.zuidwillemsvaart` |
| Someren, sluis 11, beneden | ja | – | – | – | `someren.sluis11.beneden` |
| Someren, sluis 11, boven | ja | – | – | – | `someren.sluis11.boven` |
| Someren, sluis 12, beneden | ja | – | – | – | `someren.sluis12.beneden` |
| Someren, sluis 12, boven | ja | – | – | – | `someren.sluis12.boven` |
| Someren, sluis 13 | ja | – | – | – | `someren.sluis13` |
| Someren, sluis 13, beneden | ja | – | – | – | `someren.sluis13.beneden` |
| Someren, sluis 13, boven | ja | – | – | – | `someren.sluis13.boven` |
| Spaanjerd | ja | – | – | – | `spaanjerd` |
| Stavoren gemaal Hoogland buiten | ja | – | – | – | `stavoren.gemaalhoogland.buiten` |
| Terherne beneden | ja | – | – | – | `terherne.beneden` |
| Terherne boven | ja | – | – | – | `terherne.boven` |
| Termunterzijl Gemaal Rozema buiten | ja | – | – | – | `termunterzijl.waddenzee` |
| Terneuzen, Sluiskilbrug | ja | – | – | – | `terneuzen.sluiskilbrug` |
| Terneuzen, westsluis, buiten | ja | – | – | – | `terneuzen.westsluis.buiten` |
| Tiel Sluis, kanaal | ja | – | – | – | `tiel.sluis.kanaal` |
| Tilburg, sluis 2, beneden | ja | – | – | – | `tilburg.sluis2.beneden` |
| Tilburg, sluis 2, boven | ja | – | – | – | `tilburg.sluis2.boven` |
| Tilburg, sluis 3, beneden | ja | – | – | – | `tilburg.sluis3.beneden` |
| Tilburg, sluis 3, boven | ja | – | – | – | `tilburg.sluis3.boven` |
| Uithuizerwad | ja | – | – | – | `uithuizerwad` |
| Veessen Wapenveld | ja | – | – | – | `veessen` |
| Veghel, sluis 4, beneden | ja | – | – | – | `veghel.sluis4.beneden` |
| Veghel, sluis 4, boven | ja | – | – | – | `veghel.sluis4.boven` |
| Velsen Zuid Velsertunnel | ja | – | – | – | `velsenzuid.velsertunnel` |
| Waalwijk | ja | – | – | – | `waalwijk` |
| Weert, Lozen | ja | – | – | – | `weert.lozen` |
| Weert, sluis 16, beneden | ja | – | – | – | `weert.sluis16.beneden` |
| Weert, sluis 16, boven | ja | – | – | – | `weert.sluis16.boven` |
| Weesp, Amsterdam-Rijnkanaal | ja | – | – | – | `weesp.amsterdamrijnkanaal` |
| Werkendam, Binnen Kievitswaard | ja | – | – | – | `werkendam.binnenkievitswaard` |
| Werkendam, Happen Hennip | ja | – | – | – | `werkendam.happenhennip` |
| Werkendam, Kleine Zalm | ja | – | – | – | `werkendam.kleinezalm` |
| Werkendam, Kooike | ja | – | – | – | `werkendam.kooike` |
| Werkendam, Middelste Kievitswaard | ja | – | – | – | `werkendam.middelstekievitswaard` |
| Werkendam, Steenenmuur | ja | – | – | – | `werkendam.steenenmuur` |
| Werkendam, Steurgat | ja | – | – | – | `werkendam.steurgat` |
| Werkendam, Vogelenzang | ja | – | – | – | `werkendam.vogelenzang` |
| Westervoort, Hondsbroeksche Pleij, IJssel | ja | – | – | – | `westervoort.hondsbroekschepleij.ijssel` |
| Wijk bij Duurstede, Amsterdam-Rijnkanaal | ja | – | – | – | `wijkbijduurstede.amsterdamrijnkanaal` |
| Willemstad, Volkerak | ja | – | – | – | `willemstad.volkerak` |
| Wilsum | ja | – | – | – | `wilsum` |
| Zoelen Beuningengemaal | ja | – | – | – | `zoelen.beuningengemaal` |
| Zuidland, Spui | ja | – | – | – | `zuidland.spui` |
| Zwartsluis, Meppelerdiep | ja | – | – | – | `zwartsluis.meppelerdiep` |
