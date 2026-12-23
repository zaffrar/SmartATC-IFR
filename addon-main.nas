# SmartATC IFR v2.6 - Bilingual (EN / FR) ATC for FlightGear 2024.1

var smart_atc = {
    lang: "fr",
    window: nil,
    canvas: nil,
    root: nil,
    btnGroup: nil,
    ui: {},
    mainTimer: nil,
    delayTimer: nil,
    autoOpenTimer: nil,
    keyListener: nil,
    initialized: 0,
    phase: "GATE",
    controller: "SOL / GROUND",
    lastMsg: "Bienvenue sur SmartATC IFR. Demandez la clairance et le demarrage.",
    dep: "----",
    arr: "----",
    depRwy: "",
    mcduRwy: "",
    activeRwy: "",
    cruiseAlt: 30000,
    arrElevFt: 0,
    clearedAlt: 0,
    descentStep: 0,
    altWarnedFor: -1,
    windAdvised: 0,
    windSuggestedRwy: "",
    forceMcduRwy: 0,
    speed250Done: 0,
    pendingHold: 0,
    lastButtonsSig: "",

    getStr: func(path, fallback) {
        var v = getprop(path);
        if (v == nil) return fallback;
        var s = "" ~ v;
        return (s == "") ? fallback : s;
    },
    getNum: func(path, fallback) {
        var v = getprop(path);
        if (v == nil) return fallback;
        return v + 0;
    },
    tr: func(frTxt, enTxt) {
        return (smart_atc.lang == "en") ? enTxt : frTxt;
    },
    altFt: func { return smart_atc.getNum("/position/altitude-ft", 0); },
    aglArrFt: func {
        var a = smart_atc.altFt() - smart_atc.arrElevFt;
        return (a < 0) ? 0 : a;
    },
    iasKt: func { return smart_atc.getNum("/velocities/airspeed-kt", 0); },
    onGround: func { return smart_atc.getNum("/gear/gear[0]/wow", 1) > 0; },
    qnhHpa: func {
        return math.round(smart_atc.getNum("/environment/pressure-sea-level-inhg", 29.92) * 33.8639);
    },
    windDir: func { return math.round(smart_atc.getNum("/environment/wind-from-heading-deg", 0)); },
    windKt: func { return math.round(smart_atc.getNum("/environment/wind-speed-kt", 0)); },
    say: func(frMsg, enMsg) {
        var msg = smart_atc.tr(frMsg, enMsg);
        smart_atc.lastMsg = msg;
        setprop("/sim/sound/voices/atc", msg);
        gui.popupTip("SmartATC : " ~ msg, 15);
        smart_atc.updateUI(0);
    }
};

smart_atc.refreshFlightPlan = func {
    smart_atc.dep = smart_atc.getStr("/autopilot/route-manager/departure/airport", "----");
    smart_atc.arr = smart_atc.getStr("/autopilot/route-manager/destination/airport", "----");
    smart_atc.depRwy = smart_atc.getStr("/autopilot/route-manager/departure/runway", "");
    smart_atc.mcduRwy = smart_atc.getStr("/autopilot/route-manager/destination/runway", "");
    var crz = smart_atc.getNum("/autopilot/route-manager/cruise/altitude-ft", 30000);
    smart_atc.cruiseAlt = (crz >= 4000) ? crz : 30000;
    if (smart_atc.arr != "----") {
        var info = airportinfo(smart_atc.arr);
        if (info != nil and info.elevation != nil) {
            smart_atc.arrElevFt = math.round(info.elevation * M2FT);
        }
    }
    if (smart_atc.activeRwy == "" and smart_atc.mcduRwy != "") {
        smart_atc.activeRwy = smart_atc.mcduRwy;
    }
};

smart_atc.distToArrNm = func {
    if (smart_atc.arr == "----") return -1;
    var info = airportinfo(smart_atc.arr);
    if (info == nil) return -1;
    var pos = geo.aircraft_position();
    var dst = geo.Coord.new().set_latlon(info.lat, info.lon);
    return pos.distance_to(dst) * M2NM;
};

smart_atc.bestWindRunway = func(icao) {
    if (icao == nil or icao == "" or icao == "----") return "";
    var info = airportinfo(icao);
    if (info == nil or info.runways == nil) return "";
    var wdir = smart_atc.windDir();
    var best = "";
    var bestDiff = 999;
    foreach (var id; keys(info.runways)) {
        var r = info.runways[id];
        if (r == nil or r.heading == nil) continue;
        var diff = math.abs(geo.normdeg180(r.heading - wdir));
        if (diff < bestDiff) {
            bestDiff = diff;
            best = id;
        }
    }
    return best;
};

