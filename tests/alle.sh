set -u
T=/tmp/t; mkdir -p $T
r(){ n=$1; shift; if "$@" > $T/$n.log 2>&1; then echo "ok   $n: $(tail -1 $T/$n.log | cut -c1-120)"; else echo "FEHLER $n"; tail -8 $T/$n.log; fi; }
r parse bash -c "swiftc -parse \$(find ZeusHUD ZeusWidgets Shared -name '*.swift')"
r start bash -c "swiftc ZeusHUD/Fitness/Body.swift tests/start/main.swift -o $T/start && $T/start"
r fluselo bash -c "swiftc ZeusHUD/Fitness/FluseloBuddy.swift tests/fluselo/main.swift -o $T/fluselo && $T/fluselo ZeusHUD/Resources/fluselo.json"
r labor bash -c "swiftc -O ZeusHUD/Fitness/LabParser.swift ZeusHUD/Fitness/GlucoseFile.swift tests/laborwerte/main.swift -o $T/labor && $T/labor tests/laborwerte"
r essensplan tests/essensplan/pruefen.sh
r angebote tests/angebote/pruefen.sh
r entdecken tests/entdecken/pruefen.sh
r trainingsplan tests/trainingsplan/pruefen.sh
r wecker bash -c "{ echo 'struct CBUUID: Hashable { init(string: String) {} }'; sed '/^import CoreBluetooth/d' ZeusHUD/BLE/FitCloudProtocol.swift; } > $T/FC.swift; swiftc $T/FC.swift ZeusHUD/Model/Models.swift ZeusHUD/BLE/AlarmSync.swift tests/wecker/main.swift -o $T/wecker && $T/wecker"
r nachtragen tests/nachtragen/pruefen.sh
r wochenstory tests/wochenstory/pruefen.sh
r rennen tests/rennen/pruefen.sh
r essensprache tests/essen-sprache/pruefen.sh
r anstupser tests/anstupser/pruefen.sh
r zusammenspiel tests/zusammenspiel/pruefen.sh
r familienliste tests/familienliste/pruefen.sh