smart_atc.crosswindKt = func(icao, rwyId) {
    if (icao == nil or rwyId == "" or rwyId == nil) return 0;
    var info = airportinfo(icao);
    if (info == nil or info.runways == nil) return 0;
    var r = info.runways[rwyId];
    if (r == nil or r.heading == nil) return 0;
    var angleRad = (smart_atc.windDir() - r.heading) * D2R;
    return math.round(math.abs(smart_atc.windKt() * math.sin(angleRad)));
};

smart_atc.todDistanceNm = func {
    var heightToLose = smart_atc.altFt() - (smart_atc.arrElevFt + 2000);
    if (heightToLose < 0) heightToLose = 0;
    return (heightToLose / 1000.0) * 3.5 + 14.0;
};

smart_atc.scheduleDelay = func(sec, fn) {
    if (smart_atc.delayTimer != nil) {
        smart_atc.delayTimer.stop();
        smart_atc.delayTimer = nil;
    }
    smart_atc.pendingHold = 1;
    smart_atc.delayTimer = maketimer(sec, func {
        smart_atc.delayTimer.stop();
        smart_atc.delayTimer = nil;
        smart_atc.pendingHold = 0;
        fn();
    });
    smart_atc.delayTimer.singleShot = 1;
    smart_atc.delayTimer.start();
};

smart_atc.toggleLang = func {
    smart_atc.lang = (smart_atc.lang == "fr") ? "en" : "fr";
    if (smart_atc.phase == "GATE") {
        smart_atc.lastMsg = smart_atc.tr(
            "Bienvenue sur SmartATC IFR. Demandez la clairance et le demarrage.",
            "Welcome to SmartATC IFR. Request clearance and engine start."
        );
    }
    smart_atc.lastButtonsSig = "";
    smart_atc.updateUI(1);
};

smart_atc.cmdClearanceStart = func {
    smart_atc.refreshFlightPlan();
    var rwy = (smart_atc.depRwy != "") ? smart_atc.depRwy : smart_atc.bestWindRunway(smart_atc.dep);
    var q = smart_atc.qnhHpa();
    smart_atc.phase = "STARTUP";
    smart_atc.controller = smart_atc.tr("SOL / DELIVERY", "DELIVERY / GROUND");
    smart_atc.say(
        smart_atc.dep ~ " Sol, clairance IFR approuvee vers " ~ smart_atc.arr ~ ", piste prevue " ~ rwy ~ ", QNH " ~ q ~ " hPa. Demarrage moteurs approuve.",
        smart_atc.dep ~ " Ground, cleared IFR to " ~ smart_atc.arr ~ ", expected runway " ~ rwy ~ ", QNH " ~ q ~ " hPa. Startup approved."
    );
};

smart_atc.cmdTaxi = func {
    smart_atc.refreshFlightPlan();
    var rwy = (smart_atc.depRwy != "") ? smart_atc.depRwy : smart_atc.bestWindRunway(smart_atc.dep);
    smart_atc.phase = "TAXI";
    smart_atc.controller = smart_atc.tr("SOL", "GROUND");
    smart_atc.say(
        "Roulez vers le point d'arret piste " ~ rwy ~ ". Rappelez pret a l'entree de piste.",
        "Taxi to holding point runway " ~ rwy ~ ". Report ready for departure."
    );
};

smart_atc.cmdLineUp = func {
    smart_atc.refreshFlightPlan();
    var rwy = (smart_atc.depRwy != "") ? smart_atc.depRwy : smart_atc.bestWindRunway(smart_atc.dep);
    smart_atc.controller = smart_atc.tr("TOUR", "TOWER");
    if (math.mod(int(smart_atc.windDir() + smart_atc.qnhHpa()), 3) == 0 and !smart_atc.pendingHold) {
        smart_atc.say(
            "Trafic en courte finale, maintenez au point d'arret piste " ~ rwy ~ " 10 secondes.",
            "Traffic on short final, hold short runway " ~ rwy ~ " for 10 seconds."
        );
        smart_atc.scheduleDelay(10, func {
            smart_atc.phase = "LINEUP";
            smart_atc.say(
                "Trafic degage, alignez-vous piste " ~ rwy ~ " et attendez clairance decollage.",
                "Traffic clear, line up and wait runway " ~ rwy ~ "."
            );
        });
        return;
    }
    smart_atc.phase = "LINEUP";
    smart_atc.say(
        "Alignez-vous piste " ~ rwy ~ " et attendez l'autorisation de decollage.",
        "Line up and wait runway " ~ rwy ~ "."
    );
};

smart_atc.cmdTakeoff = func {
    smart_atc.refreshFlightPlan();
    var rwy = (smart_atc.depRwy != "") ? smart_atc.depRwy : smart_atc.bestWindRunway(smart_atc.dep);
    smart_atc.phase = "CLIMB";
    smart_atc.clearedAlt = 10000;
    smart_atc.controller = smart_atc.tr("TOUR / DEPART", "TOWER / DEPARTURE");
    smart_atc.say(
        "Vent " ~ smart_atc.windDir() ~ " degres " ~ smart_atc.windKt() ~ " kt, piste " ~ rwy ~ " autorise decollage. Montee initiale FL100.",
        "Wind " ~ smart_atc.windDir() ~ " degrees " ~ smart_atc.windKt() ~ " kt, runway " ~ rwy ~ " cleared for takeoff. Initial climb FL100."
    );
};

smart_atc.cmdClimbStep = func {
    if (smart_atc.clearedAlt < smart_atc.cruiseAlt) {
        smart_atc.clearedAlt += 8000;
        if (smart_atc.clearedAlt > smart_atc.cruiseAlt) smart_atc.clearedAlt = smart_atc.cruiseAlt;
        var fl = int(smart_atc.clearedAlt / 100);
        smart_atc.controller = smart_atc.tr("CONTROLE EN ROUTE", "CENTER");
        smart_atc.say("Poursuivez montee vers FL" ~ fl ~ ".", "Climb and maintain FL" ~ fl ~ ".");
    } else {
        smart_atc.phase = "CRUISE";
        var flc = int(smart_atc.cruiseAlt / 100);
        smart_atc.say("Maintenez niveau de croisiere FL" ~ flc ~ ".", "Maintain cruise level FL" ~ flc ~ ".");
    }
};

smart_atc.cmdStartDescent = func {
    smart_atc.phase = "DESCENT";
    smart_atc.controller = smart_atc.tr("CONTROLE / APPROCHE", "CENTER / APPROACH");
    var alt = smart_atc.altFt();
    var dist = smart_atc.distToArrNm();
    var floorAlt = int(math.round((smart_atc.arrElevFt + 3000) / 100.0) * 100);
    var profileAlt = (dist > 0) ? (smart_atc.arrElevFt + dist * 300.0) : (alt - 8000);
    var rawTarget = (profileAlt < alt - 3000) ? profileAlt : (alt - 6000);
    var target = int(math.round(rawTarget / 100.0) * 100);
    if (target < floorAlt) target = floorAlt;
    if (smart_atc.clearedAlt > 0 and target >= smart_atc.clearedAlt) return;
    smart_atc.clearedAlt = target;
    smart_atc.descentStep = 1;
    smart_atc.altWarnedFor = -1;
    if (target >= 10000) {
        var fl = int(target / 100);
        smart_atc.say(
            "Descendez vers FL" ~ fl ~ " (objectif 2000 ft sol a 6.5 NM).",
            "Descend and maintain FL" ~ fl ~ " (target 2000 ft AGL at 6.5 NM)."
        );
    } else {
        smart_atc.say(
            "Descendez vers " ~ target ~ " ft, QNH " ~ smart_atc.qnhHpa() ~ " hPa.",
            "Descend and maintain " ~ target ~ " ft, QNH " ~ smart_atc.qnhHpa() ~ " hPa."
        );
    }
};

smart_atc.cmdApproach = func {
    var rwy = (smart_atc.activeRwy != "") ? smart_atc.activeRwy : smart_atc.bestWindRunway(smart_atc.arr);
    smart_atc.phase = "APPROACH";smart_atc.controller = smart_atc.tr("APPROCHE", "APPROACH");
smart_atc.say(
"Autorise approche ILS piste " ~ rwy ~ ", QNH " ~ smart_atc.qnhHpa() ~ " hPa. Visez 2000 ft sol vers 6.5 NM.",
"Cleared ILS approach runway " ~ rwy ~ ", QNH " ~ smart_atc.qnhHpa() ~ " hPa. Target 2000 ft AGL at 6.5 NM."
);
};
smart_atc.cmdLanding = func {
var rwy = (smart_atc.activeRwy != "") ? smart_atc.activeRwy : smart_atc.bestWindRunway(smart_atc.arr);
smart_atc.phase = "FINAL";
smart_atc.controller = smart_atc.tr("TOUR", "TOWER");
smart_atc.say(
"Vent " ~ smart_atc.windDir() ~ " degres " ~ smart_atc.windKt() ~ " kt, autorise atterrissage piste " ~ rwy ~ ".",
"Wind " ~ smart_atc.windDir() ~ " degrees " ~ smart_atc.windKt() ~ " kt, cleared to land runway " ~ rwy ~ "."
);
};
smart_atc.cmdAcceptWindRwy = func {
if (smart_atc.windSuggestedRwy != "") {
smart_atc.activeRwy = smart_atc.windSuggestedRwy;
smart_atc.windSuggestedRwy = "";
smart_atc.say(
"Changement confirme : piste en service " ~ smart_atc.activeRwy ~ ".",
"Runway change confirmed: active runway " ~ smart_atc.activeRwy ~ "."
);
}
};
smart_atc.cmdKeepMcduRwy = func {
smart_atc.forceMcduRwy = 1;
smart_atc.windSuggestedRwy = "";
if (smart_atc.mcduRwy != "") smart_atc.activeRwy = smart_atc.mcduRwy;
smart_atc.say(
"Bien recu, piste MCDU " ~ smart_atc.activeRwy ~ " maintenue.",
"Roger, keeping MCDU runway " ~ smart_atc.activeRwy ~ "."
);
};
smart_atc.cmdGoAround = func {
smart_atc.phase = "CLIMB";
smart_atc.clearedAlt = smart_atc.arrElevFt + 4000;
smart_atc.controller = smart_atc.tr("TOUR / DEPART", "TOWER / DEPARTURE");
smart_atc.say(
"Remise des gaz recue. Montez dans l'axe vers " ~ smart_atc.clearedAlt ~ " ft.",
"Go-around acknowledged. Climb straight ahead to " ~ smart_atc.clearedAlt ~ " ft."
);
};
smart_atc.cmdTaxiGate = func {
smart_atc.phase = "PARKED";
smart_atc.controller = smart_atc.tr("SOL", "GROUND");
smart_atc.say(
"Bienvenue a " ~ smart_atc.arr ~ ". Piste degagee, roulez vers le parking.",
"Welcome to " ~ smart_atc.arr ~ ". Runway vacated, taxi to gate."
);
};
smart_atc.cmdReset = func {
smart_atc.phase = "GATE";
smart_atc.controller = smart_atc.tr("SOL / DELIVERY", "DELIVERY / GROUND");
smart_atc.clearedAlt = 0;
smart_atc.descentStep = 0;
smart_atc.windAdvised = 0;
smart_atc.windSuggestedRwy = "";
smart_atc.forceMcduRwy = 0;
smart_atc.speed250Done = 0;
smart_atc.say(
"Nouveau vol initialise. Demandez la clairance quand vous etes pret.",
"New flight initialized. Request clearance when ready."
);
};
smart_atc.cmdAtis = func {
var target = (smart_atc.phase == "GATE" or smart_atc.phase == "STARTUP" or smart_atc.phase == "TAXI") ? smart_atc.dep : smart_atc.arr;
var best = smart_atc.bestWindRunway(target);
smart_atc.say(
"Info " ~ target ~ " : vent " ~ smart_atc.windDir() ~ " deg / " ~ smart_atc.windKt() ~ " kt, QNH " ~ smart_atc.qnhHpa() ~ " hPa, piste vent " ~ best ~ ".",
"Info " ~ target ~ ": wind " ~ smart_atc.windDir() ~ " deg / " ~ smart_atc.windKt() ~ " kt, QNH " ~ smart_atc.qnhHpa() ~ " hPa, wind runway " ~ best ~ "."
);
};
smart_atc.addBtnCard = func(y, label, sub, cb, isAmber) {
var g = smart_atc.btnGroup.createChild("group").setTranslation(16, y);
var fillR = isAmber ? 0.22 : 0.08;
var fillG = isAmber ? 0.14 : 0.15;
var fillB = isAmber ? 0.05 : 0.24;
var hoverR = isAmber ? 0.30 : 0.13;
var hoverG = isAmber ? 0.20 : 0.24;
var hoverB = isAmber ? 0.08 : 0.37;
var strR = isAmber ? 0.94 : 0.22;
var strG = isAmber ? 0.66 : 0.72;
var strB = isAmber ? 0.20 : 0.98;
var box = g.createChild("path")
.rect(0, 0, 588, 48, {"border-radius": 8})
.setColorFill(fillR, fillG, fillB, 1.0)
.setStrokeLineWidth(1.3)
.setColor(strR, strG, strB, 1.0);
g.createChild("text")
.setFont("LiberationFonts/LiberationSans-Bold.ttf")
.setFontSize(14, 1.0)
.setColor(0.97, 0.99, 1.0, 1.0)
.setAlignment("left-top")
.setTranslation(16, 7)
.setText(label);
g.createChild("text")
.setFont("LiberationFonts/LiberationSans-Regular.ttf")
.setFontSize(11.5, 1.0)
.setColor(0.68, 0.79, 0.90, 1.0)
.setAlignment("left-top")
.setTranslation(16, 26)
.setText(sub);
g.addEventListener("mouseenter", func { box.setColorFill(hoverR, hoverG, hoverB, 1.0); });
g.addEventListener("mouseleave", func { box.setColorFill(fillR, fillG, fillB, 1.0); });
g.addEventListener("click", func { cb(); });
};
smart_atc.drawButtons = func {
if (smart_atc.root == nil) return;
if (smart_atc.btnGroup != nil) smart_atc.btnGroup.del();
smart_atc.btnGroup = smart_atc.root.createChild("group");
var p = smart_atc.phase;
var agl = smart_atc.aglArrFt();
var dist = smart_atc.distToArrNm();
var y = 178;
if (p == "GATE") {
smart_atc.addBtnCard(y, smart_atc.tr("Clairance & Demarrage moteurs", "Clearance & Engine Start"), smart_atc.tr("Obtenir QNH et piste prevue", "Get QNH and expected runway"), smart_atc.cmdClearanceStart, 0);
y += 56;
smart_atc.addBtnCard(y, smart_atc.tr("ATIS / Vent depart", "Departure ATIS / Wind"), smart_atc.tr("Conditions actuelles au sol", "Current ground weather"), smart_atc.cmdAtis, 0);
} else if (p == "STARTUP") {
smart_atc.addBtnCard(y, smart_atc.tr("Demander Roulage (Taxi)", "Request Taxi"), smart_atc.tr("Vers point d'arret piste depart", "To departure holding point"), smart_atc.cmdTaxi, 0);
} else if (p == "TAXI") {
smart_atc.addBtnCard(y, smart_atc.tr("Pret au point d'arret (Alignement)", "Ready at Holding Point (Line Up)"), smart_atc.tr("Entrer sur la piste et attendre", "Enter runway and wait"), smart_atc.cmdLineUp, 0);
} else if (p == "LINEUP") {
smart_atc.addBtnCard(y, smart_atc.tr("Demander Autorisation Decollage", "Request Takeoff Clearance"), smart_atc.tr("Montee initiale FL100", "Initial climb FL100"), smart_atc.cmdTakeoff, 0);
} else if (p == "CLIMB") {
smart_atc.addBtnCard(y, smart_atc.tr("Demander niveau superieur", "Request Higher Level"), smart_atc.tr("Palier suivant (auto si proche)", "Next step (auto when close)"), smart_atc.cmdClimbStep, 0);
y += 56;
smart_atc.addBtnCard(y, smart_atc.tr("Demander descente anticipee", "Request Early Descent"), smart_atc.tr("Passer en phase de descente", "Switch to descent phase"), smart_atc.cmdStartDescent, 0);
} else if (p == "CRUISE") {
var tod = math.round(smart_atc.todDistanceNm());
smart_atc.addBtnCard(y, smart_atc.tr("Demander debut de descente", "Request Descent Now"), smart_atc.tr("TOD auto : " ~ tod ~ " NM", "Auto TOD: " ~ tod ~ " NM"), smart_atc.cmdStartDescent, 0);
y += 56;
smart_atc.addBtnCard(y, smart_atc.tr("ATIS / Vent arrivee", "Arrival ATIS / Wind"), smart_atc.tr("Verifier piste et QNH", "Check runway and QNH"), smart_atc.cmdAtis, 0);
} else if (p == "DESCENT" or p == "APPROACH" or p == "FINAL") {
if (p == "DESCENT") {
smart_atc.addBtnCard(y, smart_atc.tr("Demander autorisation ILS", "Request ILS Approach"), smart_atc.tr("Objectif 2000 ft sol a 6.5 NM", "Target 2000 ft AGL at 6.5 NM"), smart_atc.cmdApproach, 0);
y += 56;
} else if (p == "APPROACH") {
smart_atc.addBtnCard(y, smart_atc.tr("Etabli ILS : Demander atterrissage", "ILS Established: Request Landing"), smart_atc.tr("Clairance finale piste " ~ smart_atc.activeRwy, "Final clearance runway " ~ smart_atc.activeRwy), smart_atc.cmdLanding, 0);
y += 56;
}
if (smart_atc.windSuggestedRwy != "") {
smart_atc.addBtnCard(y, smart_atc.tr("Accepter piste vent " ~ smart_atc.windSuggestedRwy, "Accept Wind Runway " ~ smart_atc.windSuggestedRwy), smart_atc.tr("Recommandee selon le vent", "Recommended for wind"), smart_atc.cmdAcceptWindRwy, 0);
y += 56;
smart_atc.addBtnCard(y, smart_atc.tr("Garder piste MCDU " ~ smart_atc.mcduRwy, "Keep MCDU Runway " ~ smart_atc.mcduRwy), smart_atc.tr("Conserver votre plan de vol", "Keep your flight plan"), smart_atc.cmdKeepMcduRwy, 0);
y += 56;
}
if (agl <= 5000 and dist >= 0 and dist <= 25) {
smart_atc.addBtnCard(y, smart_atc.tr("Remise des gaz (si vous voulez)", "Go-Around (if you want)"), smart_atc.tr("Optionnel : remonter a 4000 ft sol", "Optional: climb to 4000 ft AGL"), smart_atc.cmdGoAround, 1);
}
} else if (p == "LANDED") {
smart_atc.addBtnCard(y, smart_atc.tr("Piste degagee : Roulage parking", "Runway Vacated: Taxi to Gate"), smart_atc.tr("Quitter la frequence tour", "Leave tower frequency"), smart_atc.cmdTaxiGate, 0);
} else if (p == "PARKED") {
smart_atc.addBtnCard(y, smart_atc.tr("Reinitialiser pour nouveau vol", "Reset for New Flight"), smart_atc.tr("Retour a l'etape porte", "Return to gate stage"), smart_atc.cmdReset, 0);
}
};
smart_atc.update = func {
    smart_atc.refreshFlightPlan();
    var alt = smart_atc.altFt();
    var agl = smart_atc.aglArrFt();
    var dist = smart_atc.distToArrNm();
    var ground = smart_atc.onGround();

    if (!ground and (smart_atc.phase == "GATE" or smart_atc.phase == "STARTUP" or smart_atc.phase == "TAXI" or smart_atc.phase == "LINEUP")) {
        smart_atc.phase = "CLIMB";
        if (smart_atc.clearedAlt < 10000) smart_atc.clearedAlt = 10000;
        smart_atc.say("Decollage detecte. Poursuivez montee vers FL100.", "Airborne detected. Climb and maintain FL100.");
    }
    if (smart_atc.phase == "CLIMB" and !ground) {
        if (alt >= smart_atc.clearedAlt - 900 and smart_atc.clearedAlt < smart_atc.cruiseAlt) {
            smart_atc.cmdClimbStep();
        } else if (alt >= smart_atc.cruiseAlt - 400) {
            smart_atc.phase = "CRUISE";
            var flc = int(smart_atc.cruiseAlt / 100);
            smart_atc.say("Niveau de croisiere FL" ~ flc ~ " atteint.", "Cruise level FL" ~ flc ~ " reached.");
        }
    }
    if (dist > 25 and dist <= 70 and !smart_atc.windAdvised and !smart_atc.forceMcduRwy and smart_atc.arr != "----") {
        smart_atc.windAdvised = 1;
        var suggested = smart_atc.bestWindRunway(smart_atc.arr);
        var xw = smart_atc.crosswindKt(smart_atc.arr, smart_atc.activeRwy);
        var tw = 0;
        var aInfo = airportinfo(smart_atc.arr);
        if (aInfo != nil and aInfo.runways != nil and aInfo.runways[smart_atc.activeRwy] != nil) {
            var rHdg = aInfo.runways[smart_atc.activeRwy].heading;
            if (rHdg != nil) {
                var comp = smart_atc.windKt() * math.cos((smart_atc.windDir() - rHdg) * D2R);
                if (comp < 0) tw = math.round(-comp);
            }
        }
        if (suggested != "" and smart_atc.activeRwy != "" and (xw >= 15 or tw > 6)) {
            smart_atc.windSuggestedRwy = suggested;
            smart_atc.say(
                "Alerte vent arrivee (" ~ xw ~ " kt travers, " ~ tw ~ " kt arriere) : piste " ~ suggested ~ " recommandee. Vous pouvez changer ou garder la " ~ smart_atc.activeRwy ~ ".",
                "Arrival wind advisory (" ~ xw ~ " kt crosswind, " ~ tw ~ " kt tailwind): runway " ~ suggested ~ " recommended. You may switch or keep " ~ smart_atc.activeRwy ~ "."
            );
        }
    }
    if (smart_atc.phase == "CRUISE" and dist > 20 and dist <= smart_atc.todDistanceNm()) {
        smart_atc.cmdStartDescent();
    }
    if ((smart_atc.phase == "DESCENT" or smart_atc.phase == "APPROACH" or smart_atc.phase == "FINAL") and !ground) {
        if (agl <= 10200 and !smart_atc.speed250Done) {
            smart_atc.speed250Done = 1;
            smart_atc.say("Passant 10000 ft sol, reduisez a 250 kt max, QNH " ~ smart_atc.qnhHpa() ~ " hPa.", "Passing 10000 ft AAL, reduce speed to 250 kt max, QNH " ~ smart_atc.qnhHpa() ~ " hPa.");
        }
        var floorAlt = int(math.round((smart_atc.arrElevFt + 3000) / 100.0) * 100);
        if (smart_atc.phase == "DESCENT" and smart_atc.clearedAlt > 0 and alt < smart_atc.clearedAlt - 350 and smart_atc.altWarnedFor != smart_atc.clearedAlt) {
            smart_atc.altWarnedFor = smart_atc.clearedAlt;
            smart_atc.say(
                "Rappel : vous n'etes pas a la bonne altitude (" ~ smart_atc.clearedAlt ~ " ft).",
                "Reminder: you are not at your cleared altitude (" ~ smart_atc.clearedAlt ~ " ft)."
            );
        }
        if (smart_atc.phase == "DESCENT" and alt <= smart_atc.clearedAlt + 900 and smart_atc.clearedAlt > floorAlt and dist > 12) {
            smart_atc.cmdStartDescent();
        }
        if (smart_atc.phase == "DESCENT" and dist > 0 and dist <= 18) smart_atc.cmdApproach();
        if (smart_atc.phase == "APPROACH" and dist > 0 and dist <= 8) smart_atc.cmdLanding();
    }
    if ((smart_atc.phase == "FINAL" or smart_atc.phase == "APPROACH") and ground and smart_atc.iasKt() < 75) {
        smart_atc.phase = "LANDED";
        smart_atc.say("Atterrissage confirme a " ~ smart_atc.arr ~ ". Degagez la piste.", "Touchdown confirmed at " ~ smart_atc.arr ~ ". Vacate runway.");
    }
    smart_atc.updateUI(0);
};
smart_atc.updateUI = func(forceBtns) {
if (smart_atc.window == nil) return;
var dist = smart_atc.distToArrNm();
var dTxt = (dist >= 0) ? (sprintf("%.1f", dist) ~ " NM") : "-- NM";
var rwyTxt = (smart_atc.activeRwy != "") ? smart_atc.activeRwy : "--";
smart_atc.ui.langBtn.setText((smart_atc.lang == "fr") ? "FR | en" : "EN | fr");
smart_atc.ui.phase.setText(smart_atc.phase);
smart_atc.ui.dep.setText(smart_atc.dep);
smart_atc.ui.arr.setText(smart_atc.arr);
smart_atc.ui.dist.setText(dTxt);
smart_atc.ui.rwy.setText(rwyTxt);
smart_atc.ui.ctrl.setText(smart_atc.controller);
smart_atc.ui.msg.setText(smart_atc.lastMsg);
if (smart_atc.ui.footer != nil) {
smart_atc.ui.footer.setText(smart_atc.tr("SmartATC IFR v2.6  |  Bon vol !  |  by zaff", "SmartATC IFR v2.6  |  Have a safe flight!  |  by zaff"));
}
var showGA = (smart_atc.aglArrFt() <= 5000 and dist >= 0 and dist <= 25) ? "1" : "0";
var sig = smart_atc.lang ~ "|" ~ smart_atc.phase ~ "|" ~ showGA ~ "|" ~ smart_atc.windSuggestedRwy;
if (forceBtns or sig != smart_atc.lastButtonsSig) {
smart_atc.lastButtonsSig = sig;
smart_atc.drawButtons();
}
};
smart_atc.open = func {
if (smart_atc.window != nil) {
smart_atc.window.raise();
return;
}
var winSize = setsize([], 2);
winSize[0] = 620;
winSize[1] = 398;
smart_atc.window = canvas.Window.new(winSize, "dialog").set("title", "SmartATC IFR v2.6");
smart_atc.window.del = func {
smart_atc.window = nil;
smart_atc.canvas = nil;
smart_atc.root = nil;
smart_atc.btnGroup = nil;
smart_atc.lastButtonsSig = "";
var noArgs = setsize([], 0);
call(canvas.Window.del, noArgs, me);
};
smart_atc.canvas = smart_atc.window.createCanvas().set("background", "#0b131d");
smart_atc.root = smart_atc.canvas.createGroup();
smart_atc.root.createChild("text")
.setFont("LiberationFonts/LiberationSans-Bold.ttf")
.setFontSize(18, 1.0)
.setColor(0.24, 0.78, 0.98, 1.0)
.setAlignment("left-top")
.setTranslation(16, 12)
.setText("SmartATC IFR");
smart_atc.ui.ctrl = smart_atc.root.createChild("text")
.setFont("LiberationFonts/LiberationSans-Regular.ttf")
.setFontSize(12, 1.0)
.setColor(0.66, 0.78, 0.88, 1.0)
.setAlignment("left-top")
.setTranslation(152, 16)
.setText(smart_atc.controller);
var langGrp = smart_atc.root.createChild("group").setTranslation(518, 10);
var langBg = langGrp.createChild("path")
.rect(0, 0, 86, 26, {"border-radius": 13})
.setColorFill(0.09, 0.17, 0.27, 1.0)
.setStrokeLineWidth(1.2)
.setColor(0.24, 0.74, 0.96, 1.0);
smart_atc.ui.langBtn = langGrp.createChild("text")
.setFont("LiberationFonts/LiberationSans-Bold.ttf")
.setFontSize(12, 1.0)
.setColor(0.86, 0.95, 1.0, 1.0)
.setAlignment("center-center")
.setTranslation(43, 13)
.setText("FR | en");
langGrp.addEventListener("mouseenter", func { langBg.setColorFill(0.14, 0.26, 0.40, 1.0); });
langGrp.addEventListener("mouseleave", func { langBg.setColorFill(0.09, 0.17, 0.27, 1.0); });
langGrp.addEventListener("click", func { smart_atc.toggleLang(); });
var makeBubble = func(title, x, w) {
smart_atc.root.createChild("path")
.rect(x, 46, w, 46, {"border-radius": 9})
.setColorFill(0.07, 0.13, 0.20, 1.0)
.setStrokeLineWidth(1.0)
.setColor(0.18, 0.34, 0.50, 1.0);
smart_atc.root.createChild("text")
.setFont("LiberationFonts/LiberationSans-Regular.ttf")
.setFontSize(9.5, 1.0)
.setColor(0.54, 0.68, 0.80, 1.0)
.setAlignment("left-top")
.setTranslation(x + 11, 53)
.setText(title);
return smart_atc.root.createChild("text")
.setFont("LiberationFonts/LiberationSans-Bold.ttf")
.setFontSize(13, 1.0)
.setColor(0.98, 0.99, 1.0, 1.0)
.setAlignment("left-top")
.setTranslation(x + 11, 68)
.setText("--");
};
smart_atc.ui.phase = makeBubble("PHASE", 16, 134);
smart_atc.ui.dep = makeBubble("DEP", 158, 96);
smart_atc.ui.arr = makeBubble("[]", 262, 96);
smart_atc.ui.dist = makeBubble("DIST", 366, 126);
smart_atc.ui.rwy = makeBubble("RWY", 500, 104);
smart_atc.root.createChild("path")
.rect(16, 104, 588, 58, {"border-radius": 8})
.setColorFill(0.06, 0.11, 0.17, 1.0)
.setStrokeLineWidth(1.3)
.setColor(0.18, 0.62, 0.90, 1.0);
smart_atc.ui.msg = smart_atc.root.createChild("text")
.setFont("LiberationFonts/LiberationSans-Regular.ttf")
.setFontSize(12.5, 1.0)
.setColor(0.92, 0.97, 1.0, 1.0)
.setAlignment("left-top")
.setTranslation(28, 114)
.setMaxWidth(564)
.setText(smart_atc.lastMsg);
smart_atc.btnGroup = smart_atc.root.createChild("group");
smart_atc.ui.footer = smart_atc.root.createChild("text")
.setFont("LiberationFonts/LiberationSans-Regular.ttf")
.setFontSize(10.5, 1.0)
.setColor(0.52, 0.65, 0.77, 1.0)
.setAlignment("center-top")
.setTranslation(270, 318)
.setText("SmartATC IFR v2.6  |  Bon vol !  |  by zaff");
smart_atc.updateUI(1);
};
smart_atc.init = func {
if (smart_atc.initialized) return;
smart_atc.initialized = 1;
smart_atc.refreshFlightPlan();
smart_atc.mainTimer = maketimer(2.0, func { smart_atc.update(); });
smart_atc.mainTimer.start();
smart_atc.keyListener = setlistener("/devices/status/keyboard/event", func(n) {
var key = n.getNode("key").getValue() or -1;
var pressed = n.getNode("pressed").getValue() or 0;
var ctrl = n.getNode("modifier/ctrl").getValue() or 0;
var shift = n.getNode("modifier/shift").getValue() or 0;
if (pressed and ctrl and shift and (key == 65 or key == 97 or key == 1)) {
smart_atc.open();
}
}, 0, 0);
smart_atc.autoOpenTimer = maketimer(4.0, func {
smart_atc.autoOpenTimer.stop();
smart_atc.autoOpenTimer = nil;
smart_atc.open();
});
smart_atc.autoOpenTimer.singleShot = 1;
smart_atc.autoOpenTimer.start();
};
globals.smart_atc = smart_atc;
var main = func(addon) {
smart_atc.init();
};


