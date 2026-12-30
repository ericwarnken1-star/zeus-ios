import Foundation

// Übungen, die am 29.12.2026 dazugekommen sind, und die Einteilung aller 361 Übungen.
// Erzeugt mit uebungen-300/werkzeug/plattform.py, bitte nicht von Hand ändern. Gleicher Text in Web, Android und iPhone.
// Eine Übung je Zeile: Gerät|Kennung|Name|Muskeln|Wofür|Schritte mit ~ getrennt|Tipp|MET

enum ExerciseData {
    static let more: String = """
    body|closepush|Enger Liegestütz|Trizeps, Brust, Schultern|Mehr Kraft für die Rückseite der Oberarme|Hände schulterbreit oder enger unter der Brust~Ellbogen beim Senken dicht am Körper~Körper bleibt eine Linie~Kraftvoll hochdrücken|Zu schwer? Auf den Knien beginnen.|7
    body|highplank|Hoher Stütz|Bauch, Schultern, Brust|Grundhaltung für jeden Liegestütz|Hände unter den Schultern, Arme gestreckt~Bauch und Po fest anspannen~Kopf bis Ferse eine Linie~Ruhig weiteratmen||4
    body|shouldertap|Schultertippen im Stütz|Bauch, Schultern, Trizeps|Stabile Mitte, die nicht verdreht|Hoher Stütz, Füße etwas breiter~Mit einer Hand die andere Schulter antippen~Hüfte bleibt ruhig~Seiten wechseln|Je breiter die Füße, desto leichter.|5
    body|plankupdown|Stütz auf und ab|Bauch, Trizeps, Schultern|Rumpf und Arme zugleich|Im Unterarmstütz beginnen~Einen Arm nach dem anderen strecken~Wieder auf die Unterarme gehen~Beim nächsten Mal mit dem anderen Arm anfangen||6
    body|plankleg|Unterarmstütz mit Beinheben|Bauch, Po, unterer Rücken|Mehr Spannung für Po und Mitte|Stabil in den Unterarmstütz~Ein gestrecktes Bein eine Handbreit heben~Kurz halten und absetzen~Seiten wechseln||5
    body|reverseplank|Umgekehrter Stütz|Po, Rücken, Schultern|Gegenstück zum Unterarmstütz, öffnet die Brust|Sitzen, Hände hinter dir aufstützen~Hüfte heben, bis der Körper gerade ist~Blick zur Decke, Schultern weg von den Ohren|Zu schwer? Knie beugen und Füße aufstellen.|4
    body|sideplankdip|Seitstütz mit Hüftheben|Seitlicher Bauch, Hüfte|Kräftige Taille|In den Seitstütz gehen~Hüfte langsam Richtung Boden senken~Wieder hochdrücken, bis der Körper gerade ist~Nach dem Satz Seite wechseln||5
    body|lsit|L-Sitz am Boden|Bauch, Hüftbeuger, Trizeps|Starke Körpermitte aus dem Turnen|Sitzen, Hände neben der Hüfte~Arme strecken und den Po anheben~Beine lang nach vorn halten|Zu schwer? Die Fersen am Boden lassen.|5
    body|wallangel|Wandengel|Schultern, oberer Rücken|Aufrechte Haltung nach dem Schreibtisch|Rücken und Kopf an die Wand~Arme angewinkelt an die Wand legen~Langsam nach oben schieben, Kontakt halten~Wieder zurück||2.5
    body|singlebridge|Einbeiniges Beckenheben|Po, hinterer Oberschenkel|Gleicht Unterschiede zwischen den Seiten aus|Rückenlage, ein Fuß aufgestellt~Das andere Bein lang strecken~Becken heben, Hüfte bleibt gerade~Nach dem Satz Seite wechseln||5
    body|bridgemarch|Marschieren in der Brücke|Po, Bauch, hinterer Oberschenkel|Stabile Hüfte beim Gehen und Laufen|Becken heben und oben halten~Einen Fuß anheben, Knie über die Hüfte~Absetzen, dann das andere Bein~Becken bleibt oben||4.5
    body|donkeykick|Eselstritt|Po, hinterer Oberschenkel|Formt den Po ganz ohne Gewicht|Vierfüßlerstand~Ein Bein gebeugt nach hinten oben drücken~Fußsohle zeigt zur Decke~Nach dem Satz Seite wechseln|Der untere Rücken bleibt ruhig.|4
    body|legabduct|Beinheben zur Seite|Po, Hüfte|Starke Hüfte, gut für Knie und Rücken|Aufrecht stehen, bei Bedarf festhalten~Ein gestrecktes Bein zur Seite heben~Oberkörper bleibt gerade~Nach dem Satz Seite wechseln||3
    body|legkickback|Beinheben nach hinten|Po, hinterer Oberschenkel|Po-Training im Stehen, auch im Büro|An einer Stuhllehne festhalten~Ein gestrecktes Bein nach hinten heben~Rücken bleibt gerade~Nach dem Satz Seite wechseln||3
    body|sidelyingleg|Beinheben in Seitenlage|Po, Hüfte, seitlicher Bauch|Kräftigt die seitliche Hüfte|Seitlich hinlegen, Kopf auf dem Arm~Das obere Bein gestreckt heben~Langsam senken, ohne abzulegen~Nach dem Satz Seite wechseln||3
    body|reverselunge|Ausfallschritt nach hinten|Beine, Po|Schont die Knie mehr als der Schritt nach vorn|Hüftbreit stehen~Einen großen Schritt nach hinten~Hinteres Knie Richtung Boden~Über den vorderen Fuß wieder hoch||5
    body|curtsy|Knicks-Ausfallschritt|Po, Beine, innere Schenkel|Trifft den seitlichen Po|Hüftbreit stehen~Ein Bein schräg hinter das andere setzen~Beide Knie beugen, Oberkörper aufrecht~Zurück und Seite wechseln||5
    body|sumosquat|Sumo-Kniebeuge|Innere Schenkel, Po, Beine|Kräftigt die Innenseite der Oberschenkel|Sehr weiter Stand, Zehen nach außen~Gerade nach unten setzen~Knie zeigen über die Zehen~Aus den Fersen hochdrücken||5
    body|pistol|Einbeinige Kniebeuge|Beine, Po, Gleichgewicht|Höchste Schule der Beinkraft|Auf einem Bein stehen, das andere nach vorn~Langsam tief in die Hocke~Arme nach vorn für das Gleichgewicht~Ohne Schwung wieder hoch|Zum Üben auf einen Stuhl setzen oder festhalten.|7
    body|squathold|Kniebeuge halten|Beine, Po|Ausdauer für die Oberschenkel|In die Kniebeuge gehen~Oberschenkel fast waagerecht~Brust heben, ruhig atmen und halten||4.5
    body|goodmorning|Good Morning ohne Gewicht|Hinterer Oberschenkel, unterer Rücken, Po|Lernt die richtige Hüftbewegung zum Heben|Hände an den Hinterkopf~Knie leicht beugen~Hüfte nach hinten, Rücken bleibt gerade~Mit dem Po wieder aufrichten||3.5
    body|singlerdl|Einbeiniges Kreuzheben ohne Gewicht|Hinterer Oberschenkel, Po, Gleichgewicht|Schützt beim Laufen vor Verletzungen|Auf einem Bein stehen, Knie leicht gebeugt~Oberkörper nach vorn, freies Bein nach hinten~Finger Richtung Fuß~Langsam aufrichten, dann Seite wechseln||4
    body|singlecalf|Einbeiniges Wadenheben|Waden|Doppelte Last für die Waden|Auf einem Bein stehen, bei Bedarf festhalten~Hoch auf den Fußballen~Langsam senken~Nach dem Satz Seite wechseln||3.5
    body|tibraise|Zehenheben|Vorderes Schienbein, Füße|Beugt Schmerzen am Schienbein vor|Mit dem Rücken an die Wand lehnen, Füße davor~Zehen so weit wie möglich hochziehen~Langsam senken||2.5
    body|nordic|Nordic Curl|Hinterer Oberschenkel, Po|Einer der besten Schutzfaktoren für den hinteren Oberschenkel|Knien, Füße fest einklemmen lassen~Körper gerade langsam nach vorn sinken~So lange wie möglich bremsen~Mit den Händen abfangen und zurück|Sehr anstrengend: mit wenigen Wiederholungen beginnen.|6
    body|reversenordic|Rückwärts lehnen im Knien|Vorderer Oberschenkel, Hüftbeuger|Kräftigt und dehnt den Oberschenkel zugleich|Aufrecht knien~Von den Knien bis zum Kopf gerade nach hinten lehnen~Nur so weit, wie es ohne Schmerz geht~Wieder aufrichten||4.5
    body|lungejump|Ausfallschritt-Sprung|Beine, Po, Ausdauer|Schnellkraft und hoher Puls|Tief in den Ausfallschritt~Kraftvoll hochspringen und Beine wechseln~Weich landen und gleich wieder senken||9
    body|tuckjump|Hocksprung|Beine, Bauch, Ausdauer|Explosive Beine|Leicht in die Knie gehen~Hoch abspringen und die Knie zur Brust ziehen~Weich auf dem ganzen Fuß landen||9
    body|broadjump|Standweitsprung|Beine, Po, Schnellkraft|Sprungkraft für viele Sportarten|Hüftbreit stehen, Arme zurück~In die Knie und kräftig nach vorn springen~Weich landen und kurz stehen|Genug Platz nach vorn lassen.|8
    body|buttkick|Anfersen|Hinterer Oberschenkel, Waden|Lockeres Aufwärmen vor dem Laufen|Auf der Stelle laufen~Fersen abwechselnd zum Po~Oberkörper aufrecht, Arme schwingen mit||7
    body|march|Marschieren auf der Stelle|Beine, Hüftbeuger|Sanfter Einstieg, auch für zwischendurch|Aufrecht stehen~Knie abwechselnd heben~Arme locker mitschwingen~Ruhiges, gleichmäßiges Tempo||3.5
    body|stepjack|Hampelmann ohne Sprung|Ganzer Körper|Leise und gelenkschonend|Einen Fuß zur Seite setzen, Arme nach oben~Zurück in die Mitte~Dann die andere Seite||4.5
    body|sealjack|Robben-Hampelmann|Brust, Schultern, Beine|Puls hoch und Brust auf|Beine springend öffnen, Arme weit zur Seite~Beine schließen, Hände vor der Brust zusammen||8
    body|inchworm|Raupe|Bauch, Schultern, hintere Beine|Wärmt den ganzen Körper auf|Aus dem Stand die Hände zum Boden~Mit den Händen nach vorn in den Stütz laufen~Kurz halten~Hände zurück zu den Füßen und aufrichten|Knie dürfen gebeugt sein.|5
    body|crabhold|Umgekehrter Tisch|Po, Trizeps, Schultern|Öffnet Brust und Schultern|Sitzen, Füße aufgestellt, Hände hinter dir~Hüfte heben, bis der Körper waagerecht ist~Kurz halten und senken||4
    body|crabwalk|Krebsgang|Trizeps, Schultern, Po|Koordination mit Spaßfaktor|Sitzen, Hände hinter dir, Hüfte anheben~Gegenüberliegende Hand und Fuß zugleich versetzen~Kleine Schritte vor und zurück||5
    body|bearhold|Bärenstand|Bauch, Schultern, vorderer Oberschenkel|Ganzkörperspannung auf kleinem Raum|Vierfüßlerstand, Zehen aufgestellt~Knie eine Handbreit anheben~Rücken bleibt flach, ruhig atmen||4
    body|sprawl|Sprawl|Ganzer Körper|Wie ein Burpee, nur ohne Liegestütz und Sprung|Hände auf den Boden~Füße nach hinten setzen oder springen~Füße wieder nach vorn und aufstehen||8
    body|situp|Sit-up|Bauch, Hüftbeuger|Klassiker für den ganzen Bauch|Rückenlage, Füße aufgestellt~Hände an die Schläfen~Wirbel für Wirbel aufrollen~Langsam zurück|Nicht am Kopf ziehen.|5
    body|bicycle|Fahrrad-Crunch|Bauch, seitlicher Bauch|Trifft geraden und schrägen Bauch|Rückenlage, Hände an den Schläfen, Schultern heben~Ein Knie zur Brust, das andere Bein strecken~Gegenüberliegenden Ellbogen zum Knie drehen~Langsam und gleichmäßig wechseln||6
    body|reversecrunch|Umgekehrter Crunch|Unterer Bauch|Bauchtraining ohne Zug am Nacken|Rückenlage, Knie über der Hüfte~Becken einrollen und Knie zur Brust ziehen~Langsam zurück, Rücken bleibt am Boden||4
    body|flutter|Flatterkicks|Unterer Bauch, Hüftbeuger|Ausdauer für die Körpermitte|Rückenlage, Hände unter den Po~Beine gestreckt knapp über dem Boden~Klein und schnell auf und ab bewegen|Drückt es im Rücken, die Beine höher halten.|5
    body|vup|Klappmesser|Bauch, Hüftbeuger|Kraft und Beweglichkeit in einem|Rückenlage, Arme über dem Kopf~Arme und Beine gleichzeitig heben~Hände zu den Füßen führen~Langsam wieder ablegen|Zu schwer? Knie anziehen statt strecken.|6
    body|toetouch|Zehen berühren im Liegen|Oberer Bauch|Kurzer, kräftiger Crunch|Rückenlage, Beine senkrecht nach oben~Mit den Händen Richtung Zehen strecken~Schultern heben, Kinn weg von der Brust~Langsam senken||4.5
    body|boat|Boot|Bauch, Hüftbeuger, unterer Rücken|Haltekraft aus dem Yoga|Sitzen, leicht zurücklehnen~Beine heben, Arme nach vorn strecken~Rücken gerade, ruhig atmen|Zu schwer? Knie gebeugt lassen.|4
    body|twist|Rumpfdrehen im Sitzen|Seitlicher Bauch, Bauch|Drehkraft ohne Gerät|Sitzen, Oberkörper leicht zurück~Hände vor der Brust zusammen~Langsam von Seite zu Seite drehen||4
    body|swimmer|Schwimmer|Unterer Rücken, Po, Schultern|Rückenstrecker in Bewegung|Bauchlage, Arme lang nach vorn~Brust und Beine leicht heben~Arme und Beine im Wechsel klein auf und ab||4
    body|proney|Y-Heben in Bauchlage|Oberer Rücken, hintere Schulter|Gegen runde Schultern|Bauchlage, Arme schräg nach vorn, Daumen nach oben~Arme anheben, Schulterblätter nach unten ziehen~Kurz halten und senken||3
    body|backlift|Rückenheben in Bauchlage|Unterer Rücken, oberer Rücken|Starker Rücken ohne Gerät|Bauchlage, Hände an den Schläfen~Brust langsam vom Boden heben~Blick zum Boden, kurz halten~Langsam senken||3
    body|jumprope|Seilspringen|Waden, Beine, Ausdauer|Viel Ausdauer in wenig Zeit|Ellbogen am Körper, Seil aus den Handgelenken drehen~Klein und leicht springen~Auf dem Fußballen landen|Geht auch ohne Seil, nur mit der Bewegung.|10
    body|uppercut|Aufwärtshaken|Schultern, Bizeps, Bauch|Kraftvolle Drehung aus der Hüfte|Boxstellung, Hände am Kinn~Knie leicht beugen~Faust von unten nach oben führen, Hüfte dreht mit~Zurück zum Kinn und wechseln||6
    body|frontkick|Frontkick|Beine, Hüftbeuger, Bauch|Beweglichkeit, Gleichgewicht und Puls|Kampfstellung, Hände am Kinn~Knie hochziehen~Fuß nach vorn stoßen~Knie zurückziehen und absetzen||7
    body|kneestrike|Kniestoß|Bauch, Hüftbeuger, Beine|Kraft für Bauch und Hüfte|Ein Bein nach hinten, Arme nach oben~Arme nach unten ziehen, Knie kräftig hochziehen~Zurück und nach dem Satz Seite wechseln||7
    mob|chintuck|Kinn zurückziehen|Nacken, tiefe Halsmuskeln|Gegen den Handy-Nacken|Aufrecht stehen oder sitzen~Kinn gerade nach hinten schieben, als wäre da eine Wand~Kurz halten und lösen|Der Kopf neigt sich nicht.|1.8
    mob|shoulderroll|Schulterkreisen|Schultern, Nacken|Löst Spannung zwischen den Schulterblättern|Arme locker hängen lassen~Schultern hoch, nach hinten und nach unten kreisen~Nach zehn Kreisen die Richtung wechseln||2
    mob|armcircle|Armkreisen|Schultern|Wärmt die Schultern auf|Aufrecht stehen~Gestreckte Arme groß nach vorn kreisen~Danach rückwärts||2.8
    mob|armcross|Schulter quer dehnen|Hintere Schulter|Tut gut nach Drücken und Rudern|Einen Arm quer vor die Brust führen~Mit dem anderen Arm sanft heranziehen~Schulter bleibt tief, dann Seite wechseln||1.8
    mob|tristretch|Trizeps dehnen|Trizeps, Schultern|Lange Oberarme nach dem Armtraining|Einen Arm heben und die Hand zwischen die Schulterblätter legen~Mit der anderen Hand den Ellbogen sanft nach hinten ziehen~Seite wechseln||1.8
    mob|chestwall|Brust an der Wand dehnen|Brust, vordere Schultern|Öffnet die Vorderseite nach dem Sitzen|Seitlich neben eine Wand oder einen Türrahmen stellen~Hand hinter dir auf Schulterhöhe an die Wand~Körper langsam wegdrehen~Seite wechseln||2
    mob|wallshoulder|Schultern an der Wand öffnen|Schultern, breiter Rücken|Mehr Weite über dem Kopf|Hände auf Hüfthöhe an die Wand~Schritt zurück und Oberkörper nach vorn senken~Brust sanft Richtung Boden schieben||2
    mob|puppy|Welpenhaltung|Schultern, breiter Rücken, Brust|Sanfte Öffnung für Schultern und Brust|Vierfüßlerstand~Hände weit nach vorn laufen~Brust Richtung Boden sinken lassen, Hüfte bleibt über den Knien||2
    mob|wristrock|Handgelenke mobilisieren|Unterarm, Handgelenke|Vorbereitung für Liegestütz und Handstand|Vierfüßlerstand, Finger zeigen nach vorn~Gewicht langsam vor und zurück verlagern~Ellbogen bleiben gestreckt||2
    mob|updog|Heraufschauender Hund|Bauch, Brust, Hüftbeuger|Kräftigt Arme und öffnet die Vorderseite|Bauchlage, Hände neben den Rippen~Arme strecken, Brust heben~Hüfte und Knie schweben, Schultern tief||3
    mob|sphinx|Sphinx|Unterer Rücken, Bauch|Sanfte Rückbeuge, auch für Einsteiger|Bauchlage, Unterarme auf den Boden~Ellbogen unter die Schultern~Brust heben, Becken bleibt liegen||1.8
    mob|rockback|Rückschub im Vierfüßler|Hüfte, unterer Rücken|Lockert Hüfte und Rücken|Vierfüßlerstand~Po langsam Richtung Fersen schieben~Hände bleiben liegen~Wieder nach vorn||2.2
    mob|rolldown|Wirbel für Wirbel abrollen|Wirbelsäule, hinterer Oberschenkel|Macht den ganzen Rücken beweglich|Aufrecht stehen~Kinn zur Brust, dann Wirbel für Wirbel nach unten rollen~Arme hängen locker~Genauso langsam wieder auf||2.2
    mob|seatedtwist|Drehsitz|Seitlicher Bauch, Rücken|Dreht die Wirbelsäule frei|Aufrecht im Schneidersitz sitzen~Oberkörper zur Seite drehen, eine Hand aufs Knie~Beim Ausatmen etwas weiter~Seite wechseln||2
    mob|seatedside|Seitneige im Sitzen|Seitlicher Bauch, breiter Rücken|Dehnt die ganze Körperseite|Im Schneidersitz sitzen~Eine Hand seitlich aufstützen~Den anderen Arm über den Kopf ziehen~Seite wechseln||2
    mob|camel|Kamel|Brust, Hüftbeuger, Bauch|Tiefe Öffnung der Vorderseite|Aufrecht knien, Hände an die Hüfte~Brust nach oben heben und zurücklehnen~Wer kann, greift zu den Fersen~Langsam wieder aufrichten|Nur so weit, wie der Rücken sich gut anfühlt.|2.5
    mob|bow|Bogen|Rücken, Brust, vorderer Oberschenkel|Kräftigt den Rücken und öffnet die Brust|Bauchlage, Fersen zum Po~Mit den Händen die Knöchel greifen~Brust und Oberschenkel heben~Ruhig atmen, langsam ablegen||2.8
    mob|locust|Heuschrecke|Unterer Rücken, Po|Stärkt die ganze Rückseite|Bauchlage, Arme neben dem Körper~Brust, Arme und Beine heben~Nacken lang, ruhig atmen||3
    mob|plow|Pflug|Rücken, Nacken, hintere Beine|Dehnt die ganze Rückseite|Rückenlage, Arme neben dem Körper~Beine über den Kopf nach hinten führen~Mit den Händen am Boden stützen~Wirbel für Wirbel zurückrollen|Nicht bei Beschwerden im Nacken.|2.8
    mob|shoulderstand|Schulterstand|Rumpf, Schultern|Umkehrhaltung, die die Beine entlastet|Rückenlage, Beine nach oben schwingen~Hände stützen den unteren Rücken~Körper über den Schultern lang machen~Langsam abrollen|Nicht bei Beschwerden im Nacken oder hohem Blutdruck.|3
    mob|wheel|Brücke im Handstütz|Rücken, Schultern, Po|Kraft und Beweglichkeit für den ganzen Rücken|Rückenlage, Füße nah am Po~Hände neben den Kopf, Finger zeigen zu den Schultern~Hüfte heben und Arme strecken~Langsam wieder ablegen|Vorher Rücken und Schultern gut aufwärmen.|4
    mob|halfsplit|Halber Spagat|Hinterer Oberschenkel, Waden|Vorbereitung für den Spagat|Aus dem Knien ein Bein nach vorn strecken~Hüfte über dem hinteren Knie~Oberkörper über das vordere Bein neigen~Seite wechseln||2
    mob|crescent|Halbmond|Hüftbeuger, Beine, Schultern|Kraft und Dehnung im tiefen Schritt|Großer Ausfallschritt, hinteres Knie am Boden~Hüfte sinken lassen~Arme nach oben strecken~Seite wechseln||2.5
    mob|lizard|Eidechse|Hüfte, innere Oberschenkel|Tiefe Dehnung für Hüfte und Leiste|Großer Ausfallschritt, Hände innen neben den Fuß~Hüfte tief sinken lassen~Wer kann, geht auf die Unterarme~Seite wechseln||2.5
    mob|pigeon|Taube|Po, Hüfte|Löst feste Hüften|Vorderes Bein angewinkelt vor dir ablegen~Hinteres Bein lang nach hinten~Hüfte sinken lassen, Oberkörper nach vorn~Seite wechseln|Zieht es im Knie, die Vierer-Dehnung im Liegen nehmen.|2
    mob|figurefour|Vierer-Dehnung im Liegen|Po, Hüfte|Entlastet Po und unteren Rücken|Rückenlage, einen Knöchel auf das andere Knie legen~Den unteren Oberschenkel zu dir ziehen~Kopf bleibt liegen~Seite wechseln||1.8
    mob|seatedfold|Vorbeuge im Sitzen|Hinterer Oberschenkel, unterer Rücken|Dehnt die Rückseite in Ruhe|Mit langen Beinen sitzen~Aus der Hüfte nach vorn beugen~Hände zu den Schienbeinen oder Füßen~Ruhig atmen||1.8
    mob|hamlying|Beinrückseite im Liegen dehnen|Hinterer Oberschenkel|Schont den Rücken beim Dehnen|Rückenlage, ein Bein nach oben~Mit den Händen hinter dem Oberschenkel fassen~Bein sanft heranziehen, Knie fast gestreckt~Seite wechseln||1.8
    mob|hamchair|Beinrückseite am Stuhl dehnen|Hinterer Oberschenkel|Dehnen ohne auf den Boden zu müssen|Eine Ferse auf einen Stuhl legen~Knie fast gestreckt, Rücken gerade~Aus der Hüfte nach vorn neigen~Seite wechseln||2
    mob|cossack|Kosaken-Kniebeuge|Innere Schenkel, Hüfte, Beine|Kraft und Beweglichkeit für die Hüfte|Sehr weiter Stand~Tief zu einer Seite setzen~Das andere Bein bleibt lang, Zehen nach oben~Langsam zur anderen Seite||5
    mob|couch|Couch-Dehnung|Hüftbeuger, vorderer Oberschenkel|Die stärkste Dehnung nach langem Sitzen|Knie vor eine Wand, Schienbein an die Wand~Anderer Fuß steht vorn~Oberkörper langsam aufrichten~Seite wechseln|Ein Kissen unter dem Knie hilft.|2.2
    mob|pronequad|Oberschenkel im Liegen dehnen|Vorderer Oberschenkel|Dehnen ohne Gleichgewicht|Bauchlage, Stirn auf einer Hand~Eine Ferse zum Po ziehen~Becken sanft in den Boden drücken~Seite wechseln||1.8
    mob|anklerock|Sprunggelenk mobilisieren|Waden, Sprunggelenke|Tiefer in die Kniebeuge kommen|Halber Kniestand, vorderer Fuß flach~Knie langsam über die Zehen schieben~Ferse bleibt am Boden~Zurück, nach dem Satz Seite wechseln||2.2
    mob|calfbent|Tiefe Wade dehnen|Waden, Achillessehne|Beugt Problemen an der Achillessehne vor|Hände an die Wand, ein Fuß hinten~Beide Knie beugen~Hintere Ferse bleibt am Boden~Seite wechseln||2
    mob|toesit|Fußsohlen dehnen|Füße, Zehen|Für müde Füße, gut gegen Fersenschmerz|Knien, Zehen aufstellen~Langsam auf die Fersen setzen~Oberkörper aufrecht, ruhig atmen|Zu stark? Das Gewicht mit den Händen abfangen.|1.8
    mob|happybaby|Glückliches Baby|Hüfte, innere Oberschenkel, unterer Rücken|Entspannt Becken und Rücken|Rückenlage, Knie Richtung Achseln~Außen an die Füße greifen~Unterer Rücken bleibt am Boden, sanft schaukeln||1.8
    mob|legswing|Beinpendel vor und zurück|Hüfte, Beine|Macht die Hüfte locker vor Lauf und Beintraining|Seitlich an einer Wand festhalten~Ein Bein locker vor und zurück schwingen~Oberkörper bleibt ruhig~Seite wechseln||2.8
    mob|sideswing|Beinpendel zur Seite|Hüfte, innere Oberschenkel|Lockert die Hüfte seitlich|Vor einer Wand festhalten~Ein Bein vor dem Körper zur Seite pendeln~Hüfte bleibt gerade~Seite wechseln||2.8
    mob|hipcircle|Hüftkreisen|Hüfte, unterer Rücken|Lockert Hüfte und Kreuz|Hände an die Hüfte, Knie leicht gebeugt~Große Kreise mit dem Becken~Nach zehn Kreisen die Richtung wechseln||2.2
    mob|morningstretch|Ganz lang strecken|Rücken, Schultern|Macht morgens wach|Aufrecht stehen~Beim Einatmen Arme weit nach oben strecken~Auf die Zehen kommen~Beim Ausatmen wieder senken||2.2
    mob|chairpose|Stuhl-Haltung|Beine, Po, Rücken|Kraft und Ausdauer aus dem Yoga|Füße zusammen~Knie beugen, als würdest du dich setzen~Arme schräg nach oben~Rücken lang, ruhig atmen||3.5
    mob|warriorone|Krieger eins|Beine, Hüftbeuger, Schultern|Fester Stand und offene Brust|Großer Schritt nach vorn, hinteres Bein lang~Vorderes Knie beugen~Arme über den Kopf~Seite wechseln||3
    mob|triangle|Dreieck|Seitlicher Bauch, Beine, Hüfte|Dehnt Seite und Beine zugleich|Weite Grätsche, Arme waagerecht~Oberkörper zur Seite neigen, Hand zum Schienbein~Anderer Arm zeigt nach oben~Seite wechseln||2.8
    mob|sideangle|Seitwinkel|Beine, seitlicher Bauch, Hüfte|Kraft in den Beinen, Länge in der Seite|Weite Grätsche, ein Knie beugen~Unterarm auf den Oberschenkel~Anderen Arm lang über den Kopf~Seite wechseln||3
    mob|dolphin|Delfin|Schultern, hinterer Oberschenkel, Rumpf|Kräftigt die Schultern ohne Druck auf die Handgelenke|Unterarme auf den Boden~Po nach oben schieben, Beine lang~Kopf locker zwischen den Armen||3
    mob|dancer|Tänzer|Vorderer Oberschenkel, Gleichgewicht, Rücken|Balance und offene Brust|Auf einem Bein stehen~Hinteren Fuß mit der Hand greifen~Fuß in die Hand drücken und Oberkörper nach vorn neigen~Seite wechseln||3
    mob|tandem|Tandemstand|Füße, Beine, Gleichgewicht|Einfacher Test und gutes Training für sicheren Stand|Einen Fuß direkt vor den anderen setzen~Blick auf einen festen Punkt~Halten, dann Füße tauschen|Übe neben einer Wand oder Küchenzeile.|2
    mob|tandemwalk|Auf der Linie gehen|Füße, Beine, Gleichgewicht|Sicherer Gang im Alter und beim Sport|Eine Linie am Boden suchen~Ferse direkt vor die Zehen setzen~Langsam gehen, Blick nach vorn||2.5
    mob|heelwalk|Fersengang|Vorderes Schienbein, Füße|Kräftigt den Fußheber|Zehen anheben~Auf den Fersen kleine Schritte gehen~Oberkörper aufrecht||3
    mob|toewalk|Zehengang|Waden, Füße|Starke Füße und Waden|Auf die Fußballen kommen~Kleine Schritte, Fersen bleiben oben~Oberkörper aufrecht||3
    mob|seatmarch|Marschieren im Sitzen|Hüftbeuger, Beine|Bewegung für alle, die nicht lange stehen können|Aufrecht vorn auf dem Stuhl sitzen~Knie abwechselnd anheben~Rücken bleibt gerade||2.5
    mob|seatkick|Beinstrecken im Sitzen|Vorderer Oberschenkel, Knie|Kräftigt die Knie im Alltag|Aufrecht auf dem Stuhl sitzen~Ein Bein strecken, Zehen anziehen~Kurz halten und senken~Seiten wechseln||2.5
    mob|seatcat|Katze-Kuh im Sitzen|Wirbelsäule|Rückenpause am Schreibtisch|Vorn auf dem Stuhl sitzen, Hände auf die Knie~Einatmen: Brust heben, Blick nach oben~Ausatmen: Rücken rund, Kinn zur Brust||2
    mob|seatfold|Vorbeuge auf dem Stuhl|Rücken, Hüfte|Entlastet den Rücken zwischendurch|Auf dem Stuhl sitzen, Füße breit~Oberkörper nach vorn sinken lassen~Arme und Kopf hängen locker~Langsam wieder aufrichten||1.8
    mob|stufe|Stufenlagerung|Unterer Rücken|Bewährte Entlastung bei Kreuzweh|Rückenlage, Unterschenkel auf einen Stuhl legen~Hüfte und Knie etwa im rechten Winkel~Arme locker, ruhig atmen||1.4
    mob|bellybreath|Bauchatmung im Liegen|Zwerchfell, Bauch|Beruhigt Puls und Kopf|Rückenlage, Füße aufgestellt, Hände auf den Bauch~Durch die Nase einatmen, Bauch hebt sich~Langsam durch den Mund ausatmen||1.4
    mob|savasana|Entspannung im Liegen|–|Ruhiger Abschluss nach jedem Training|Rückenlage, Arme und Beine locker ablegen~Augen schließen~Vom Kopf bis zu den Füßen lockerlassen||1.3
    mob|heelslide|Fersen schieben|Vorderer Oberschenkel, Knie|Sanfte Bewegung nach Pause oder Knieproblemen|Rückenlage, Beine lang~Eine Ferse langsam zum Po schieben~Wieder strecken~Seiten wechseln||2
    dumbbell|db_front|Frontheben|Vordere Schulter|Formt die Vorderseite der Schulter|Hanteln vor den Oberschenkeln~Arme fast gestreckt bis Schulterhöhe heben~Langsam senken, ohne Schwung||3.5
    dumbbell|db_rear|Reverse Fly|Hintere Schulter, oberer Rücken|Gegen runde Schultern|Aus der Hüfte nach vorn beugen, Rücken gerade~Arme leicht gebeugt zur Seite heben~Schulterblätter zusammenziehen~Langsam senken|Leicht anfangen.|3.5
    dumbbell|db_pullover|Überzug|Breiter Rücken, Brust|Verbindet Brust und Rücken|Rückenlage auf der Bank, eine Hantel mit beiden Händen über der Brust~Mit fast gestreckten Armen hinter den Kopf senken~Wieder über die Brust ziehen||4
    dumbbell|db_kickback|Trizeps-Kickback|Trizeps|Straffe Rückseite der Oberarme|Oberkörper nach vorn, Oberarme am Körper~Unterarme nach hinten strecken~Kurz halten und beugen|Leichtes Gewicht reicht.|3.5
    dumbbell|db_skull|Stirndrücken mit Hanteln|Trizeps|Kräftige Oberarme im Liegen|Rückenlage auf der Bank, Arme senkrecht~Nur die Unterarme beugen, Hanteln neben den Kopf~Wieder strecken, Oberarme bleiben ruhig||3.5
    dumbbell|db_conc|Konzentrations-Curl|Bizeps|Bizeps ohne Schwung|Auf der Bank sitzen, Ellbogen innen an den Oberschenkel~Hantel zur Schulter beugen~Langsam ablassen~Nach dem Satz Seite wechseln||3.5
    dumbbell|db_inclcurl|Schrägbank-Curl|Bizeps|Trainiert den Bizeps in voller Länge|Auf der Schrägbank zurücklehnen, Arme hängen lassen~Hanteln zur Schulter beugen, Oberarme bleiben hinten~Langsam ablassen||3.5
    dumbbell|db_seatpress|Schulterdrücken im Sitzen|Schultern, Trizeps|Drücken ohne Schwung aus den Beinen|Aufrecht auf der Bank sitzen~Hanteln auf Schulterhöhe~Nach oben drücken und kontrolliert senken||4
    dumbbell|db_squat|Kniebeuge mit Hanteln|Beine, Po|Einfach und sicher schwerer werden|In jede Hand eine Hantel, Arme hängen~Hüfte nach hinten, tief in die Hocke~Brust bleibt oben~Hochdrücken||5
    dumbbell|db_sumo|Sumo-Kniebeuge mit Hantel|Innere Schenkel, Po, Beine|Kräftigt die Innenseite der Beine|Weiter Stand, Zehen nach außen~Eine Hantel mit beiden Händen zwischen den Beinen~Gerade nach unten setzen~Hochdrücken||5
    dumbbell|db_dead|Kreuzheben mit Hanteln|Po, Rücken, Beine|Richtig heben lernen|Hanteln neben den Füßen~Hüfte tief, Rücken gerade~Mit den Beinen aufstehen~Langsam wieder absenken||5.5
    dumbbell|db_singlerdl|Einbeiniges Kreuzheben|Hinterer Oberschenkel, Po, Gleichgewicht|Kraft und Stabilität in jedem Bein|Auf einem Bein stehen, Knie leicht gebeugt~Oberkörper nach vorn, freies Bein nach hinten~Hanteln bleiben nah am Standbein~Aufrichten, nach dem Satz Seite wechseln||5
    dumbbell|db_stepup|Step-up mit Hanteln|Beine, Po|Kraft für Treppen und Berge|Einen Fuß ganz auf die Bank stellen~Mit dem oberen Bein hochdrücken~Langsam zurücksteigen~Nach dem Satz Seite wechseln||6
    dumbbell|db_revlunge|Ausfallschritt nach hinten mit Hanteln|Beine, Po|Kniefreundlich und schwer genug|Hanteln neben dem Körper~Großen Schritt nach hinten, Knie Richtung Boden~Über den vorderen Fuß hoch~Seite wechseln||5.5
    dumbbell|db_sidelunge|Seitlicher Ausfallschritt mit Hantel|Beine, Po, innere Schenkel|Kraft für seitliche Bewegungen|Hantel vor der Brust halten~Weiter Schritt zur Seite, Hüfte nach hinten~Das andere Bein bleibt lang~Zurück und Seite wechseln||5.5
    dumbbell|db_bentrow|Vorgebeugtes Rudern|Rücken, Bizeps|Breiter Rücken ohne Bank|Oberkörper weit nach vorn, Rücken gerade~Hanteln zur Hüfte ziehen~Schulterblätter zusammen~Langsam senken||4.5
    dumbbell|db_renegade|Rudern im Stütz|Rücken, Bauch, Trizeps|Rücken und Rumpf zugleich|Hoher Stütz, Hände auf den Hanteln, Füße breit~Eine Hantel zur Hüfte ziehen~Hüfte dreht nicht mit~Seiten wechseln||6.5
    dumbbell|db_upright|Aufrechtes Rudern|Schultern, Nacken|Kräftigt Schultern und oberen Rücken|Hanteln vor den Oberschenkeln~Ellbogen nach außen oben ziehen, bis Brusthöhe~Langsam senken|Nur bis Brusthöhe, das schont die Schulter.|4
    dumbbell|db_arnold|Arnold-Drücken|Schultern, Trizeps|Trifft die ganze Schulter|Hanteln vor dem Gesicht, Handflächen zu dir~Beim Hochdrücken nach außen drehen~Oben strecken, denselben Weg zurück||4
    dumbbell|db_snatch|Einarmiges Reißen|Ganzer Körper|Schnellkraft in einer Bewegung|Hantel zwischen den Füßen, Rücken gerade~Beine und Hüfte explosiv strecken~Hantel nah am Körper über den Kopf ziehen~Kontrolliert zurück, dann Seite wechseln|Erst mit wenig Gewicht üben.|8
    dumbbell|db_clean|Umsetzen mit Hanteln|Beine, Rücken, Schultern|Explosive Kraft für den ganzen Körper|Hanteln vor den Oberschenkeln, leicht in die Hocke~Kraftvoll strecken und Schultern hochziehen~Hanteln auf den Schultern abfangen~Langsam ablassen||7
    dumbbell|db_swing|Hantel-Swing|Po, hinterer Oberschenkel, unterer Rücken|Kraftausdauer aus der Hüfte|Eine Hantel mit beiden Händen~Hüfte nach hinten, Hantel zwischen die Beine~Hüfte schnell strecken, Hantel schwingt bis Brusthöhe||8
    dumbbell|db_sidebend|Seitbeugen mit Hantel|Seitlicher Bauch|Kräftige Taille|Eine Hantel an der Seite~Langsam zur Hantel neigen~Mit der Gegenseite wieder aufrichten~Nach dem Satz Seite wechseln||3.5
    dumbbell|db_bridge|Beckenheben mit Hantel|Po, hinterer Oberschenkel|Mehr Last für den Po, ganz ohne Bank|Rückenlage, Füße aufgestellt, Hantel auf die Hüfte~Becken heben, bis der Körper gerade ist~Oben anspannen, langsam senken||4.5
    dumbbell|db_wrist|Handgelenk-Curl|Unterarm|Kräftiger Griff|Sitzen, Unterarme auf die Oberschenkel~Hanteln nur aus dem Handgelenk heben~Langsam senken||2.8
    dumbbell|db_overcarry|Tragen über Kopf|Schultern, Rumpf|Stabile Schultern beim Gehen|Hanteln mit gestreckten Armen über den Kopf~Rippen tief, Bauch fest~Langsam gehen||5
    dumbbell|db_chestrow|Rudern auf der Schrägbank|Rücken, hintere Schulter, Bizeps|Rudern ohne Belastung für das Kreuz|Bäuchlings auf die Schrägbank legen~Hanteln neben die Hüfte ziehen~Schulterblätter zusammen, langsam senken||4
    dumbbell|db_fly|Fliegende auf dem Boden|Brust|Dehnt und kräftigt die Brust|Rückenlage, Hanteln über der Brust~Arme leicht gebeugt weit zur Seite öffnen~Oberarme berühren den Boden~Wieder zusammenführen||4
    dumbbell|db_situp|Sit-up mit Hantel|Bauch, Hüftbeuger|Mehr Kraft für den Bauch|Rückenlage, Hantel vor der Brust~Langsam aufrollen~Oben kurz halten und Wirbel für Wirbel zurück||5
    barbell|bb_sumo|Sumo-Kreuzheben|Po, innere Schenkel, Rücken|Schweres Heben mit aufrechtem Rücken|Sehr weiter Stand, Hände innen an der Stange~Hüfte tief, Brust hoch~Mit den Beinen hochdrücken~Stange nah am Körper senken||6
    barbell|bb_rdl|Rumänisches Kreuzheben mit Langhantel|Hinterer Oberschenkel, Po, Rücken|Die beste Übung für die Rückseite|Stange vor den Oberschenkeln, Knie leicht gebeugt~Hüfte weit nach hinten schieben~Stange gleitet an den Beinen bis Mitte Schienbein~Hüfte strecken||6
    barbell|bb_morning|Good Morning|Hinterer Oberschenkel, unterer Rücken, Po|Starker Rücken für schwere Kniebeugen|Stange auf dem oberen Rücken~Knie leicht beugen, Hüfte nach hinten~Oberkörper fast waagerecht, Rücken gerade~Aufrichten|Mit wenig Gewicht beginnen.|5
    barbell|bb_lunge|Ausfallschritt mit Langhantel|Beine, Po|Schwere Beinarbeit für jede Seite|Stange auf dem oberen Rücken~Großer Schritt nach vorn, Knie Richtung Boden~Zurückdrücken~Seite wechseln||6.5
    barbell|bb_incline|Schrägbankdrücken mit Langhantel|Obere Brust, Schultern, Trizeps|Für den oberen Teil der Brust|Lehne auf etwa 30 Grad~Stange zur oberen Brust senken~Nach oben drücken|Mit Partner oder Ablage trainieren.|5.5
    barbell|bb_close|Enges Bankdrücken|Trizeps, Brust|Schweres Training für die Oberarme|Hände etwa schulterbreit greifen~Stange zur unteren Brust, Ellbogen am Körper~Kraftvoll hochdrücken|Mit Partner oder Ablage trainieren.|5
    barbell|bb_floor|Bodendrücken mit Langhantel|Brust, Trizeps|Drücken ohne Bank, schont die Schultern|Rückenlage, Füße aufgestellt~Stange senken, bis die Oberarme den Boden berühren~Nach oben drücken||5
    barbell|bb_skull|Stirndrücken|Trizeps|Klassiker für große Oberarme|Auf der Bank, Arme senkrecht~Stange zur Stirn senken, Oberarme bleiben stehen~Wieder strecken||4
    barbell|bb_shrug|Schulterheben mit Langhantel|Nacken, oberer Rücken|Kräftiger Nacken|Stange vor den Oberschenkeln~Schultern gerade nach oben ziehen~Kurz halten, langsam senken||4
    barbell|bb_upright|Aufrechtes Rudern mit Langhantel|Schultern, Nacken|Breite Schultern|Stange vor den Oberschenkeln, Griff schulterbreit~Ellbogen nach außen oben bis Brusthöhe~Langsam senken|Nur bis Brusthöhe ziehen.|4
    barbell|bb_clean|Umsetzen|Ganzer Körper|Explosive Kraft aus dem Gewichtheben|Stange über der Fußmitte, Rücken gerade~Kraftvoll strecken und Schultern hochziehen~Unter die Stange tauchen und auf den Schultern fangen~Aufstehen|Technik mit leerer Stange lernen.|8
    barbell|bb_pushpress|Schwungdrücken|Schultern, Beine, Trizeps|Mehr Gewicht über den Kopf bringen|Stange auf den vorderen Schultern~Kurz in die Knie gehen~Explosiv strecken und Stange über den Kopf drücken~Kontrolliert zurück||6.5
    barbell|bb_thruster|Thruster mit Langhantel|Beine, Schultern, Trizeps|Kraft und Ausdauer in einem|Tiefe Frontkniebeuge~Kraftvoll aufstehen~Im Schwung die Stange über den Kopf drücken||8.5
    barbell|bb_calf|Wadenheben mit Langhantel|Waden|Schwere Last für starke Waden|Stange auf dem oberen Rücken~Auf die Zehenspitzen~Oben halten, langsam senken||4
    barbell|bb_ohsquat|Überkopf-Kniebeuge|Beine, Schultern, Rumpf|Kraft und Beweglichkeit auf hohem Niveau|Stange mit weitem Griff über den Kopf~Tief in die Hocke, Arme bleiben gestreckt~Hochdrücken|Zuerst mit einem Besenstiel üben.|6.5
    barbell|bb_landpress|Landmine-Drücken|Schultern, obere Brust, Trizeps|Schulterfreundlich schräg nach oben drücken|Ein Ende der Stange in eine Ecke stellen~Das andere Ende vor der Schulter halten~Schräg nach vorn oben drücken~Langsam zurück||4.5
    barbell|bb_tbar|T-Bar-Rudern|Rücken, Bizeps|Schweres Rudern mit festem Stand|Über der Stange stehen, ein Ende in der Ecke~Oberkörper weit nach vorn, Rücken gerade~Griff zum Bauch ziehen~Langsam senken||5.5
    kettlebell|kb_dead|Kreuzheben mit Kettlebell|Po, Beine, unterer Rücken|Der sichere Einstieg ins Heben|Kettlebell zwischen den Füßen~Hüfte nach hinten, Rücken gerade~Mit den Beinen aufstehen~Langsam absetzen||5
    kettlebell|kb_clean|Umsetzen mit Kettlebell|Ganzer Körper|Verbindet Schwung und Kraft|Kettlebell nach hinten schwingen~Hüfte strecken, Kugel nah am Körper hochziehen~Weich vor der Schulter abfangen~Zurückschwingen, nach dem Satz Seite wechseln||8
    kettlebell|kb_press|Drücken mit Kettlebell|Schultern, Trizeps, Bauch|Einseitige Kraft für stabile Schultern|Kettlebell vor der Schulter, Bauch fest~Senkrecht nach oben drücken~Langsam zurück~Nach dem Satz Seite wechseln||4.5
    kettlebell|kb_snatch|Reißen mit Kettlebell|Ganzer Körper|Königsübung mit der Kugel|Kettlebell nach hinten schwingen~Hüfte explosiv strecken~Kugel in einem Zug über den Kopf~Kontrolliert zurückschwingen|Erst Swing und Umsetzen beherrschen.|9
    kettlebell|kb_row|Rudern mit Kettlebell|Rücken, Bizeps|Kräftiger Rücken auf engem Raum|Ausfallschritt, Unterarm auf das vordere Knie~Kettlebell zur Hüfte ziehen~Langsam senken~Nach dem Satz Seite wechseln||4.5
    kettlebell|kb_highpull|High Pull mit Kettlebell|Schultern, Po, oberer Rücken|Schwungvoll für Schulter und Puls|Weiter Stand, Kettlebell mit beiden Händen~Hüfte strecken und Kugel bis zur Brust ziehen~Ellbogen zeigen nach außen~Langsam senken||7
    kettlebell|kb_sumo|Sumo-Kniebeuge mit Kettlebell|Innere Schenkel, Po, Beine|Tiefe Beinarbeit mit aufrechtem Rücken|Weiter Stand, Zehen nach außen~Kettlebell hängt zwischen den Beinen~Gerade nach unten setzen~Hochdrücken||5
    kettlebell|kb_halo|Halo|Schultern, Rumpf|Lockert und kräftigt die Schultern|Kettlebell mit beiden Händen vor dem Gesicht~Langsam eng um den Kopf kreisen~Rumpf bleibt ruhig~Richtung wechseln||3.5
    kettlebell|kb_windmill|Windmühle|Seitlicher Bauch, Schultern, hinterer Oberschenkel|Stabile Schulter und bewegliche Hüfte|Kettlebell mit gestrecktem Arm über dem Kopf~Füße schräg, Hüfte zur Seite schieben~Oberkörper seitlich neigen, freie Hand zum Bein~Langsam aufrichten, dann Seite wechseln|Den Blick auf die Kugel richten.|4.5
    kettlebell|kb_carry|Koffertragen|Bauch, Griff, seitlicher Bauch|Rumpfkraft, die man im Alltag braucht|Eine schwere Kettlebell in einer Hand~Aufrecht bleiben, nicht zur Seite neigen~Langsam gehen, dann Seite wechseln||5
    kettlebell|kb_lunge|Ausfallschritt mit Kettlebell|Beine, Po|Kraft und Gleichgewicht|Kettlebell vor der Brust halten~Großer Schritt nach vorn, hinteres Knie Richtung Boden~Zurückdrücken~Seite wechseln||5.5
    bench|bench_push|Liegestütz an der Bank|Brust, Trizeps, Schultern|Leichter als am Boden|Hände auf die Bank, Körper gerade~Brust zur Kante senken~Kraftvoll hochdrücken||5
    bench|bench_thrust|Hüftheben an der Bank|Po, hinterer Oberschenkel|Starker Po ohne Gewicht|Schulterblätter an die Bankkante~Füße hüftbreit aufstellen~Hüfte heben, bis der Körper waagerecht ist~Oben den Po anspannen||4.5
    bench|bench_split|Bulgarische Kniebeuge ohne Gewicht|Beine, Po|Viel Wirkung ohne Hanteln|Hinteren Fuß auf der Bank ablegen~Gerade nach unten senken~Über den vorderen Fuß hochdrücken~Nach dem Satz Seite wechseln||5
    bench|bench_tuck|Knie anziehen auf der Bank|Bauch, Hüftbeuger|Bauchtraining im Sitzen|Quer auf der Bank sitzen, Hände halten die Kante~Beine lang nach vorn strecken, leicht zurücklehnen~Knie zur Brust ziehen~Wieder strecken||4.5
    bench|bench_legraise|Beinheben auf der Bank|Unterer Bauch, Hüftbeuger|Mehr Weg als am Boden|Rückenlage, Hände halten die Bank hinter dem Kopf~Gestreckte Beine nach oben heben~Langsam senken, nicht ablegen||5
    cable|cable_pulldown|Überzug am Kabel|Breiter Rücken, Bauch|Breiter Rücken ohne Bizeps|Vor dem oberen Kabel stehen, leicht nach vorn neigen~Mit fast gestreckten Armen die Stange zu den Oberschenkeln ziehen~Kurz halten und langsam zurück||4
    cable|cable_crunch|Crunch am Kabel|Bauch|Bauch mit Gewicht trainieren|Vor dem oberen Kabel knien, Seil neben dem Kopf~Bauch einrollen, Ellbogen Richtung Knie~Langsam wieder aufrichten, Hüfte bleibt ruhig||4
    cable|cable_lateral|Seitheben am Kabel|Seitliche Schulter|Gleichmäßiger Zug für breite Schultern|Seitlich zum unteren Kabel stehen, Griff in der äußeren Hand~Arm fast gestreckt bis Schulterhöhe heben~Langsam senken, nach dem Satz Seite wechseln||3.5
    cable|cable_front|Frontheben am Kabel|Vordere Schulter|Dauerspannung für die vordere Schulter|Mit dem Rücken zum unteren Kabel stehen~Griff nach vorn bis Schulterhöhe heben~Langsam senken||3.5
    cable|cable_overhead|Trizepsstrecken über Kopf am Kabel|Trizeps|Trainiert den Trizeps in voller Länge|Mit dem Rücken zum Kabel, Seil hinter dem Kopf~Ellbogen zeigen nach vorn oben~Arme strecken, Oberarme bleiben ruhig||3.5
    cable|cable_through|Pull-Through|Po, hinterer Oberschenkel|Hüftstreckung ohne Last auf dem Rücken|Mit dem Rücken zum unteren Kabel, Seil zwischen den Beinen~Hüfte nach hinten schieben, Rücken gerade~Hüfte kraftvoll strecken||4.5
    cable|cable_hammer|Hammer-Curl am Seil|Bizeps, Unterarm|Dicke Oberarme und starker Griff|Seil am unteren Kabel, Daumen oben~Unterarme beugen, Ellbogen bleiben am Körper~Langsam senken||3.5
    cable|cable_pallof|Pallof Press|Bauch, seitlicher Bauch|Der Rumpf lernt, Drehung zu halten|Seitlich zum Kabel, Griff mit beiden Händen vor der Brust~Arme gerade nach vorn strecken~Der Körper dreht sich nicht mit~Nach dem Satz Seite wechseln||3.5
    cable|cable_squat|Kniebeuge am Kabel|Beine, Po|Das Kabel hilft beim Gleichgewicht|Griff am unteren Kabel vor der Brust halten~Hüfte nach hinten, tief in die Hocke~Brust bleibt aufrecht~Hochdrücken||5
    latpull|lat_under|Latziehen im Untergriff|Rücken, Bizeps|Mehr Kraft aus dem Bizeps|Stange schulterbreit fassen, Handflächen zu dir~Zur oberen Brust ziehen, Ellbogen nah am Körper~Langsam strecken||4.5
    legpress|lp_calf|Wadendrücken an der Beinpresse|Waden|Schwere Last für die Waden|Nur die Fußballen auf den unteren Rand der Platte~Beine fast gestreckt lassen~Fußspitzen wegdrücken, langsam zurück|Sicherung eingerastet lassen, wenn möglich.|3.5
    smith|sm_bench|Bankdrücken an der Multipresse|Brust, Trizeps, Schultern|Schwer drücken, auch ohne Partner|Bank mittig unter die Stange~Stange entriegeln und zur Brustmitte senken~Nach oben drücken und am Ende einhaken||5
    smith|sm_press|Schulterdrücken an der Multipresse|Schultern, Trizeps|Geführte Bewegung für starke Schultern|Auf der Bank sitzen, Stange vor dem Gesicht~Bis zum Kinn senken~Nach oben drücken, ohne ins Hohlkreuz zu fallen||4.5
    smith|sm_lunge|Ausfallschritt an der Multipresse|Beine, Po|Sicherer Stand bei viel Gewicht|Stange auf dem oberen Rücken, ein Fuß weit vorn~Gerade nach unten senken~Über den vorderen Fuß hochdrücken~Nach dem Satz Seite wechseln||5.5
    smith|sm_row|Rudern an der Multipresse|Rücken, Bizeps|Rudern auf fester Bahn|Oberkörper weit nach vorn, Rücken gerade~Stange zum Bauch ziehen~Langsam senken||4.5
    smith|sm_hip|Hip Thrust an der Multipresse|Po, hinterer Oberschenkel|Viel Gewicht für den Po, sicher geführt|Schulterblätter an die Bank, Stange mit Polster auf der Hüfte~Hüfte heben, bis der Körper waagerecht ist~Oben den Po anspannen, langsam senken||5
    smith|sm_calf|Wadenheben an der Multipresse|Waden|Waden schwer und sicher trainieren|Stange auf dem oberen Rücken~Auf die Zehenspitzen hochdrücken~Kurz halten, langsam senken||4
    pullupbar|pu_chin|Klimmzug im Untergriff|Rücken, Bizeps|Etwas leichter als der normale Klimmzug|Stange schulterbreit fassen, Handflächen zu dir~Brust zur Stange ziehen~Langsam ganz ablassen||8
    pullupbar|pu_neg|Negativer Klimmzug|Rücken, Bizeps|Der schnellste Weg zum ersten Klimmzug|Mit einem Hocker nach oben steigen, Kinn über der Stange~So langsam wie möglich ablassen, etwa 5 Sekunden~Wieder hochsteigen||6
    pullupbar|pu_dead|Aushängen|Unterarm, Schultern, Rücken|Starker Griff und ein entlasteter Rücken|Stange schulterbreit fassen~Mit gestreckten Armen hängen~Schultern leicht aktiv halten, ruhig atmen||3
    pullupbar|pu_scap|Schulterblatt-Klimmzug|Oberer Rücken, Nacken|Aktiviert den Rücken für saubere Klimmzüge|Mit gestreckten Armen hängen~Nur die Schultern nach unten ziehen~Der Körper hebt sich wenige Zentimeter~Langsam lösen||4
    pullupbar|pu_legs|Hängendes Beinheben|Unterer Bauch, Hüftbeuger|Die schwere Stufe nach dem Knieheben|An der Stange hängen, Schultern aktiv~Gestreckte Beine bis zur Waagerechten heben~Langsam senken, ohne zu schwingen|Zu schwer? Knie beugen.|5
    dipbar|dip_hold|Stütz am Barren|Trizeps, Schultern, Bauch|Grundkraft für Dips|Am Barren hochdrücken, Arme gestreckt~Schultern tief, Körper ruhig~Halten und gleichmäßig atmen||4
    dipbar|dip_knee|Knieheben am Barren|Bauch, Hüftbeuger|Bauchtraining im Stütz|Im Stütz stehen, Arme gestreckt~Knie bis über die Hüfte ziehen~Langsam senken, ohne Schwung||5
    band|band_squat|Kniebeuge mit Band|Beine, Po|Oben am schwersten, unten gelenkschonend|Auf dem Band stehen, Enden auf Schulterhöhe halten~Hüfte nach hinten, tief in die Hocke~Gegen das Band hochdrücken||5
    band|band_curl|Curl mit Band|Bizeps|Bizeps trainieren, wo immer du bist|Auf dem Band stehen, Enden greifen~Hände zur Schulter ziehen, Ellbogen am Körper~Langsam ablassen||3.5
    band|band_press|Schulterdrücken mit Band|Schultern, Trizeps|Starke Schultern ohne Hanteln|Auf dem Band stehen, Hände auf Schulterhöhe~Nach oben strecken~Langsam zurück||4
    band|band_lateral|Seitheben mit Band|Seitliche Schulter|Breite Schultern mit wenig Aufwand|Auf dem Band stehen, Enden greifen~Arme zur Seite bis Schulterhöhe heben~Langsam senken||3.5
    band|band_dead|Kreuzheben mit Band|Po, hinterer Oberschenkel, unterer Rücken|Richtig heben, ganz ohne Gewichte|Auf dem Band stehen, Enden kurz fassen~Hüfte nach hinten, Rücken gerade~Gegen das Band aufrichten||5
    band|band_pushdown|Trizepsdrücken mit Band|Trizeps|Wie am Kabelzug, nur zu Hause|Band oben an einer Tür oder Stange befestigen~Ellbogen am Körper, Hände nach unten strecken~Langsam zurück|Vorher prüfen, ob das Band fest sitzt.|3.5
    band|band_chest|Brustdrücken mit Band|Brust, Trizeps, Schultern|Liegestütz-Kraft im Stehen|Band hinter dir auf Brusthöhe befestigen~Hände vor der Brust, ein Fuß vorn~Nach vorn drücken und langsam zurück|Vorher prüfen, ob das Band fest sitzt.|4
    band|band_facepull|Face Pull mit Band|Hintere Schulter, oberer Rücken|Gegen runde Schultern vom Sitzen|Band auf Kopfhöhe befestigen~Zum Gesicht ziehen, Ellbogen nach außen~Schulterblätter zusammen, langsam zurück|Vorher prüfen, ob das Band fest sitzt.|3.5
    band|band_morning|Good Morning mit Band|Hinterer Oberschenkel, unterer Rücken, Po|Kräftigt die ganze Rückseite|Auf dem Band stehen, das andere Ende liegt im Nacken~Hüfte nach hinten, Rücken gerade~Aufrichten und den Po anspannen||4.5
    band|band_clam|Muschel mit Band|Po, seitliche Hüfte|Stabile Hüfte und stabile Knie|Rückenlage, Füße aufgestellt, Band über den Knien~Knie gegen das Band nach außen drücken~Langsam zusammenführen||3
    medball|mb_wall|Wall Ball|Beine, Schultern, Ausdauer|Beine, Schultern und Puls in einem|Ball vor der Brust, tief in die Hocke~Explosiv aufstehen und den Ball hoch an die Wand werfen~Fangen und direkt in die nächste Hocke||8
    medball|mb_lunge|Ausfallschritt mit Drehung|Beine, Po, seitlicher Bauch|Beine und Rumpf zugleich|Ball vor der Brust~Großer Schritt nach vorn, Knie Richtung Boden~Oberkörper über das vordere Bein drehen~Zurück und Seite wechseln||6
    medball|mb_situp|Sit-up mit Ball|Bauch|Mehr Widerstand für den Bauch|Rückenlage, Ball hinter dem Kopf~Aufrollen und den Ball zu den Füßen führen~Langsam zurückrollen||5.5
    medball|mb_pushup|Liegestütz auf dem Ball|Brust, Trizeps, Bauch|Enge Hände und ein wackeliger Untergrund|Beide Hände auf den Ball, Körper gerade~Brust zum Ball senken~Hochdrücken, Rumpf bleibt ruhig|Zu schwer? Knie auf den Boden.|7
    hyper|hy_hold|Rücken halten|Unterer Rücken, Po|Ausdauer für eine gute Haltung|Hüfte auf das Polster, Fersen fest~Körper in einer Linie halten~Ruhig atmen, nicht ins Hohlkreuz||3.5
    treadmill|tm_easy|Lockerer Dauerlauf|Beine, Waden, Herz|Die Grundlage für jede Ausdauer|Tempo so wählen, dass du noch reden kannst~Kurze, schnelle Schritte, Blick nach vorn~20 bis 45 Minuten gleichmäßig laufen||8.5
    rower|row_int|Ruder-Intervalle|Beine, Rücken, Bizeps|Viel Wirkung in kurzer Zeit|5 Minuten locker einrudern~1 Minute kräftig, 1 Minute locker, 6 bis 10 Runden~Kraft aus den Beinen holen, dann der Zug||10
    crosstrainer|ct_int|Crosstrainer-Intervalle|Beine, Po, Schultern|Hoher Puls ohne Stöße|5 Minuten locker beginnen~1 Minute mit hohem Widerstand, 2 Minuten locker~6 bis 8 Runden, aufrecht bleiben||8
    stepper|st_int|Treppen-Intervalle|Po, Beine, Waden|Starke Beine und ein starkes Herz|5 Minuten locker beginnen~1 Minute schnell, 1 Minute langsam, 8 Runden~Nur leicht festhalten, ganzer Fuß auf die Stufe||9.5
    body|boxstance|Boxstellung und Deckung|Schultern, Beine, Rumpf|Die Grundhaltung für alles andere|Linker Fuß eine Schrittlänge vor, rechte Ferse leicht angehoben~Knie locker, Gewicht auf beiden Füßen~Fäuste ans Kinn, Ellbogen dicht an die Rippen~Kinn leicht senken und locker auf den Ballen federn|Linkshänder stellen den rechten Fuß nach vorn.|4
    body|jab|Jab|Schultern, Trizeps|Der schnelle, gerade Schlag mit der vorderen Hand|Boxstellung, Fäuste am Kinn~Vordere Faust gerade nach vorn strecken, dabei die Hand nach innen drehen~Die hintere Hand schützt weiter das Kinn~Auf demselben Weg schnell zurück~Nach dem Satz Seite wechseln|Der Arm streckt sich, der Ellbogen wird aber nie durchgeschlagen.|6
    body|cross|Cross|Schultern, Brust, Rumpf|Die gerade Schlaghand mit viel Kraft aus der Hüfte|Boxstellung, Fäuste am Kinn~Hintere Ferse nach außen drehen, Hüfte und Schulter drehen mit~Hintere Faust gerade nach vorn strecken~Schnell zurück in die Deckung~Nach dem Satz Seite wechseln|Die Kraft kommt aus Bein und Hüfte, nicht aus dem Arm.|6.5
    body|hook|Haken|Schultern, Brust, seitlicher Bauch|Der seitliche Schlag für die kurze Distanz|Boxstellung, Fäuste am Kinn~Vorderen Ellbogen auf Schulterhöhe heben, Arm bleibt rechtwinklig~Vorderen Fuß, Hüfte und Schulter zusammen eindrehen~Faust stoppt vor dem Gesicht, dann zurück~Nach dem Satz Seite wechseln|Der Arm bleibt gebeugt, der Körper dreht ihn.|6.5
    body|bodyshot|Schlag zum Körper|Beine, Schultern, Rumpf|Kräftigt die Beine und bringt Tiefe ins Boxen|Boxstellung, Fäuste am Kinn~Knie beugen, bis die Schulter auf Zielhöhe ist~Hintere Faust gerade auf Bauchhöhe strecken~Hochdrücken und zurück in die Deckung|Aus den Knien tiefer gehen, der Rücken bleibt gerade.|7
    body|combo12|Jab und Cross|Schultern, Brust, Rumpf|Die wichtigste Kombination beim Boxen|Boxstellung, Fäuste am Kinn~Mit der vorderen Hand gerade schlagen~Sofort mit der hinteren Hand nachsetzen, Hüfte dreht mit~Beide Fäuste zurück ans Kinn|Erst sauber, dann schnell.|7.5
    body|combo123|Jab, Cross, Haken|Schultern, Brust, seitlicher Bauch|Drei Schläge, die den ganzen Rumpf drehen|Boxstellung, Fäuste am Kinn~Jab mit der vorderen Hand~Cross mit der hinteren Hand~Haken mit der vorderen Hand, dann zurück in die Deckung|Nach jedem Schlag kurz an die Deckung denken.|7.5
    body|comboupper|Jab, Cross, Aufwärtshaken|Schultern, Bizeps, Rumpf|Wechsel zwischen gerade und von unten|Boxstellung, Fäuste am Kinn~Jab und Cross schlagen~Knie leicht beugen und die Faust von unten hochführen~Zurück in die Deckung||7.5
    body|comboduck|Schlagen und abtauchen|Beine, Schultern, Rumpf|Schlagen, ausweichen und kontern|Boxstellung, Fäuste am Kinn~Jab und Cross schlagen~Knie beugen und unter dem gedachten Schlag abtauchen~Hochdrücken und mit dem Cross kontern|Beim Abtauchen nach vorn schauen.|8
    body|combokick|Jab, Cross, Frontkick|Ganzer Körper|Kickboxen mit Armen und Beinen|Kampfstellung, Fäuste am Kinn~Jab und Cross schlagen~Hinteres Knie hochziehen und den Fuß nach vorn stoßen~Fuß zurückziehen und wieder in die Kampfstellung||8.5
    body|fastpunch|Schnelle Fäuste|Schultern, Arme, Ausdauer|Endspurt für Schultern und Puls|Schulterbreit stehen, Knie locker~Kurze, schnelle Schläge abwechselnd nach vorn~Schultern tief lassen und weiteratmen|Lieber kurz und locker als hart.|9
    body|duck|Abtauchen|Beine, Po, Rumpf|Ausweichen nach unten, kräftigt die Beine|Boxstellung, Fäuste am Kinn~Knie beugen und gerade nach unten gehen~Blick bleibt nach vorn, Rücken bleibt gerade~Kräftig wieder hochdrücken||6
    body|slip|Pendeln zur Seite|Seitlicher Bauch, Beine|Mit dem Kopf aus der Schlaglinie gehen|Boxstellung, Fäuste am Kinn~Gewicht auf ein Bein, Oberkörper leicht zur Seite neigen~Über die Mitte zur anderen Seite~Die Fäuste bleiben oben|Nur eine Kopfbreite, mehr braucht es nicht.|5.5
    body|rollunder|Unter dem Haken durch|Beine, Po, seitlicher Bauch|Abrollen unter einem seitlichen Schlag|Boxstellung, Fäuste am Kinn~Knie beugen und den Körper in einem U nach unten führen~Auf der anderen Seite wieder hochkommen~Danach zurück in die andere Richtung|Die Bewegung kommt aus den Beinen, nicht aus dem Rücken.|7
    body|shuffle|Vor und zurück gleiten|Waden, Beine, Ausdauer|Beinarbeit, mit der du den Abstand bestimmst|Boxstellung auf den Fußballen~Zum Vorgehen setzt der vordere Fuß zuerst, der hintere folgt~Zum Zurückgehen setzt der hintere Fuß zuerst~Die Füße kreuzen sich nie|Kleine Schritte, die Fäuste bleiben oben.|7
    body|roundhouse|Rundtritt|Beine, Po, seitlicher Bauch|Der bekannteste Tritt im Kickboxen|Kampfstellung, Fäuste am Kinn~Standfuß nach außen drehen~Knie zur Seite hochziehen und die Hüfte eindrehen~Unterschenkel herumschnappen lassen~Fuß zurückziehen, nach dem Satz Seite wechseln|Anfangs nur bis Kniehöhe treten.|8
    body|lowkick|Tiefer Rundtritt|Beine, Po, seitlicher Bauch|Tritt auf Oberschenkelhöhe, gut zum Einstieg|Kampfstellung, Fäuste am Kinn~Standfuß nach außen drehen, Hüfte dreht mit~Mit dem Schienbein auf Oberschenkelhöhe treten~Zurück, nach dem Satz Seite wechseln||7.5
    body|sidekick|Seitkick|Po, Beine, seitlicher Bauch|Kräftiger Stoß mit der Ferse|Seitlich zum Ziel stehen, Fäuste am Kinn~Knie vor den Körper ziehen~Bein zur Seite strecken, die Ferse stößt nach vorn~Knie zurückziehen und absetzen~Nach dem Satz Seite wechseln|Der Standfuß zeigt vom Ziel weg.|8
    body|backkick|Tritt nach hinten|Po, hinterer Oberschenkel, Rücken|Kraft für Po und Rückseite|Kampfstellung, Fäuste am Kinn~Über die Schulter nach hinten schauen~Knie anziehen und die Ferse gerade nach hinten stoßen~Zurück, nach dem Satz Seite wechseln||7.5
    body|elbowstrike|Ellbogenschlag|Schultern, seitlicher Bauch, Rumpf|Kurze, kraftvolle Drehung aus dem Muay Thai|Kampfstellung, Fäuste am Kinn~Hinteren Ellbogen anheben, die Hand bleibt nah an der Brust~Hüfte und Schulter eindrehen, der Ellbogen geht waagerecht nach vorn~Zurück, nach dem Satz Seite wechseln||7
    mob|neckside|Nacken seitlich dehnen|Nacken, Schultern|Löst den verspannten Nacken nach langem Sitzen|Aufrecht sitzen oder stehen~Ohr langsam Richtung Schulter neigen~Eine Hand legt sich leicht auf den Kopf, ohne zu ziehen~Die andere Schulter bleibt tief~Seite wechseln|Es soll ziehen, aber nie weh tun.|1.8
    mob|wriststretch|Unterarm dehnen|Unterarm, Handgelenke|Entlastet nach Tippen, Handy und Griffkraft|Einen Arm auf Schulterhöhe nach vorn strecken, Handfläche nach oben~Mit der anderen Hand die Finger sanft nach unten ziehen~Danach die Handfläche nach unten drehen und die Hand zum Körper ziehen~Seite wechseln||1.8
    mob|latstretch|Breiten Rücken dehnen|Breiter Rücken, seitlicher Bauch|Mehr Weite nach Rudern, Klimmzügen und Sitzen|Schulterbreit stehen, einen Arm über den Kopf strecken~Mit der anderen Hand das Handgelenk greifen~Oberkörper zur Seite ziehen, die Hüfte bleibt in der Mitte~Seite wechseln||1.8
    mob|adductor|Innenschenkel im Stehen dehnen|Innere Oberschenkel, Hüfte|Für Kampfsport, Fußball und tiefe Kniebeugen|Breit stehen, beide Füße zeigen nach vorn~Gewicht auf ein Bein, dieses Knie beugen~Das andere Bein bleibt gestreckt~Seite wechseln||1.8
    mob|lyingtwist|Drehung im Liegen|Unterer Rücken, Po, seitlicher Bauch|Lockert Rücken und Hüfte am Abend|Rückenlage, Arme zur Seite legen~Ein Knie anziehen und über den Körper zur anderen Seite sinken lassen~Beide Schultern bleiben am Boden~Ruhig atmen, dann Seite wechseln||1.8
    mob|itband|Außenschenkel dehnen|Äußerer Oberschenkel, Hüfte|Hilft Läufern gegen Ziehen außen am Knie|Aufrecht stehen und ein Bein hinter dem anderen kreuzen~Den Arm der hinteren Seite über den Kopf führen~Oberkörper zur anderen Seite neigen, bis es außen an der Hüfte zieht~Seite wechseln||1.8
    mob|seattwist|Drehen auf dem Stuhl|Rücken, seitlicher Bauch|Macht den Rücken im Büro wieder beweglich|Aufrecht auf dem Stuhl sitzen, Füße fest am Boden~Eine Hand aufs andere Knie, die andere an die Lehne~Beim Ausatmen den Oberkörper weiter drehen~Seite wechseln||1.8
    mob|seatpigeon|Hüfte auf dem Stuhl öffnen|Po, Hüfte|Gegen steife Hüften vom Sitzen|Aufrecht auf dem Stuhl sitzen~Einen Knöchel auf das andere Knie legen~Oberkörper mit geradem Rücken nach vorn neigen~Seite wechseln||1.8
    mob|handsup|Lang machen und strecken|Rücken, Schultern|Der schnellste Muntermacher am Schreibtisch|Aufrecht stehen oder sitzen~Finger verschränken und die Handflächen nach oben drücken~Beim Einatmen lang machen~Beim Ausatmen die Schultern sinken lassen||1.8
    """

    /// Kennung, Art (g = Gewicht, k = Körpergewicht, z = Zeit, a = Ausdauer; s = je Seite), Muskelgruppen
    static let kinds: String = """
    squat k beine po, pushup k brust schultern arme, plank z bauch ruecken, lunge k beine po, jumpingjack k beine brust ruecken schultern arme bauch po, highknees k beine po,
    glutebridge k po beine, wallsit z beine, chairdip k arme schultern, calfraise k beine, kneepush k brust schultern arme, pikepush k schultern arme,
    sideplank zs bauch po, deadbug k bauch, birddog k ruecken po schultern, legraise k bauch po, jumpsquat k beine po, sidelunge k beine po,
    skater k beine po ausdauer, hundred z bauch, splitsquat ks beine po, sitstand k beine po, wallpush k brust schultern arme, hollow z bauch po,
    bearcrawl z bauch schultern beine, shadowbox z schultern bauch ausdauer kampf, wallhand z schultern bauch arme, neckroll z ruecken schultern, catcow k ruecken, mountain k bauch schultern ausdauer,
    burpee k beine brust ruecken schultern arme bauch po, breath g, rest g, db_curl g arme, db_press g schultern arme, db_row gs ruecken arme,
    db_goblet g beine po bauch, db_floor g brust arme, db_bench g brust arme schultern, db_hammer g arme, db_incline g brust schultern arme, db_shrug g ruecken,
    db_calf g beine, db_split gs beine po, db_thruster g beine schultern arme, db_carry g arme bauch ruecken, db_lateral g schultern, db_rdl g beine po ruecken,
    db_lunge g beine po, db_tri g arme, bb_squat g beine po ruecken, bb_dead g ruecken po beine, bb_bench g brust arme schultern, bb_curl g arme,
    bb_ohp g schultern arme bauch, bb_front g beine po bauch, bb_row g ruecken arme, bb_hip g po beine, bench_dip k arme, declinepush k brust schultern arme,
    boxjump k beine po, bench_step k beine po, kb_swing g po ruecken beine, kb_goblet g beine po, tm_walk a beine ausdauer, tm_interval a ausdauer,
    bike_steady a beine ausdauer, bike_hiit a beine ausdauer, row_steady a beine ruecken arme, ct_steady a beine arme ausdauer, lat_pull g ruecken arme, cable_row g ruecken,
    cable_fly g brust, cable_push g arme, cable_curl g arme, cable_kick gs po beine, cable_face g schultern ruecken, lp_press g beine po,
    le_ext g beine, lc_curl g beine, cp_press g brust arme, sp_press g schultern, sm_squat g beine po, pu_pull k ruecken arme,
    pu_hang k bauch, dip_dip k arme brust, band_pull k schultern ruecken, band_walk k po, band_row k ruecken arme, mat_crunch k bauch,
    mat_superman k ruecken, mb_twist k bauch, mb_slam k beine brust ruecken schultern arme bauch po, st_climb a beine po ausdauer, ab_crunch g bauch, hy_ext k ruecken po,
    onelegstand zs beine dehnen, standscale zs beine po ruecken dehnen, tree zs beine po dehnen, childpose z ruecken schultern po dehnen, downdog z beine schultern dehnen, cobra z bauch schultern ruecken dehnen,
    hipflexor zs po beine dehnen, forwardfold z beine ruecken dehnen, quadstretch zs beine dehnen, calfstretch zs beine dehnen, cheststretch z brust schultern dehnen, pelvictilt k bauch ruecken dehnen,
    frontsplit zs po beine dehnen, straddle z beine dehnen, legswall z beine ruecken dehnen, sidebend ks bauch ruecken dehnen, butterfly z beine po dehnen, kneeschest z ruecken po dehnen,
    deepsquat z po beine ruecken dehnen, warrior zs beine po schultern dehnen, closepush k arme brust schultern, highplank z bauch schultern brust, shouldertap k bauch schultern arme, plankupdown k bauch arme schultern,
    plankleg k bauch po ruecken, reverseplank z po ruecken schultern, sideplankdip ks bauch po, lsit z bauch po arme, wallangel k schultern ruecken, singlebridge ks po beine,
    bridgemarch k po bauch beine, donkeykick ks po beine, legabduct ks po, legkickback ks po beine, sidelyingleg ks po bauch, reverselunge k beine po,
    curtsy k po beine, sumosquat k beine po, pistol k beine po, squathold z beine po, goodmorning k beine ruecken po, singlerdl ks beine po,
    singlecalf ks beine, tibraise k beine, nordic k beine po, reversenordic k beine po, lungejump k beine po ausdauer, tuckjump k beine bauch ausdauer,
    broadjump k beine po, buttkick k beine, march k beine po, stepjack k beine brust ruecken schultern arme bauch po, sealjack k brust schultern beine, inchworm k bauch schultern beine,
    crabhold k po arme schultern, crabwalk k arme schultern po, bearhold z bauch schultern beine, sprawl k beine brust ruecken schultern arme bauch po kampf, situp k bauch po, bicycle k bauch,
    reversecrunch k bauch, flutter k bauch po, vup k bauch po, toetouch k bauch, boat z bauch po ruecken, twist k bauch,
    swimmer k ruecken po schultern, proney k ruecken schultern, backlift k ruecken, jumprope k beine ausdauer, uppercut k schultern arme bauch kampf, frontkick k beine po bauch kampf,
    kneestrike ks bauch po beine kampf, chintuck k ruecken dehnen, shoulderroll z schultern ruecken dehnen, armcircle z schultern dehnen, armcross zs schultern dehnen, tristretch zs arme schultern dehnen,
    chestwall zs brust schultern dehnen, wallshoulder z schultern ruecken dehnen, puppy z schultern ruecken brust dehnen, wristrock k arme dehnen, updog z bauch brust po dehnen, sphinx z ruecken bauch dehnen,
    rockback k po ruecken dehnen, rolldown k ruecken beine dehnen, seatedtwist zs bauch ruecken dehnen, seatedside zs bauch ruecken dehnen, camel z brust po bauch dehnen, bow z ruecken brust beine dehnen,
    locust z ruecken po dehnen, plow z ruecken beine dehnen, shoulderstand z bauch schultern dehnen, wheel z ruecken schultern po dehnen, halfsplit zs beine dehnen, crescent zs po beine schultern dehnen,
    lizard zs po beine dehnen, pigeon zs po dehnen, figurefour zs po dehnen, seatedfold z beine ruecken dehnen, hamlying zs beine dehnen, hamchair zs beine dehnen,
    cossack k beine po dehnen, couch zs po beine dehnen, pronequad zs beine dehnen, anklerock ks beine dehnen, calfbent zs beine dehnen, toesit z beine dehnen,
    happybaby z po beine ruecken dehnen, legswing ks po beine dehnen, sideswing ks po beine dehnen, hipcircle z po ruecken dehnen, morningstretch k ruecken schultern dehnen, chairpose z beine po ruecken dehnen,
    warriorone zs beine po schultern dehnen, triangle zs bauch beine po dehnen, sideangle zs beine bauch po dehnen, dolphin z schultern beine bauch dehnen, dancer zs beine ruecken dehnen, tandem z beine dehnen,
    tandemwalk z beine dehnen, heelwalk z beine dehnen, toewalk z beine dehnen, seatmarch k po beine dehnen, seatkick k beine dehnen, seatcat k ruecken dehnen,
    seatfold z ruecken po dehnen, stufe z ruecken dehnen, bellybreath z bauch, savasana z, heelslide k beine dehnen, db_front g schultern,
    db_rear g schultern ruecken, db_pullover g ruecken brust, db_kickback g arme, db_skull g arme, db_conc gs arme, db_inclcurl g arme,
    db_seatpress g schultern arme, db_squat g beine po, db_sumo g beine po, db_dead g po ruecken beine, db_singlerdl gs beine po, db_stepup gs beine po,
    db_revlunge g beine po, db_sidelunge g beine po, db_bentrow g ruecken arme, db_renegade g ruecken bauch arme, db_upright g schultern ruecken, db_arnold g schultern arme,
    db_snatch gs beine brust ruecken schultern arme bauch po, db_clean g beine ruecken schultern, db_swing g po beine ruecken, db_sidebend gs bauch, db_bridge g po beine, db_wrist g arme,
    db_overcarry g schultern bauch, db_chestrow g ruecken schultern arme, db_fly g brust, db_situp g bauch po, bb_sumo g po beine ruecken, bb_rdl g beine po ruecken,
    bb_morning g beine ruecken po, bb_lunge g beine po, bb_incline g brust schultern arme, bb_close g arme brust, bb_floor g brust arme, bb_skull g arme,
    bb_shrug g ruecken, bb_upright g schultern ruecken, bb_clean g beine brust ruecken schultern arme bauch po, bb_pushpress g schultern beine arme, bb_thruster g beine schultern arme, bb_calf g beine,
    bb_ohsquat g beine schultern bauch, bb_landpress g schultern brust arme, bb_tbar g ruecken arme, kb_dead g po beine ruecken, kb_clean gs beine brust ruecken schultern arme bauch po, kb_press gs schultern arme bauch,
    kb_snatch g beine brust ruecken schultern arme bauch po, kb_row gs ruecken arme, kb_highpull g schultern po ruecken, kb_sumo g beine po, kb_halo k schultern bauch, kb_windmill gs bauch schultern beine,
    kb_carry gs bauch arme, kb_lunge g beine po, bench_push k brust arme schultern, bench_thrust k po beine, bench_split ks beine po, bench_tuck k bauch po,
    bench_legraise k bauch po, cable_pulldown g ruecken bauch, cable_crunch g bauch, cable_lateral gs schultern, cable_front g schultern, cable_overhead g arme,
    cable_through g po beine, cable_hammer g arme, cable_pallof gs bauch, cable_squat g beine po, lat_under g ruecken arme, lp_calf g beine,
    sm_bench g brust arme schultern, sm_press g schultern arme, sm_lunge gs beine po, sm_row g ruecken arme, sm_hip g po beine, sm_calf g beine,
    pu_chin k ruecken arme, pu_neg k ruecken arme, pu_dead z arme schultern ruecken, pu_scap k ruecken, pu_legs k bauch po, dip_hold z arme schultern bauch,
    dip_knee k bauch po, band_squat k beine po, band_curl k arme, band_press k schultern arme, band_lateral k schultern, band_dead k po beine ruecken,
    band_pushdown k arme, band_chest k brust arme schultern, band_facepull k schultern ruecken, band_morning k beine ruecken po, band_clam k po, mb_wall k beine schultern ausdauer,
    mb_lunge k beine po bauch, mb_situp k bauch, mb_pushup k brust arme bauch, hy_hold z ruecken po, tm_easy a beine ausdauer, row_int a beine ruecken arme,
    ct_int a beine po schultern, st_int a po beine, boxstance z schultern beine bauch kampf, jab ks schultern arme kampf, cross ks schultern brust bauch kampf, hook ks schultern brust bauch kampf,
    bodyshot k beine schultern bauch kampf, combo12 z schultern brust bauch kampf, combo123 z schultern brust bauch kampf, comboupper z schultern arme bauch kampf, comboduck z beine schultern bauch kampf, combokick z beine brust ruecken schultern arme bauch po kampf,
    fastpunch z schultern arme ausdauer kampf, duck k beine po bauch kampf, slip z bauch beine kampf, rollunder z beine po bauch kampf, shuffle z beine ausdauer kampf, roundhouse ks beine po bauch kampf,
    lowkick ks beine po bauch kampf, sidekick ks po beine bauch kampf, backkick ks po beine ruecken kampf, elbowstrike ks schultern bauch kampf, neckside zs ruecken schultern dehnen, wriststretch zs arme dehnen,
    latstretch zs ruecken bauch dehnen, adductor zs beine po dehnen, lyingtwist zs ruecken po bauch dehnen, itband zs beine po dehnen, seattwist zs ruecken bauch dehnen, seatpigeon zs po dehnen,
    handsup z ruecken schultern dehnen
    """

    static let groups: [(id: String, name: String)] = [("dehnen", "Dehnen"), ("kampf", "Boxen und Kampfsport"), ("brust", "Brust"), ("ruecken", "Rücken"), ("schultern", "Schultern"), ("arme", "Arme"), ("bauch", "Bauch"), ("beine", "Beine"), ("po", "Po und Hüfte"), ("ausdauer", "Ausdauer")]

    /// Kennung|Häufiger Fehler|Leichter|Schwerer|neue Schritte, falls die alten zu knapp waren
    static let details: String = """
    squat|Knie fallen nach innen. Drück sie leicht nach außen, über die Zehen.|Auf einen Stuhl setzen und wieder aufstehen.|Unten zwei Sekunden halten oder eine Hantel vor die Brust nehmen.|Füße schulterbreit, Zehen leicht nach außen~Hüfte nach hinten schieben, als würdest du dich setzen~Brust bleibt oben, Fersen fest am Boden~Oberschenkel bis waagerecht, dann über den ganzen Fuß hochdrücken
    pushup|Die Hüfte hängt durch. Spann Bauch und Po an wie beim Unterarmstütz.|Auf den Knien oder mit den Händen auf einer Tischkante.|Drei Sekunden lang senken oder die Füße erhöht ablegen.|Hände etwas breiter als die Schultern, Finger nach vorn~Vom Kopf bis zu den Fersen eine Linie~Brust bis kurz über den Boden senken, Ellbogen schräg nach hinten~Den Boden wegdrücken und oben fest bleiben
    plank|Der Po steht hoch oder hängt durch. Zieh den Bauchnabel leicht ein.|Knie auf dem Boden lassen.|Abwechselnd ein Bein heben.|Unterarme parallel, Ellbogen unter den Schultern~Füße aufstellen, Knie strecken~Bauch und Po anspannen, der Körper bildet eine Linie~Blick zum Boden, ruhig weiteratmen
    lunge|Das vordere Knie kippt nach innen. Schau, dass es über dem Fuß bleibt.|Nur halb senken und dich an einer Wand abstützen.|Unten zwei Sekunden halten oder Hanteln nehmen.|Aufrecht stehen, Bauch fest~Großen Schritt nach vorn setzen~Hinteres Knie senken, bis es fast den Boden berührt~Über die vordere Ferse zurückdrücken und die Seite wechseln
    jumpingjack|Hartes Landen auf der Ferse. Lande leise auf dem Vorderfuß.|Ohne Sprung: Fuß für Fuß zur Seite setzen.|Schneller springen oder unten kurz in die Knie gehen.|Aufrecht stehen, Arme am Körper~Beine springend öffnen, Arme über die Seite nach oben~Weich landen, Knie locker~Zurückspringen und gleich weiter
    highknees|Der Oberkörper lehnt sich zurück. Bleib aufrecht und zieh die Knie zu dir.|Marschieren statt laufen.|Tempo steigern, die Hände sind das Ziel für die Knie.|Aufrecht stehen, auf den Vorderfuß gehen~Knie abwechselnd bis Hüfthöhe ziehen~Arme gegengleich mitschwingen~Kurze, schnelle Bodenkontakte
    glutebridge|Hochdrücken aus dem Rücken. Kipp zuerst das Becken und spann den Po an.|Nur halb so hoch heben.|Ein Bein strecken oder oben drei Sekunden halten.|Rückenlage, Füße hüftbreit nah am Po aufstellen~Bauch anspannen und das Becken heben~Oben bilden Knie, Hüfte und Schultern eine Linie~Po fest anspannen, dann Wirbel für Wirbel ablegen
    wallsit|Die Hände stützen sich auf den Oberschenkeln ab. Lass die Arme hängen.|Weniger tief rutschen.|Abwechselnd eine Ferse heben.|Rücken flach an die Wand, Füße einen großen Schritt davor~Runterrutschen, bis die Knie im rechten Winkel sind~Knie über den Fersen, ganzer Rücken an der Wand~Halten und ruhig atmen
    chairdip|Die Schultern rutschen zu den Ohren. Zieh sie tief und bleib nah am Stuhl.|Knie stärker beugen, die Füße tragen mit.|Beine strecken.|Vorn auf einen festen Stuhl setzen, Hände neben den Po~Po vor die Kante schieben, Arme gestreckt~Ellbogen gerade nach hinten beugen, höchstens bis zum rechten Winkel~Wieder hochdrücken, ohne zu schwingen
    calfraise|Zu schnell und mit Schwung. Zähl beim Senken bis drei.|An einer Wand festhalten.|Auf einer Treppenstufe die Fersen tiefer senken.|Aufrecht stehen, Füße hüftbreit~Auf die Fußballen hochdrücken, Gewicht auf dem großen Zeh~Oben eine Sekunde halten~Langsam absenken
    neckroll|Der Kopf rollt weit nach hinten. Bleib vorn und auf der Seite.|Nur zur Seite neigen.|Die Schulter der gestreckten Seite aktiv nach unten ziehen.|Aufrecht sitzen oder stehen, Schultern tief~Ohr langsam Richtung Schulter neigen~Kinn über die Brust zur anderen Seite führen~Ruhig weiteratmen, nie ruckartig
    catcow|Nur der Kopf bewegt sich. Beweg die Wirbelsäule vom Becken bis zum Nacken.|Kleiner bewegen.|Jede Stellung drei Atemzüge halten.|Vierfüßlerstand, Hände unter den Schultern~Einatmen: Bauch sinken lassen, Brust und Blick heben~Ausatmen: Rücken rund machen, Kinn zur Brust~Langsam im Atem wechseln
    mountain|Der Po wandert nach oben. Halt die Schultern über den Händen.|Langsam gehen, Fuß für Fuß.|Doppeltes Tempo oder Knie zum anderen Ellbogen.|Hoher Stütz, Hände unter den Schultern~Ein Knie zur Brust ziehen~Im Sprung oder Schritt das Bein wechseln~Hüfte bleibt tief, Bauch fest
    burpee|Mit rundem Rücken in den Stütz fallen. Setz erst die Hände fest auf und spann den Bauch an.|Ohne Sprung: Füße einzeln zurücksetzen.|Unten einen Liegestütz einbauen.|Aus dem Stand in die Hocke, Hände auf den Boden~Füße nach hinten springen, kurz fester Stütz~Füße wieder nach vorn springen~Kraftvoll hochspringen, Arme nach oben
    breath|Hochgezogene Schultern. Lass den Bauch arbeiten, nicht die Brust.|Drei Sekunden ein, fünf aus.|Vier Sekunden ein, acht aus.|Bequem sitzen, stehen oder liegen~Eine Hand auf den Bauch legen~Vier Sekunden durch die Nase einatmen~Sechs Sekunden langsam ausatmen
    rest|Hinsetzen und ganz stoppen. Bleib leicht in Bewegung, dann erholt sich der Puls schneller.|||Locker auf der Stelle gehen~Arme ausschütteln~Tief durchatmen
    kneepush|Der Po bleibt oben stehen. Schieb die Hüfte nach vorn in die Linie.|Hände auf eine Tischkante.|Langsam in drei Sekunden senken, dann der normale Liegestütz.|
    pikepush|Die Ellbogen fallen weit nach außen. Führ sie schräg nach hinten.|Hände auf eine Bank stützen.|Füße erhöht ablegen.|
    sideplank|Die Hüfte sinkt ab. Drück sie Richtung Decke.|Unteres Knie ablegen.|Oberes Bein anheben.|
    deadbug|Der untere Rücken löst sich vom Boden. Streck weniger weit.|Nur die Beine bewegen, Arme bleiben oben.|Kleine Hanteln in den Händen halten.|
    birddog|Die Hüfte kippt zur Seite. Stell dir ein volles Glas auf dem Rücken vor.|Nur das Bein strecken.|Ellbogen und Knie unter dem Bauch zusammenführen.|
    legraise|Der Rücken wird hohl. Drück ihn fest in die Matte.|Knie beugen.|Oben die Hüfte ein Stück anheben.|
    jumpsquat|Mit gestreckten Beinen landen. Fang dich weich in der Hocke ab.|Nur auf die Zehenspitzen hochdrücken.|Knie im Sprung anziehen.|
    sidelunge|Die Ferse hebt ab. Schieb die Hüfte weiter nach hinten.|Kleinerer Schritt, weniger tief.|Eine Hantel vor der Brust halten.|
    skater|Das Standknie kippt nach innen. Lande erst sicher, dann spring weiter.|Seitlich gehen statt springen.|Weiter springen und mit der Hand den Boden berühren.|
    hundred|Der Nacken zieht. Schau zum Bauch oder leg den Kopf ab.|Füße aufstellen.|Beine tiefer halten, solange der Rücken liegen bleibt.|
    splitsquat|Der Oberkörper kippt nach vorn. Senk dich gerade nach unten.|An einer Stuhllehne festhalten.|Hinteren Fuß auf einer Bank ablegen.|
    sitstand|Schwung holen mit den Armen. Neig dich vor und drück dich mit den Beinen hoch.|Höherer Stuhl oder Hände auf die Lehne.|Nur auf einem Bein aufstehen.|
    wallpush|Der Po steht nach hinten. Halt den Körper wie ein Brett.|Näher an die Wand stellen.|An einer Tischkante statt an der Wand.|
    hollow|Der Rücken hebt ab. Beine höher nehmen, bis er wieder fest liegt.|Knie zur Brust ziehen.|Leicht vor und zurück schaukeln.|
    bearcrawl|Der Po geht zu hoch. Knie bleiben eine Handbreit über dem Boden.|Nur auf der Stelle Hände und Füße heben.|Rückwärts gehen.|
    shadowbox|Die Hände sinken nach dem Schlag. Bring jede Faust sofort zurück ans Kinn.|Langsam schlagen und nur die Technik üben.|Kombinationen schlagen und dabei die Füße bewegen.|Boxstellung: ein Fuß vorn, Knie locker, Fäuste am Kinn~Mit der vorderen Hand gerade schlagen, die hintere schützt~Mit der hinteren Hand schlagen, Hüfte und Ferse drehen mit~Zwischen den Schlägen kleine Schritte machen und ausatmen
    wallhand|Hohlkreuz. Spann Bauch und Po an, die Rippen bleiben unten.|Mit dem Bauch zur Wand nur halb hochlaufen.|Füße einzeln kurz von der Wand lösen.|
    closepush|Die Ellbogen gehen nach außen. Führ sie dicht an den Rippen.|Auf den Knien.|Hände zum Dreieck zusammenstellen.|
    highplank|Die Schultern sacken ein. Drück den Boden aktiv weg.|Hände auf eine Bank.|Eine Hand oder ein Bein heben.|
    shouldertap|Die Hüfte wackelt. Stell die Füße breiter und werde langsamer.|Auf den Knien.|Füße eng zusammen.|
    plankupdown|Die Hüfte schaukelt mit. Spann den Po fest an.|Auf den Knien.|Oben einen Liegestütz anhängen.|
    plankleg|Das Bein geht zu hoch, der Rücken wird hohl. Eine Handbreit reicht.|Nur die Ferse nach hinten schieben.|Oben drei Sekunden halten.|
    reverseplank|Die Hüfte sinkt. Drück die Fersen in den Boden.|Knie beugen, Füße aufstellen.|Abwechselnd ein Bein heben.|
    sideplankdip|Der Körper kippt nach vorn. Schulter und Hüfte bleiben übereinander.|Unteres Knie ablegen.|Oberes Bein angehoben lassen.|
    lsit|Eingesunkene Schultern. Drück dich lang aus den Armen heraus.|Ein Fuß bleibt am Boden.|Auf zwei festen Griffen oder Büchern.|
    wallangel|Der untere Rücken löst sich. Stell die Füße weiter vor und spann den Bauch an.|Arme tiefer lassen.|Handrücken und Ellbogen bleiben die ganze Zeit an der Wand.|
    singlebridge|Das Becken kippt zur freien Seite. Halt beide Hüftknochen gleich hoch.|Freies Bein gebeugt lassen.|Schulterblätter auf eine Bank legen.|
    bridgemarch|Das Becken sinkt bei jedem Schritt. Heb den Fuß nur kurz.|Nur die Fersen anheben.|Bein nach dem Anheben strecken.|
    donkeykick|Schwung aus dem Rücken. Heb nur so weit, wie der Rücken ruhig bleibt.|Auf den Unterarmen abstützen.|Oben zwei Sekunden halten oder ein Band nutzen.|
    legabduct|Der Oberkörper lehnt sich weg. Heb lieber weniger hoch.|An der Wand festhalten.|Band um die Knöchel.|
    legkickback|Hohlkreuz. Der Bauch bleibt fest, das Bein geht nur leicht nach hinten.|Knie leicht beugen.|Band um die Knöchel oder oben halten.|
    sidelyingleg|Die Hüfte rollt nach hinten. Zehen zeigen nach vorn, nicht zur Decke.|Unteres Bein beugen.|Oben kleine Kreise ziehen.|
    reverselunge|Der Schritt ist zu kurz. Beide Knie sollen einen rechten Winkel bilden.|An einer Stuhllehne festhalten.|Beim Hochkommen das Knie nach vorn anziehen.|
    curtsy|Die Hüfte dreht sich mit. Sie zeigt die ganze Zeit nach vorn.|Weniger tief gehen.|Beim Hochkommen das Bein zur Seite heben.|
    sumosquat|Die Knie fallen nach innen. Drück sie Richtung kleine Zehen.|Weniger tief.|Unten kleine Wippbewegungen.|
    pistol|Die Ferse hebt ab. Leg ein flaches Buch darunter.|Auf einen Stuhl setzen und auf einem Bein aufstehen.|Unten zwei Sekunden halten.|
    squathold|Der Rücken wird rund. Brust heben, Gewicht auf den ganzen Fuß.|Höher bleiben.|Fersen anheben.|
    goodmorning|Der Rücken wird rund. Geh nur so tief, wie er gerade bleibt.|Hände an die Hüfte.|Langhantel oder Band auf die Schultern.|
    singlerdl|Die Hüfte öffnet sich zur Seite. Beide Hüftknochen zeigen zum Boden.|Mit den Fingern an einer Wand abstützen.|Hanteln in die Hände nehmen.|
    singlecalf|Der Fuß kippt nach außen. Drück über den großen Zeh hoch.|Der andere Fuß hilft leicht mit.|Auf einer Stufe die Ferse tiefer senken.|
    tibraise|Der Po löst sich von der Wand. Nur die Füße arbeiten.|Füße näher an die Wand.|Füße weiter weg oder nur ein Fuß.|
    nordic|In der Hüfte abknicken. Von den Knien bis zum Kopf bleibt alles gerade.|Ein Band vor der Brust oder nur ein kurzes Stück senken.|Weiter senken, bevor du dich abfängst.|
    reversenordic|Die Hüfte knickt ein. Po anspannen und gerade bleiben.|Nur ein kleines Stück lehnen.|Weiter nach hinten lehnen.|
    lungejump|Zu hohes Tempo, das Knie wackelt. Lande erst stabil.|Beine im Schritt statt im Sprung wechseln.|Höher springen.|
    tuckjump|Laute Landung. Fang den Sprung mit Knien und Hüfte ab.|Kleiner Sprung ohne Anziehen.|Mehrere Sprünge ohne Pause.|
    broadjump|Nach vorn stolpern. Spring nur so weit, dass du sicher stehst.|Kurze Sprünge.|Zwei Sprünge hintereinander.|
    buttkick|Hohlkreuz. Der Bauch bleibt fest, das Knie zeigt nach unten.|Im Gehen die Fersen heben.|Tempo steigern.|
    march|Der Oberkörper schwankt. Mach dich groß und setz leise auf.|Knie weniger hoch.|Arme über dem Kopf halten.|
    stepjack|Die Arme hängen nur mit. Führ sie ganz nach oben.|Arme nur bis Schulterhöhe.|Tempo steigern oder springen.|
    sealjack|Die Schultern ziehen hoch. Arme weit, Schultern tief.|Mit Schritten statt Sprung.|Schneller springen.|
    inchworm|Die Hüfte hängt im Stütz durch. Bauch fest, bevor du zurückläufst.|Knie beugen.|Vorn einen Liegestütz machen.|
    crabhold|Die Hüfte bleibt zu tief. Drück dich über die Fersen hoch.|Kürzer halten.|Ein Bein strecken.|
    crabwalk|Der Po schleift am Boden. Heb die Hüfte an.|Auf der Stelle Hände und Füße im Wechsel heben.|Schneller oder weiter gehen.|
    bearhold|Der Rücken wird rund. Schieb den Boden weg und schau nach unten.|Knie zwischendurch absetzen.|Eine Hand kurz anheben.|
    sprawl|Die Hüfte bleibt oben. Schieb sie tief Richtung Boden.|Füße einzeln zurücksetzen.|Direkt danach drei schnelle Schläge.|
    situp|Am Kopf reißen. Die Hände liegen nur leicht an.|Arme nach vorn strecken.|Drei Sekunden lang zurückrollen.|
    bicycle|Zu schnell gedreht. Dreh den Brustkorb, nicht nur den Ellbogen.|Füße zwischendurch aufstellen.|Beine tiefer strecken.|
    reversecrunch|Schwung aus den Beinen. Roll das Becken langsam ein.|Hände unter den Po.|Langsam in vier Sekunden senken.|
    flutter|Hohlkreuz. Heb die Beine höher.|Knie leicht beugen.|Kopf und Schultern anheben.|
    vup|Mit Schwung klappen. Heb Arme und Beine gleich schnell.|Knie anziehen.|Oben eine Sekunde halten.|
    toetouch|Die Beine kippen weg. Sie bleiben senkrecht.|Knie leicht beugen.|Eine leichte Hantel halten.|
    boat|Der Rücken wird rund. Brust heben, lieber die Knie beugen.|Hände an die Oberschenkel.|Beine strecken und tiefer lehnen.|
    twist|Nur die Arme bewegen sich. Dreh den ganzen Brustkorb.|Füße auf dem Boden lassen.|Füße anheben oder ein Gewicht halten.|
    swimmer|Der Kopf liegt im Nacken. Schau zum Boden.|Nur die Arme oder nur die Beine bewegen.|Größere, schnellere Schläge.|
    proney|Schultern zu den Ohren. Zieh sie Richtung Po.|Arme angewinkelt heben.|Kleine Wasserflaschen halten.|
    backlift|Hochreißen aus dem Nacken. Heb nur die Brust ein paar Zentimeter.|Hände neben den Körper.|Arme nach vorn strecken.|
    jumprope|Zu hoch springen. Zwei Zentimeter reichen, das Seil kommt aus dem Handgelenk.|Ohne Seil springen.|Auf einem Bein oder doppelter Seilschwung.|
    uppercut|Der Arm holt weit aus. Die Kraft kommt aus Knien und Hüfte.|Langsam und ohne Kniebeuge.|Mit Schlagabfolge links, rechts, links.|
    frontkick|Der Rücken fällt nach hinten. Bauch fest, Standbein leicht gebeugt.|Nur bis Kniehöhe treten.|Erst Knie halten, dann zweimal treten.|
    kneestrike|Das Standbein ist durchgestreckt. Bleib federnd auf dem Vorderfuß.|Knie nur bis Hüfthöhe.|Schneller, ohne den Fuß lange abzusetzen.|
    boxstance|Die Füße stehen auf einer Linie. Stell sie schulterbreit versetzt.|Kürzer halten und lockern.|In der Stellung kleine Schritte machen.|
    jab|Die Schulter bleibt unten. Dreh sie zum Kinn, das schützt dich.|Langsam vor dem Spiegel üben.|Doppelt schlagen: zwei schnelle Jabs.|
    cross|Nur der Arm schlägt. Die hintere Ferse dreht nach außen, die Hüfte nach vorn.|Erst nur die Drehung ohne Schlag üben.|Direkt mit einem Jab davor.|
    hook|Der Ellbogen sinkt. Arm im rechten Winkel, Ellbogen auf Fausthöhe.|Langsam drehen, ohne Kraft.|Haken zum Körper und zum Kopf im Wechsel.|
    bodyshot|Mit rundem Rücken nach unten schlagen. Geh in die Knie.|Weniger tief gehen.|Gleich danach ein Haken nach oben.|
    combo12|Die erste Hand bleibt vorn hängen. Sie kommt zurück, während die zweite schlägt.|Schlag für Schlag mit Pause.|Nach jeder Kombination einen Schritt zur Seite.|
    combo123|Der Stand wird zu eng. Die Füße bleiben breit und die Knie locker.|Erst nur Jab und Cross.|Tempo steigern und danach abducken.|
    comboupper|Zu weit vorbeugen. Bleib über deinen Füßen.|Ohne Kniebeuge.|Zwei Runden ohne Pause aneinanderhängen.|
    comboduck|Beim Ducken zum Boden schauen. Der Blick bleibt vorn.|Nur leicht in die Knie.|Nach dem Ducken sofort zurückschlagen.|
    combokick|Beim Kick fallen die Hände. Sie bleiben am Kinn.|Kick nur bis Kniehöhe.|Nach dem Kick gleich zwei Schläge.|
    fastpunch|Die Luft anhalten. Atme kurz und schnell aus.|Halbes Tempo.|Dabei die Knie im Wechsel heben.|
    duck|In der Hüfte einknicken. Geh in die Knie, Rücken bleibt lang.|Weniger tief.|Aus der Hocke mit zwei Schlägen hochkommen.|
    slip|Zu weit ausweichen. Eine Kopfbreite genügt.|Langsam ohne Kniebeuge.|Nach jeder Seite einen Schlag anschließen.|
    rollunder|Nur den Kopf senken. Die Beine tragen dich nach unten.|Flacheres U.|Zwei Rollen hintereinander, dann Haken.|
    shuffle|Die Füße kreuzen sich. Der vordere geht zuerst, der hintere folgt.|Langsam und mit kleinen Schritten.|Richtung auf Zuruf wechseln.|
    roundhouse|Das Standbein bleibt starr. Dreh den Fuß mit, das schont das Knie.|Nur bis Kniehöhe.|Zwei Kicks, ohne abzusetzen.|
    lowkick|Mit den Zehen treffen. Getroffen wird mit dem Schienbein.|Langsam ausführen.|Nach zwei Schlägen treten.|
    sidekick|Mit rundem Rücken treten. Hüfte eindrehen, Ferse voran.|An einer Stuhllehne festhalten.|Bein zwei Sekunden ausgestreckt halten.|
    backkick|Den Blick verlieren. Schau über die Schulter zum Ziel.|An der Wand abstützen.|Aus der Drehung treten.|
    elbowstrike|Die Schulter zieht hoch. Dreh aus der Hüfte.|Langsam üben.|Links und rechts ohne Pause.|
    chintuck|Der Kopf nickt. Schieb ihn gerade zurück wie eine Schublade.|Mit dem Hinterkopf an der Wand.|Mit zwei Fingern leicht gegen das Kinn drücken.|
    shoulderroll|Zu klein und zu schnell. Zeichne große, ruhige Kreise.|Nur nach hinten.|Arme dabei seitlich ausstrecken.|
    armcircle|Hohlkreuz. Rippen bleiben unten.|Kleinere Kreise.|Kleine Wasserflaschen halten.|
    armcross|Die Schulter wandert zum Ohr. Zieh sie bewusst nach unten.|Weniger stark ziehen.|Kopf zur anderen Seite drehen.|
    tristretch|Das Kinn drückt auf die Brust. Halt den Kopf aufrecht.|Hand nur auf die Schulter legen.|Oberkörper leicht zur Seite neigen.|
    chestwall|Die Schulter schiebt nach vorn. Halt sie tief und dreh nur den Körper.|Hand tiefer an die Wand.|Hand etwas höher und weiter drehen.|
    wallshoulder|Im Rücken durchhängen. Bauch leicht anspannen.|Hände höher an die Wand.|Brust tiefer schieben.|
    puppy|Der Po rutscht zu den Fersen. Hüfte bleibt über den Knien.|Stirn auf ein Kissen.|Ellbogen anheben.|
    wristrock|Zu viel Gewicht auf einmal. Fang klein an.|Im Stehen an einer Tischkante.|Finger zu den Knien drehen.|
    updog|Schultern an den Ohren. Drück dich lang.|Hüfte liegen lassen, das ist die Kobra.|Blick sanft nach oben.|
    sphinx|Einsinken zwischen den Schultern. Drück die Unterarme in den Boden.|Ellbogen weiter nach vorn.|In die Kobra wechseln.|
    rockback|Der Rücken wird rund. Schieb nur so weit, wie er gerade bleibt.|Kleiner Weg.|Knie breiter stellen.|
    childpose|Der Po schwebt weit oben. Leg ein Kissen auf die Fersen.|Knie breiter, Stirn auf die Fäuste.|Hände zu einer Seite wandern lassen.|
    downdog|Runder Rücken durch gestreckte Knie. Beug sie lieber.|Hände auf einen Stuhl.|Ein Bein nach hinten oben strecken.|
    cobra|Hochdrücken nur mit den Armen. Heb zuerst die Brust aus dem Rücken.|Auf den Unterarmen bleiben.|Hände kurz vom Boden lösen.|
    hipflexor|Hohlkreuz statt Dehnung. Spann den Po der hinteren Seite an.|Kissen unter das Knie, Hände auf das vordere Bein.|Arm der hinteren Seite nach oben strecken.|
    forwardfold|Mit den Händen zum Boden reißen. Lass das Gewicht ziehen.|Knie beugen, Unterarme auf die Oberschenkel.|Hände hinter die Waden legen.|
    quadstretch|Das Knie wandert nach außen. Halt es neben dem Standbein.|Ein Handtuch um den Fuß legen.|Becken nach vorn kippen und Po anspannen.|
    calfstretch|Der hintere Fuß dreht nach außen. Zehen zeigen zur Wand.|Kürzerer Schritt.|Vorderes Knie weiter beugen.|
    cheststretch|Hohlkreuz. Bauch fest, nur die Brust öffnet sich.|Arme tiefer.|Hände hinter dem Rücken verschränken und anheben.|
    pelvictilt|Mit den Beinen drücken. Nur das Becken bewegt sich.|Kleinere Bewegung.|Beim Ausatmen in die Brücke rollen.|
    frontsplit|Die Hüfte dreht auf. Beide Hüftknochen zeigen nach vorn.|Hinteres Knie auf ein Kissen, Hände auf Blöcke.|Oberkörper aufrichten.|
    straddle|Runder Rücken. Kipp das Becken nach vorn.|Auf ein Kissen setzen, Knie leicht beugen.|Unterarme ablegen.|
    legswall|Der Po ist zu weit weg. Rutsch näher heran.|Knie leicht beugen.|Beine zur Grätsche öffnen.|
    sidebend|Der Körper dreht nach vorn. Stell dir vor, du stehst zwischen zwei Wänden.|Hand an die Hüfte statt nach oben.|Beide Arme nach oben.|
    butterfly|Auf die Knie drücken. Lass sie von selbst sinken.|Auf einem Kissen sitzen, Füße weiter weg.|Fersen näher an den Körper.|
    kneeschest|Der Kopf drückt nach hinten. Leg ein Kissen darunter.|Nur ein Knie heranziehen.|Stirn zu den Knien heben.|
    deepsquat|Die Fersen heben ab. Leg ein Buch darunter.|An einem Türrahmen festhalten.|Mit den Ellbogen die Knie sanft nach außen drücken.|
    warrior|Das vordere Knie kippt nach innen. Es zeigt über den zweiten Zeh.|Weniger tief.|Länger halten und tiefer sinken.|
    onelegstand|Der Fuß verkrampft. Verteil das Gewicht auf Ferse und beide Ballen.|Finger an die Wand.|Augen schließen.|
    standscale|Die Hüfte dreht auf. Zehen des freien Beins zeigen zum Boden.|Hände an eine Stuhllehne.|Arme und Bein ganz waagerecht.|
    tree|Den Fuß ans Knie drücken. Leg ihn darunter oder darüber.|Zehen am Boden, Ferse am Knöchel.|Augen schließen.|
    rolldown|Mit Schwung nach unten. Roll Wirbel für Wirbel.|Knie beugen, nur halb rollen.|Unten drei Atemzüge hängen lassen.|
    seatedtwist|Am Knie zerren. Dreh aus dem Brustkorb.|Auf einem Kissen sitzen.|Blick über die hintere Schulter.|
    seatedside|Der Po hebt ab. Beide Sitzknochen bleiben unten.|Unterarm auf ein Kissen stützen.|Blick unter dem Arm nach oben.|
    camel|Den Kopf in den Nacken werfen. Heb zuerst die Brust.|Hände an den unteren Rücken.|Hände auf die Fersen.|
    bow|Mit den Armen ziehen. Die Füße drücken nach hinten in die Hände.|Nur ein Bein greifen.|Leicht vor und zurück schaukeln.|
    locust|Der Nacken knickt ab. Blick bleibt am Boden.|Nur den Oberkörper heben.|Arme nach hinten strecken und länger halten.|
    plow|Den Kopf drehen. Schau gerade nach oben, sonst leidet der Nacken.|Füße auf einen Stuhl legen.|Zehen weiter vom Kopf weg schieben.|
    shoulderstand|Gewicht auf dem Nacken. Es liegt auf Schultern und Oberarmen.|Beine nur an die Wand legen.|Hände näher an die Schulterblätter.|
    wheel|Die Ellbogen fallen nach außen. Halt sie schulterbreit.|In der Schulterbrücke bleiben.|Ein Bein heben.|
    halfsplit|Runder Rücken. Beug dich aus der Hüfte mit langem Rücken.|Vorderes Knie beugen, Hände auf Bücher.|Zehen zu dir ziehen.|
    crescent|Hohlkreuz. Zieh den Bauch ein und spann den Po an.|Hände auf das vordere Knie.|Hände verschränken und leicht nach hinten lehnen.|
    lizard|Das vordere Knie fällt weg. Halt es nah an der Schulter.|Hinteres Knie ablegen, Hände auf Bücher.|Unterarme ablegen.|
    pigeon|Die Hüfte kippt zur Seite. Schieb ein Kissen darunter.|Die Übung im Liegen: Figur Vier.|Oberkörper nach vorn ablegen.|
    figurefour|Kopf und Schultern heben ab. Zieh das Bein zu dir, nicht dich zum Bein.|Unterer Fuß bleibt auf dem Boden.|Knie sanft von dir wegdrücken.|
    seatedfold|Mit rundem Rücken zu den Zehen reißen. Bauch Richtung Oberschenkel.|Knie beugen, Handtuch um die Füße.|Bei jedem Ausatmen etwas tiefer.|
    hamlying|Das andere Bein hebt ab. Halt es lang am Boden.|Handtuch um den Fuß, Knie leicht gebeugt.|Bein strecken und Zehen anziehen.|
    hamchair|Den Rücken rund machen. Beug dich mit langer Brust nach vorn.|Niedrigere Stufe.|Zehen zu dir ziehen.|
    cossack|Die Ferse hebt ab. Geh nur so tief, wie sie unten bleibt.|Hände auf einen Stuhl.|Hände vor der Brust, tiefer sinken.|
    couch|Hohlkreuz. Po anspannen, Rippen unten.|Knie weiter weg von der Wand.|Oberkörper ganz aufrichten.|
    pronequad|Die Hüfte hebt ab. Drück sie sanft in den Boden.|Handtuch um den Fuß.|Kissen unter das Knie legen.|
    anklerock|Die Ferse löst sich. Sie bleibt fest am Boden.|Kleinerer Weg.|Knie weiter über die Zehen schieben.|
    calfbent|Das Knie bleibt gestreckt. Beug es, dann spürst du die tiefe Wade.|Näher an die Wand.|Mehr Gewicht nach hinten.|
    toesit|Zu lange beim ersten Mal. Zehn Sekunden reichen zum Start.|Hände vorn aufstützen.|Aufrecht sitzen und länger halten.|
    happybaby|Der Po rollt hoch. Drück den unteren Rücken in die Matte.|An den Oberschenkeln greifen.|Knie weiter zu den Achseln ziehen.|
    legswing|Der Oberkörper schwingt mit. Halt ihn ruhig.|Kleinere Schwünge.|Ohne Festhalten.|
    sideswing|Die Hüfte dreht mit. Sie zeigt nach vorn.|Kleinere Schwünge.|Ohne Festhalten.|
    hipcircle|Nur der Bauch bewegt sich. Kreis mit dem ganzen Becken.|Kleinere Kreise.|Größere Kreise, Knie leicht gebeugt.|
    morningstretch|Luft anhalten. Beim Strecken einatmen, beim Lösen aus.|Im Sitzen.|Auf die Zehenspitzen gehen.|
    chairpose|Die Knie schieben weit vor. Setz dich nach hinten.|Weniger tief.|Fersen kurz anheben.|
    warriorone|Die Hüfte dreht auf. Beide Hüftknochen nach vorn.|Kürzerer Schritt, Hände an die Hüfte.|Tiefer sinken, Blick zu den Händen.|
    triangle|Auf dem Bein abstützen und einsinken. Beide Seiten bleiben lang.|Hand auf das Schienbein oder einen Stuhl.|Blick zur oberen Hand.|
    sideangle|Das Gewicht hängt auf dem Arm. Drück dich leicht weg.|Unterarm auf den Oberschenkel.|Hand auf den Boden hinter den Fuß.|
    dolphin|Der Rücken wird rund. Knie beugen, Po hoch.|Knie gebeugt lassen.|Ein Bein heben.|
    dancer|Am Fuß zerren. Der Fuß drückt in die Hand, dann öffnet sich die Brust.|An der Wand festhalten.|Bein höher heben.|
    tandem|Auf die Füße starren. Schau zu einem festen Punkt.|Füße nur halb versetzt.|Augen schließen oder Kopf langsam drehen.|
    tandemwalk|Zu schnell. Setz jeden Schritt bewusst.|Neben einer Wand gehen.|Rückwärts gehen.|
    heelwalk|Der Po schiebt nach hinten. Bleib aufrecht.|An der Wand entlang.|Längere Strecke.|
    toewalk|Die Fersen sinken. Bleib hoch auf den Ballen.|An der Wand entlang.|Arme über den Kopf.|
    seatmarch|Zurücklehnen. Sitz vorn auf dem Stuhl, Rücken frei.|Fuß nur kurz heben.|Oben zwei Sekunden halten.|
    seatkick|Mit Schwung strecken. Streck langsam und halt kurz.|Halb strecken.|Oben drei Sekunden halten.|
    seatcat|Nur der Kopf nickt. Roll auch das Becken mit.|Kleiner bewegen.|Arme beim Öffnen weit nach hinten.|
    seatfold|Schnell aufrichten, dann wird dir schwindlig. Komm langsam hoch.|Unterarme auf die Knie.|Hände flach auf den Boden.|
    stufe|Der untere Rücken bleibt hohl. Rück den Stuhl näher.|Kissen unter den Kopf.|Länger liegen, bis zu zehn Minuten.|
    bellybreath|Die Brust hebt sich zuerst. Schieb die Hand auf dem Bauch nach oben.|Kürzere Atemzüge.|Ausatmen doppelt so lang wie einatmen.|
    savasana|Mit den Gedanken weiterarbeiten. Zähl die Atemzüge.|Kissen unter die Knie.|Jeden Körperteil nacheinander entspannen.|
    heelslide|Der Rücken wird hohl. Halt den Bauch leicht fest.|Kürzerer Weg.|Ferse knapp über dem Boden führen.|
    neckside|Am Kopf ziehen. Die Hand liegt nur mit ihrem Gewicht auf.|Ohne Hand neigen.|Andere Hand unter den Oberschenkel klemmen.|
    wriststretch|Der Ellbogen ist gebeugt. Streck ihn sanft.|Weniger ziehen.|Danach den Handrücken nach vorn dehnen.|
    latstretch|Die Hüfte dreht mit. Bleib in einer Ebene.|Arme tiefer.|Handgelenk greifen und länger ziehen.|
    adductor|Die Knie fallen nach vorn. Halt sie über den Füßen.|Weniger tief.|Mit den Ellbogen sanft nach außen drücken.|
    lyingtwist|Die Schulter hebt ab. Lass lieber das Knie höher.|Kissen unter das Knie.|Blick zur anderen Seite.|
    itband|Nach vorn kippen. Neig dich genau zur Seite.|An der Wand abstützen.|Hüfte weiter hinausschieben.|
    seattwist|An der Lehne reißen. Dreh dich mit dem Ausatmen.|Weniger weit drehen.|Blick über die Schulter.|
    seatpigeon|Runder Rücken. Beug dich mit langer Brust vor.|Aufrecht sitzen bleiben.|Unterarm sanft auf das Knie legen.|
    handsup|Hohlkreuz. Zieh die Rippen nach unten.|Hände nicht verschränken.|Leicht zu beiden Seiten neigen.|
    db_curl|Schwung aus dem Rücken. Nimm weniger Gewicht.|Abwechselnd links und rechts.|Drei Sekunden lang ablassen.|Aufrecht stehen, Hanteln neben dem Körper~Ellbogen am Körper lassen~Hanteln beugen, Handflächen drehen nach oben~Oben kurz anspannen, langsam ablassen
    db_press|Hohlkreuz beim Drücken. Bauch und Po anspannen.|Im Sitzen mit Lehne.|Ein Arm nach dem anderen.|Hanteln auf Schulterhöhe, Ellbogen leicht vor dem Körper~Bauch und Po anspannen~Senkrecht nach oben drücken, Arme fast gestreckt~In zwei Sekunden zurück auf Schulterhöhe
    db_row|Der Oberkörper dreht mit. Zieh nur mit dem Rücken.|Leichteres Gewicht, oben halten.|Oben zwei Sekunden anspannen.|Eine Hand und ein Knie auf die Bank, Rücken flach~Hantel mit langem Arm hängen lassen~Ellbogen eng am Körper zur Hüfte ziehen~Schulterblatt nach hinten, langsam ablassen
    db_goblet|Die Fersen heben ab. Setz dich nach hinten und unten.|Auf einen Stuhl setzen.|Unten drei Sekunden halten.|Hantel senkrecht vor die Brust, Ellbogen nah am Körper~Füße schulterbreit, Zehen leicht nach außen~Tief in die Hocke, Ellbogen zwischen die Knie~Über den ganzen Fuß hochdrücken
    db_floor|Die Arme fallen auf den Boden. Leg sie sanft ab.|Ein Arm nach dem anderen.|Unten eine Sekunde ruhig halten.|
    db_bench|Die Ellbogen stehen im rechten Winkel ab. Führ sie schräg nach unten.|Auf dem Boden drücken.|Unten langsam dehnen und kurz halten.|
    db_hammer|Die Ellbogen wandern nach vorn. Halt sie am Körper.|Abwechselnd.|Langsam ablassen, drei Sekunden.|
    db_incline|Die Lehne ist zu steil, dann arbeiten nur die Schultern.|Flacher stellen.|Oben die Brust bewusst zusammendrücken.|
    db_shrug|Mit den Schultern kreisen. Zieh nur gerade hoch.|Weniger Gewicht.|Oben drei Sekunden halten.|
    db_calf|Nur halber Weg. Ganz hoch und ganz runter.|Ohne Hanteln.|Auf einer Stufe.|
    db_split|Der vordere Fuß steht zu nah. Mach einen größeren Schritt.|Ohne Hanteln, festhalten.|Unten zwei Sekunden halten.|
    db_thruster|Pause zwischen Kniebeuge und Drücken. Nutz den Schwung der Beine.|Leichtere Hanteln.|Mehr Wiederholungen ohne Absetzen.|
    db_carry|Schultern hängen nach vorn. Brust heben, Schultern zurück.|Kürzere Strecke.|Schwerer oder nur auf einer Seite tragen.|
    db_lateral|Schultern ziehen zu den Ohren. Heb nur bis Schulterhöhe.|Ellbogen stärker beugen.|Oben zwei Sekunden halten.|
    db_rdl|Runder Rücken. Die Hanteln bleiben nah an den Beinen.|Nur bis zum Knie.|Drei Sekunden lang senken.|
    db_lunge|Das Knie knallt auf den Boden. Senk dich kontrolliert.|Ohne Hanteln.|Im Gehen, Schritt für Schritt.|
    db_tri|Die Ellbogen klappen auf. Halt sie nah am Kopf.|Im Sitzen.|Mit einem Arm.|
    bb_squat|Runder Rücken unten. Geh nur so tief, wie er gerade bleibt.|Nur mit leerer Stange.|Unten eine Sekunde warten.|Stange auf den oberen Rücken, Hände fest greifen~Tief einatmen, Bauch anspannen~Hüfte nach hinten und unten, Knie über die Zehen~Über den ganzen Fuß hochdrücken, oben ausatmen
    bb_dead|Runder Rücken. Brust heben, Schultern über die Stange.|Stange erhöht ablegen.|Langsam absenken.|Stange über der Fußmitte, Füße hüftbreit~Greifen, Schienbeine an die Stange, Brust heben~Bauch anspannen und den Boden wegdrücken~Stange nah am Bein führen, oben Hüfte strecken
    bb_bench|Die Stange prallt von der Brust. Berühr sie nur leicht.|Mit Kurzhanteln oder leerer Stange.|Auf der Brust eine Sekunde warten.|Augen unter der Stange, Füße fest am Boden~Schulterblätter zusammen und nach unten~Stange zur unteren Brust senken, Ellbogen schräg~Nach oben drücken, Handgelenke gerade
    bb_curl|Schwung aus der Hüfte. Stell dich an eine Wand.|Weniger Gewicht.|Drei Sekunden ablassen.|
    bb_ohp|Hohlkreuz. Po fest, Rippen unten.|Kurzhanteln im Sitzen.|Oben zwei Sekunden halten.|
    bb_front|Die Ellbogen sinken. Halt sie hoch, dann liegt die Stange sicher.|Goblet-Kniebeuge.|Unten kurz warten.|
    bb_row|Der Oberkörper richtet sich auf. Bleib vorgebeugt.|Mit Kurzhanteln und Bank.|Oben eine Sekunde anspannen.|
    bb_hip|Hohlkreuz oben. Kinn zur Brust, Rippen unten.|Ohne Gewicht.|Oben drei Sekunden halten.|
    bench_dip|Die Schultern rollen nach vorn. Brust bleibt offen.|Knie stark beugen.|Füße auf eine zweite Bank.|Hände neben der Hüfte auf die Kante, Finger nach vorn~Po knapp vor die Bank schieben~Ellbogen gerade nach hinten beugen, höchstens rechter Winkel~Hochdrücken, ohne die Schultern hochzuziehen
    declinepush|Die Hüfte hängt durch. Bauch und Po fest.|Niedrigere Stufe.|Höher ablegen oder langsamer senken.|
    boxjump|Mit den Knien an die Brust, weil die Box zu hoch ist. Nimm eine niedrigere.|Hochsteigen statt springen.|Aus der Hocke ohne Schwung.|
    bench_step|Mit dem unteren Bein abstoßen. Das obere arbeitet.|Niedrigere Stufe.|Hanteln in die Hände.|Ganzen Fuß auf die Bank stellen~Oberkörper leicht nach vorn, Bauch fest~Über die Ferse hochdrücken, bis das Bein gestreckt ist~Langsam absteigen, dann die Seite wechseln
    kb_swing|Eine Kniebeuge mit Armheben. Die Kraft kommt aus der Hüfte, die Arme führen nur.|Erst Kreuzheben mit der Kugel üben.|Schwerere Kugel oder mit einem Arm.|Kugel einen Schritt vor dir, Rücken gerade~Kugel zwischen die Beine schwingen, Hüfte nach hinten~Hüfte schnell strecken, Po fest anspannen~Die Kugel schwingt von selbst bis Brusthöhe
    kb_goblet|Die Kugel zieht dich nach vorn. Halt sie nah an der Brust.|Auf einen Stuhl setzen.|Unten drei Sekunden halten.|Kugel am Griff vor die Brust nehmen~Füße schulterbreit, Zehen leicht nach außen~Tief hocken, Ellbogen zwischen die Knie~Über den ganzen Fuß hochdrücken
    tm_walk|An den Griffen festhalten. Nimm lieber weniger Steigung.|6 bis 8 Prozent Steigung.|15 Prozent oder eine Gewichtsweste.|Zwei Minuten eben eingehen~Steigung auf 10 bis 12 Prozent stellen~Mit 5 bis 6 km/h gehen, Arme schwingen mit~Zum Schluss zwei Minuten eben ausgehen
    tm_interval|Zu schnell starten. Die letzte Runde soll so schnell sein wie die erste.|30 Sekunden laufen, 90 gehen.|Laufteil auf 90 Sekunden verlängern.|Fünf Minuten locker einlaufen~Eine Minute zügig laufen~Eine Minute gehen, Puls sinken lassen~8 bis 10 Runden, dann auslaufen
    bike_steady|Der Sattel ist zu tief. Unten soll das Bein fast gestreckt sein.|15 Minuten mit wenig Widerstand.|Jede fünfte Minute mehr Widerstand.|Sattel auf Hüfthöhe einstellen~Mit 80 bis 90 Umdrehungen treten~Puls in Zone 2, du kannst dich unterhalten~20 bis 40 Minuten gleichmäßig
    bike_hiit|Ohne Aufwärmen losfahren. Fünf Minuten locker gehören dazu.|10 Sekunden schnell, 50 locker.|30 Sekunden schnell, 30 locker.|Fünf Minuten locker einfahren~20 Sekunden so schnell du kannst~40 Sekunden locker weitertreten~8 Runden, dann ausfahren
    row_steady|Mit den Armen anfangen. Die Beine drücken zuerst.|10 Minuten mit wenig Widerstand.|Alle zwei Minuten zehn kräftige Schläge.|Füße festschnallen, Knie gebeugt, Arme lang~Erst die Beine strecken, dann Oberkörper leicht zurück~Griff zum unteren Rippenbogen ziehen~In umgekehrter Reihenfolge zurück, 24 bis 28 Schläge pro Minute
    ct_steady|Auf die Griffe stützen. Steh aufrecht.|10 Minuten ohne Widerstand.|Zwei Minuten rückwärts treten.|Aufrecht stehen, ganzer Fuß auf der Platte~Arme aktiv ziehen und drücken~Knie bleiben leicht gebeugt~20 bis 40 Minuten in ruhigem Tempo
    lat_pull|Zurücklehnen und reißen. Zieh mit den Ellbogen nach unten.|Weniger Gewicht, enger Griff.|Unten zwei Sekunden halten.|Polster fest auf die Oberschenkel, Stange breit greifen~Brust heben, Schultern nach unten ziehen~Stange zur oberen Brust ziehen, Ellbogen nach unten~Langsam zurück, bis die Arme lang sind
    cable_row|Mit dem Oberkörper schaukeln. Er bleibt ruhig.|Weniger Gewicht.|Am Bauch zwei Sekunden halten.|Aufrecht sitzen, Knie leicht gebeugt~Arme lang, Schultern tief~Griff zum Bauch ziehen, Ellbogen am Körper~Schulterblätter zusammen, langsam zurück
    cable_fly|Die Ellbogen strecken und beugen sich. Halt den Winkel fest.|Weniger Gewicht.|Vorn zwei Sekunden zusammendrücken.|Einen Schritt vor die Türme stellen, Arme weit offen~Ellbogen leicht gebeugt lassen~Griffe im Bogen vor der Brust zusammenführen~Langsam öffnen, bis die Brust leicht zieht
    cable_push|Die Ellbogen wandern nach vorn. Klemm sie an den Körper.|Weniger Gewicht.|Unten das Seil auseinanderziehen.|Seil greifen, Ellbogen am Körper~Oberkörper leicht nach vorn, Bauch fest~Nach unten drücken, bis die Arme gestreckt sind~Langsam zurück bis Brusthöhe
    cable_curl|Zurücklehnen. Steh einen Schritt weiter weg und fest.|Weniger Gewicht.|Oben eine Sekunde anspannen.|
    cable_kick|Hohlkreuz. Bauch fest, kleiner Weg.|Ohne Gewicht mit Band.|Hinten zwei Sekunden halten.|
    cable_face|Zu schwer, dann ziehen die Arme. Nimm wenig Gewicht.|Mit einem Band.|Am Gesicht zwei Sekunden halten.|
    lp_press|Der Po rollt vom Polster. Geh weniger tief.|Weniger Gewicht.|Drei Sekunden lang senken.|Rücken und Po fest ins Polster~Füße schulterbreit auf die Mitte der Platte~Knie beugen, bis sie im rechten Winkel sind~Drücken, die Knie bleiben oben leicht gebeugt
    le_ext|Mit Schwung nach oben. Halt oben kurz an.|Weniger Gewicht.|Drei Sekunden lang ablassen.|Knie auf Höhe der Drehachse, Polster über den Füßen~An den Griffen festhalten, Rücken an die Lehne~Beine strecken, oben kurz halten~Langsam ablassen
    lc_curl|Die Hüfte hebt ab. Drück sie ins Polster.|Weniger Gewicht.|Drei Sekunden lang ablassen.|Knie knapp hinter der Bankkante, Polster über den Fersen~Hüfte fest auf die Bank drücken~Fersen zum Po ziehen~Langsam zurück, ohne abzulegen
    cp_press|Die Schultern rollen nach vorn. Schulterblätter bleiben hinten.|Weniger Gewicht.|Ein Arm nach dem anderen.|Sitz so einstellen, dass die Griffe auf Brusthöhe sind~Schulterblätter nach hinten, Brust heben~Nach vorn drücken, Arme fast gestreckt~Langsam zurück, bis die Brust leicht zieht
    sp_press|Hohlkreuz. Rücken bleibt an der Lehne.|Weniger Gewicht.|Drei Sekunden lang senken.|Sitz einstellen, Griffe auf Schulterhöhe~Rücken und Kopf an die Lehne~Nach oben drücken, Schultern bleiben tief~Langsam ablassen
    sm_squat|Die Füße stehen unter der Stange. Stell sie etwas weiter vor.|Nur die leere Stange.|Unten zwei Sekunden halten.|Stange auf den oberen Rücken, Füße leicht vor den Körper~Stange entriegeln, Bauch anspannen~Senken, bis die Oberschenkel waagerecht sind~Hochdrücken und am Ende wieder verriegeln
    pu_pull|Mit den Beinen strampeln. Bauch fest, Beine ruhig.|Mit Gummiband oder nur langsam ablassen.|Oben zwei Sekunden halten.|Stange etwas breiter als die Schultern greifen~Schultern erst nach unten ziehen~Brust zur Stange ziehen, Ellbogen nach unten~Ganz ablassen, bis die Arme lang sind
    pu_hang|Pendeln. Halt zwischen den Wiederholungen kurz an.|Nur ein Knie heben.|Beine gestreckt heben.|Schulterbreit hängen, Schultern tief~Bauch anspannen, Becken einrollen~Knie zur Brust ziehen~Langsam ablassen, ohne zu schwingen
    dip_dip|Zu tief, die Schulter zieht. Rechter Winkel genügt.|Bank-Dips mit gebeugten Knien.|Unten eine Sekunde halten.|Arme gestreckt stützen, Schultern tief~Oberkörper leicht nach vorn~Ellbogen beugen, höchstens bis zum rechten Winkel~Kraftvoll hochdrücken
    band_pull|Hohlkreuz. Rippen unten, nur die Arme bewegen sich.|Band weiter außen greifen.|Hinten zwei Sekunden halten.|Band schulterbreit auf Brusthöhe halten~Arme fast gestreckt~Band auseinanderziehen, bis es die Brust berührt~Schulterblätter zusammen, langsam zurück
    band_walk|Die Füße schleifen zusammen. Das Band bleibt immer gespannt.|Band über statt unter die Knie.|Tiefer gehen oder Band um die Knöchel.|Band über die Knie legen, Füße hüftbreit~Leicht in die Hocke gehen~Mit kleinen Schritten zur Seite, Knie nach außen~Gleich viele Schritte zurück
    band_row|Der Oberkörper lehnt zurück. Bleib aufrecht.|Knie beugen.|Hinten drei Sekunden halten.|
    mat_crunch|Am Nacken ziehen. Halt eine Faust breit Platz unter dem Kinn.|Hände auf die Oberschenkel schieben.|Oben zwei Sekunden halten.|Rückenlage, Füße aufgestellt, Hände an die Schläfen~Ausatmen und den Bauch anspannen~Kopf und Schulterblätter vom Boden rollen~Langsam ablegen, ohne die Spannung zu verlieren
    mat_superman|Der Kopf liegt im Nacken. Blick zum Boden.|Nur Arme oder nur Beine heben.|Fünf Sekunden halten.|Bauchlage, Arme nach vorn, Blick zum Boden~Po anspannen~Arme, Brust und Beine gleichzeitig leicht heben~Zwei Sekunden halten, langsam senken
    mb_twist|Nur die Arme bewegen den Ball. Dreh den Brustkorb.|Füße am Boden, ohne Ball.|Füße anheben.|Sitzen, Knie gebeugt, Oberkörper leicht zurück~Ball vor der Brust halten, Rücken lang~Oberkörper zur Seite drehen, Ball neben die Hüfte~Über die Mitte zur anderen Seite
    mb_slam|Mit rundem Rücken aufheben. Geh in die Knie.|Leichterer Ball.|Schneller hintereinander.|Hüftbreit stehen, Ball über den Kopf strecken~Bauch anspannen und auf die Zehen gehen~Ball mit ganzer Kraft auf den Boden werfen~In die Hocke, Ball aufnehmen, wieder strecken
    st_climb|Auf die Griffe stützen. Halt sie nur leicht.|Langsame Stufe, 8 Minuten.|Jede zweite Stufe nehmen.|Aufrecht stehen, Hände nur leicht an die Griffe~Ganzen Fuß aufsetzen~Über die Ferse hochdrücken~15 bis 20 Minuten gleichmäßig steigen
    ab_crunch|Mit den Armen ziehen. Der Bauch rollt dich ein.|Weniger Gewicht.|Unten zwei Sekunden halten.|Polster an die Brust, Füße fest~Ausatmen und den Bauch einrollen~Rippen Richtung Becken ziehen~Langsam zurück, ohne abzulegen
    hy_ext|Oben überstrecken. Stopp, wenn der Körper gerade ist.|Kleinerer Weg.|Gewicht vor der Brust halten.|Polster knapp unter der Hüfte, Füße fest~Arme vor der Brust kreuzen~Oberkörper mit geradem Rücken senken~Bis zur Geraden heben, Po anspannen
    db_front|Schwung aus dem Rücken. Heb nur bis Schulterhöhe.|Abwechselnd.|Oben zwei Sekunden halten.|
    db_rear|Mit Schwung reißen. Führ die Ellbogen weit nach außen.|Brust auf eine Schrägbank legen.|Oben zwei Sekunden halten.|
    db_pullover|Hohlkreuz. Rippen bleiben unten.|Weniger weit nach hinten.|Drei Sekunden lang senken.|
    db_kickback|Der Oberarm sinkt. Halt ihn neben dem Körper.|Mit einer Hand abstützen.|Hinten zwei Sekunden halten.|
    db_skull|Die Ellbogen klappen auf. Halt sie schulterbreit.|Auf dem Boden.|Drei Sekunden lang senken.|
    db_conc|Der Rücken hilft mit. Der Oberarm bleibt am Bein.|Weniger Gewicht.|Oben fest anspannen und halten.|
    db_inclcurl|Die Schultern rollen vor. Halt sie an der Lehne.|Lehne steiler stellen.|Drei Sekunden lang ablassen.|
    db_seatpress|Der Rücken löst sich von der Lehne. Bauch fest.|Weniger Gewicht.|Unten kurz stoppen.|
    db_squat|Die Hanteln ziehen nach vorn. Schultern zurück.|Auf einen Stuhl setzen.|Unten zwei Sekunden halten.|
    db_sumo|Die Knie fallen nach innen. Drück sie nach außen.|Ohne Gewicht.|Unten kleine Wippbewegungen.|
    db_dead|Runder Rücken. Brust heben, bevor du ziehst.|Hanteln erhöht ablegen.|Drei Sekunden lang senken.|
    db_singlerdl|Die Hüfte dreht auf. Sie zeigt zum Boden.|Zehen des freien Beins am Boden lassen.|Beide Hanteln auf der Seite des freien Beins.|
    db_stepup|Vom unteren Bein abstoßen. Das obere arbeitet.|Niedrigere Stufe.|Oben das Knie anziehen.|
    db_revlunge|Der Schritt ist zu kurz. Beide Knie im rechten Winkel.|Ohne Hanteln.|Vorderer Fuß auf eine kleine Stufe.|
    db_sidelunge|Die Ferse hebt ab. Hüfte weiter nach hinten.|Ohne Hantel.|Unten zwei Sekunden halten.|
    db_bentrow|Der Rücken wird rund. Brust raus, Bauch fest.|Brust auf eine Schrägbank legen.|Oben zwei Sekunden halten.|
    db_renegade|Die Hüfte dreht mit. Füße breiter stellen.|Auf den Knien.|Nach jedem Zug ein Liegestütz.|
    db_upright|Zu hoch gezogen. Ellbogen höchstens auf Schulterhöhe.|Breiter greifen, weniger Gewicht.|Oben kurz halten.|
    db_arnold|Hohlkreuz. Po und Bauch fest.|Im Sitzen.|Langsam drehen, vier Sekunden senken.|
    db_snatch|Mit dem Arm reißen. Die Hüfte bringt den Schwung.|Erst mit leichtem Gewicht.|Ohne Pause mehrere hintereinander.|
    db_clean|Die Hanteln schwingen weit weg. Führ sie nah am Körper.|Von den Knien statt vom Boden.|Danach über den Kopf drücken.|
    db_swing|Kniebeuge statt Hüftschwung. Schieb die Hüfte zurück.|Leichtere Hantel.|Mehr Tempo aus der Hüfte.|
    db_sidebend|In beide Hände ein Gewicht nehmen. Dann gleicht es sich aus.|Ohne Gewicht.|Langsam in vier Sekunden senken.|
    db_bridge|Hohlkreuz oben. Rippen unten, Po fest.|Ohne Gewicht.|Oben drei Sekunden halten.|
    db_wrist|Der ganze Arm bewegt sich. Nur das Handgelenk arbeitet.|Weniger Gewicht.|Danach mit dem Handrücken nach oben.|
    db_overcarry|Hohlkreuz. Rippen unten, kleine Schritte.|Nur ein Arm oben.|Längere Strecke.|
    db_chestrow|Die Brust hebt ab. Sie bleibt am Polster.|Weniger Gewicht.|Oben zwei Sekunden halten.|
    db_fly|Die Arme strecken sich ganz. Ellbogen leicht gebeugt lassen.|Weniger weit öffnen.|Unten eine Sekunde halten.|
    db_situp|Die Hantel reißt dich hoch. Halt sie fest an der Brust.|Ohne Gewicht.|Hantel über den Kopf strecken.|
    bb_sumo|Die Knie fallen nach innen. Drück sie nach außen.|Mit einer Kurzhantel.|Langsam absenken.|
    bb_rdl|Die Stange entfernt sich vom Bein. Führ sie dicht daran.|Nur bis zum Knie.|Drei Sekunden lang senken.|
    bb_morning|Zu schwer angefangen. Beginn mit der leeren Stange.|Ohne Gewicht mit Händen am Kopf.|Unten kurz halten.|
    bb_lunge|Auf einer Linie stehen und wackeln. Füße hüftbreit lassen.|Mit Kurzhanteln.|Im Gehen.|
    bb_incline|Die Lehne ist zu steil. 30 Grad genügen.|Mit Kurzhanteln.|Unten kurz stoppen.|
    bb_close|Zu eng gegriffen, die Handgelenke knicken. Schulterbreit reicht.|Leere Stange.|Drei Sekunden lang senken.|
    bb_floor|Die Ellbogen knallen auf den Boden. Leg sie sanft ab.|Mit Kurzhanteln.|Unten zwei Sekunden ruhig.|
    bb_skull|Die Ellbogen wandern. Oberarme bleiben senkrecht.|Mit Kurzhanteln.|Hinter den Kopf statt zur Stirn senken.|
    bb_shrug|Schultern kreisen. Nur gerade hoch.|Mit Kurzhanteln.|Oben drei Sekunden halten.|
    bb_upright|Zu eng und zu hoch. Greif schulterbreit.|Mit Kurzhanteln.|Oben kurz halten.|
    bb_clean|Mit den Armen ziehen. Zuerst strecken sich Beine und Hüfte.|Vom Knie aus starten.|Direkt eine Frontkniebeuge anhängen.|
    bb_pushpress|Zu tief in die Knie. Ein kurzer Schwung genügt.|Mit Kurzhanteln.|Langsam ablassen.|
    bb_thruster|Pause in der Mitte. Es ist eine Bewegung.|Mit leichten Kurzhanteln.|Mehr Wiederholungen am Stück.|
    bb_calf|Wippen. Oben kurz halten.|Ohne Gewicht.|Vorderfuß auf eine Scheibe stellen.|
    bb_ohsquat|Die Arme fallen nach vorn. Drück die Stange aktiv nach oben.|Mit einem Besenstiel.|Unten zwei Sekunden halten.|
    bb_landpress|Hohlkreuz. Leicht nach vorn lehnen.|Im Knien.|Mit einem Arm.|
    bb_tbar|Der Oberkörper federt. Halt ihn still.|Weniger Gewicht.|Oben zwei Sekunden halten.|
    kb_dead|Runder Rücken. Brust heben, Hüfte zurück.|Kugel auf eine Stufe stellen.|Zwei Kugeln.|
    kb_clean|Die Kugel schlägt auf den Unterarm. Führ die Hand um sie herum.|Leichtere Kugel.|Direkt drücken.|
    kb_press|Zur Seite ausweichen. Bauch und Po fest.|Mit beiden Händen.|Unten kurz stoppen.|
    kb_snatch|Zu weiter Bogen. Halt die Kugel nah am Körper.|Erst Schwung und Drücken getrennt.|Mehr Wiederholungen am Stück.|
    kb_row|Der Oberkörper dreht mit. Halt ihn ruhig.|Auf einer Bank abstützen.|Oben zwei Sekunden halten.|
    kb_highpull|Mit den Armen reißen. Die Hüfte bringt die Kugel hoch.|Leichtere Kugel.|Höheres Tempo.|
    kb_sumo|Die Knie fallen nach innen. Drück sie nach außen.|Kugel auf eine Stufe stellen.|Unten zwei Sekunden halten.|
    kb_halo|Der Kopf weicht aus. Er bleibt ruhig, die Kugel kreist.|Leichtere Kugel.|Im Knien.|
    kb_windmill|Das Standbein beugt sich weg. Hüfte seitlich schieben.|Ohne Kugel üben.|Unten zwei Sekunden halten.|
    kb_carry|Zur Seite kippen. Bleib gerade, als wäre nichts in der Hand.|Kürzere Strecke.|Kugel nur auf einer Seite.|
    kb_lunge|Die Kugel zieht nach vorn. Eng an die Brust.|Ohne Kugel.|Unten zwei Sekunden halten.|
    bench_push|Der Kopf hängt. Blick schräg nach vorn.|Höhere Kante oder Wand.|Niedrigere Bank.|
    bench_thrust|Hohlkreuz. Kinn zur Brust.|Schultern auf dem Boden.|Ein Bein strecken.|
    bench_split|Zu kurzer Schritt. Knie bleibt hinter den Zehen.|Festhalten.|Unten halten.|
    bench_tuck|Zu weit zurücklehnen. Rücken lang lassen.|Ein Bein nach dem anderen.|Beine ganz strecken.|
    bench_legraise|Hohlkreuz. Senk weniger tief.|Knie beugen.|Oben die Hüfte anheben.|
    cable_pulldown|Die Ellbogen beugen sich. Arme fast gestreckt.|Weniger Gewicht.|Unten zwei Sekunden halten.|
    cable_crunch|Nur in der Hüfte beugen. Roll den Bauch ein.|Weniger Gewicht.|Unten zwei Sekunden halten.|
    cable_lateral|Die Schulter zieht hoch. Heb nur bis Schulterhöhe.|Weniger Gewicht.|Oben zwei Sekunden halten.|
    cable_front|Zurücklehnen. Bauch fest.|Weniger Gewicht.|Langsam in drei Sekunden senken.|
    cable_overhead|Die Ellbogen klappen auf. Halt sie nah am Kopf.|Weniger Gewicht.|Vorn zwei Sekunden halten.|
    cable_through|Mit den Armen ziehen. Die Hüfte schiebt nach vorn.|Weniger Gewicht.|Vorn Po drei Sekunden anspannen.|
    cable_hammer|Die Ellbogen wandern vor. Am Körper lassen.|Weniger Gewicht.|Langsam ablassen.|
    cable_pallof|Der Körper dreht mit. Bauch und Po fest.|Näher am Kabelzug.|Arme vorn fünf Sekunden halten.|
    cable_squat|Am Griff ziehen. Die Beine arbeiten.|Weniger tief.|Unten halten und rudern.|
    lat_under|Schultern hochziehen. Erst Schultern senken, dann ziehen.|Weniger Gewicht.|Unten zwei Sekunden halten.|
    lp_calf|Die Knie strecken ganz durch. Leicht gebeugt lassen.|Weniger Gewicht.|Unten kurz dehnen.|
    sm_bench|Die Bank steht falsch. Die Stange trifft die untere Brust.|Leere Stange.|Unten kurz stoppen.|
    sm_press|Hohlkreuz. Rücken an die Lehne.|Leere Stange.|Drei Sekunden lang senken.|
    sm_lunge|Die Füße stehen zu eng. Weiter Schritt.|Leere Stange.|Unten zwei Sekunden halten.|
    sm_row|Der Oberkörper richtet sich auf. Bleib vorgebeugt.|Weniger Gewicht.|Oben zwei Sekunden halten.|
    sm_hip|Hohlkreuz. Kinn zur Brust, Rippen unten.|Ohne Gewicht.|Oben drei Sekunden halten.|
    sm_calf|Wippen. Ganz hoch, ganz runter.|Leere Stange.|Vorderfuß auf eine Stufe.|
    pu_chin|Kinn über die Stange recken. Zieh die Brust hoch.|Mit Gummiband.|Oben drei Sekunden halten.|
    pu_neg|Am Ende fallen lassen. Brems bis zum Schluss.|Kürzer bremsen, mit Füßen helfen.|Zehn Sekunden lang ablassen.|
    pu_dead|Die Schultern hängen an den Ohren. Zieh sie leicht nach unten.|Zehen am Boden lassen.|Mit einer Hand.|
    pu_scap|Die Arme beugen sich. Nur die Schulterblätter bewegen sich.|Füße am Boden lassen.|Unten drei Sekunden halten.|
    pu_legs|Schwung holen. Kurz ruhig hängen.|Knie beugen.|Füße bis zur Stange.|
    dip_hold|Einsinken. Drück dich lang aus den Schultern.|Füße leicht aufsetzen.|Knie anziehen.|
    dip_knee|Pendeln. Langsam ablassen.|Ein Knie nach dem anderen.|Beine gestreckt heben.|
    band_squat|Das Band zieht die Knie zusammen. Drück sie nach außen.|Dünneres Band.|Unten halten.|
    band_curl|Die Ellbogen wandern vor. Am Körper lassen.|Dünneres Band.|Langsam in drei Sekunden ablassen.|
    band_press|Hohlkreuz. Rippen unten.|Im Sitzen.|Oben zwei Sekunden halten.|
    band_lateral|Schultern hochziehen. Nur bis Schulterhöhe heben.|Dünneres Band.|Oben halten.|
    band_dead|Runder Rücken. Hüfte nach hinten schieben.|Dünneres Band.|Oben Po drei Sekunden anspannen.|
    band_pushdown|Die Ellbogen wandern. Klemm sie an den Körper.|Dünneres Band.|Unten zwei Sekunden halten.|
    band_chest|Der Oberkörper kippt vor. Bleib fest stehen.|Näher am Haltepunkt.|Vorn zwei Sekunden halten.|
    band_facepull|Die Ellbogen sinken. Halt sie hoch.|Dünneres Band.|Am Gesicht zwei Sekunden halten.|
    band_morning|Runder Rücken. Brust heben.|Dünneres Band.|Unten kurz halten.|
    band_clam|Das Becken hebt ab. Es bleibt liegen.|Ohne Band.|Außen drei Sekunden halten.|
    mb_wall|Nur mit den Armen werfen. Der Schwung kommt aus den Beinen.|Leichterer Ball.|Höherer Zielpunkt.|
    mb_lunge|Der Ball zieht nach vorn. Nah am Körper drehen.|Ohne Ball.|Unten zweimal drehen.|
    mb_situp|Der Ball reißt dich hoch. Langsam aufrollen.|Ohne Ball.|Ball über den Kopf strecken.|
    mb_pushup|Der Ball rollt weg. Erst fest greifen.|Auf den Knien.|Langsam in vier Sekunden senken.|
    hy_hold|Überstrecken. Der Körper bleibt eine Linie.|Kürzer halten.|Arme nach vorn strecken.|
    tm_easy|Auf das Display starren. Schau nach vorn, Schultern locker.|Zügig gehen.|Alle fünf Minuten eine Minute schneller.|
    row_int|Zu hohe Schlagzahl ohne Druck. Kräftig aus den Beinen.|30 Sekunden schnell, 90 locker.|Eine Minute schnell, 30 Sekunden locker.|
    ct_int|Auf die Griffe stützen. Aufrecht bleiben.|Kürzere schnelle Teile.|Mehr Widerstand im schnellen Teil.|
    st_int|Nur auf den Zehen steigen. Ganzen Fuß aufsetzen.|Kürzere schnelle Teile.|Jede zweite Stufe.|
    """

    /// Kurz-Trainings: Kennung|Name|Minuten|Ort|Ziel|Bereich|Titelbild|Stufe|Beschreibung|Übung Sekunden, … („rest“ zeigt schon die nächste Übung)
    static let minis: String = """
    morning|Morgen-Starter|6|Zuhause|Wach werden, Kreislauf an|alltag|morningstretch|Leicht|Vom Strecken im Stehen bis zum ersten warmen Puls. Alles ohne Springen, auch für die Nachbarn.|rest 8,morningstretch 30,rest 6,sidebend 40,rest 6,catcow 40,rest 6,downdog 30,rest 6,cobra 25,rest 6,stepjack 40,rest 6,squat 35,rest 6,glutebridge 35,rest 6,birddog 40
    office|Büro-Pause|7|Am Schreibtisch|Gegen Sitzen und Verspannung|alltag|seattwist|Leicht|Löst Nacken, Rücken, Handgelenke und Hüfte. Du brauchst nur deinen Stuhl und kommst nicht ins Schwitzen.|rest 8,chintuck 30,rest 5,neckside 40,rest 5,shoulderroll 25,rest 5,wriststretch 40,rest 5,seatcat 35,rest 5,seattwist 40,rest 5,seatpigeon 50,rest 5,sitstand 40,rest 5,calfraise 30,rest 5,handsup 25
    hiit7|7-Minuten-HIIT|7|Überall|Maximaler Effekt in kurzer Zeit|kraft|mountain|Fordernd|Zehn Übungen mit je 30 Sekunden Vollgas. Beine, Oberkörper und Rumpf wechseln sich ab, damit du durchhältst.|rest 8,jumpingjack 30,rest 10,pushup 30,rest 10,squat 30,rest 10,plank 30,rest 10,highknees 30,rest 10,lunge 30,rest 10,chairdip 30,rest 10,mountain 30,rest 10,wallsit 30,rest 10,burpee 30
    core|Bauch & Rücken|6|Zuhause|Starker Rumpf, weniger Rückenschmerzen|kraft|birddog|Mittel|Vorne, hinten und seitlich: Der Rumpf arbeitet rundum, der Rücken bleibt geschützt.|rest 8,pelvictilt 30,rest 8,deadbug 40,rest 8,plank 30,rest 8,birddog 40,rest 8,sideplank 50,rest 8,glutebridge 40,rest 8,backlift 30,rest 8,childpose 30
    legs|Bein-Booster|6|Überall|Kräftige Beine und Po|kraft|sumosquat|Mittel|Oberschenkel, Po, Waden und Innenseiten in einer runden Folge, am Ende kurz gedehnt.|rest 8,squat 40,rest 10,reverselunge 40,rest 10,sumosquat 40,rest 10,wallsit 35,rest 10,singlebridge 50,rest 10,calfraise 40,rest 10,quadstretch 40
    calm|Runterkommen|5|Überall|Puls und Stress senken, gut vor dem Schlafen|alltag|childpose|Leicht|Sanfte Haltungen im Liegen und Sitzen, am Ende nur noch atmen.|rest 8,neckroll 35,rest 8,childpose 45,rest 8,kneeschest 40,rest 8,lyingtwist 60,rest 8,bellybreath 60
    mittag|Mittagstief|3|Überall|Müdigkeit loswerden|alltag|march|Leicht|Drei Minuten im Stehen, danach ist der Kopf wieder frei.|rest 8,march 35,rest 5,armcircle 25,rest 5,squat 30,rest 5,shadowbox 35,rest 5,sidebend 30
    nacken|Nacken und Schultern frei|6|Überall|Hilft nach langem Sitzen am Bildschirm|dehnen|neckside|Leicht|Löst die typischen Verspannungen vom Handy und vom Schreibtisch.|rest 8,chintuck 30,rest 6,neckside 50,rest 6,shoulderroll 30,rest 6,armcross 50,rest 6,tristretch 50,rest 6,chestwall 50,rest 6,wallangel 30
    dehnen|Dehnen nach dem Training|6|Zuhause|Locker bleiben und besser erholen|dehnen|hipflexor|Leicht|Alle großen Muskeln, je Seite rund 25 Sekunden. Passt nach dem Laufen, Radfahren und Krafttraining.|rest 8,quadstretch 50,rest 6,calfstretch 50,rest 6,hipflexor 50,rest 6,halfsplit 50,rest 6,pigeon 60,rest 6,cheststretch 25,rest 6,latstretch 50
    huefte|Bewegliche Hüfte|6|Zuhause|Gegen steife Hüften vom Sitzen|dehnen|pigeon|Mittel|Öffnet die Hüfte nach vorn, außen und innen.|rest 8,hipcircle 30,rest 6,deepsquat 35,rest 6,adductor 30,rest 6,hipflexor 60,rest 6,lizard 60,rest 6,figurefour 60,rest 6,butterfly 35
    ruecken|Rücken entspannen|5|Zuhause|Wohltat für den unteren Rücken|dehnen|catcow|Leicht|Ruhige Bewegungen und Dehnungen auf der Matte.|rest 8,pelvictilt 35,rest 6,kneeschest 40,rest 6,lyingtwist 60,rest 6,catcow 40,rest 6,sphinx 30,rest 6,childpose 40
    spagat|Weg zum Spagat|7|Zuhause|Jede Woche ein Stück tiefer|dehnen|frontsplit|Fordernd|Erst warm werden, dann vorn, hinten und innen dehnen. Nur so tief, wie es ohne Schmerz geht.|rest 8,legswing 40,rest 8,hipflexor 60,rest 8,halfsplit 60,rest 8,lizard 60,rest 8,straddle 45,rest 8,frontsplit 80,rest 8,butterfly 40
    boxstart|Boxen für Einsteiger|7|Überall|Stand, Deckung und die ersten Schläge|boxen|jab|Leicht|Du lernst Schritt für Schritt Boxstellung, Jab, Cross und Ausweichen. Der Coach sagt an, du schlägst in die Luft.|rest 8,boxstance 30,rest 10,shuffle 40,rest 10,jab 50,rest 10,cross 50,rest 10,combo12 60,rest 10,duck 40,rest 10,comboduck 60
    boxrunden|3 Runden Schattenboxen|8|Überall|Ausdauer, Schultern und Koordination|boxen|cross|Mittel|Drei Runden zu je zwei Minuten mit einer Minute Pause, wie im Boxstudio. Der Coach ruft dir die Schläge zu.|rest 10,combo12 40,slip 20,combo123 40,fastpunch 20,rest 60,combo12 40,slip 20,combo123 40,fastpunch 20,rest 60,combo12 40,slip 20,combo123 40,fastpunch 20
    kickbox|Kickbox-Runden|9|Überall|Schläge und Tritte für den ganzen Körper|boxen|roundhouse|Fordernd|Vier kurze Runden mit Schlägen, Tritten und Knie. Achte auf Platz in alle Richtungen.|rest 10,combo12 25,frontkick 25,combokick 25,kneestrike 30,rest 35,combo12 25,frontkick 25,combokick 25,kneestrike 30,rest 35,combo12 25,frontkick 25,combokick 25,kneestrike 30,rest 35,combo12 25,frontkick 25,combokick 25,kneestrike 30
    tabata|Tabata 4 Minuten|4|Überall|Kurz und sehr intensiv|kraft|jumpsquat|Fordernd|Acht Mal 20 Sekunden Vollgas mit 10 Sekunden Pause. Vorher gut aufwärmen.|rest 10,jumpsquat 20,rest 10,mountain 20,rest 10,skater 20,rest 10,pushup 20,rest 10,jumpsquat 20,rest 10,mountain 20,rest 10,skater 20,rest 10,pushup 20
    arme|Starke Arme ohne Geräte|5|Überall|Oberarme, Schultern und Brust|kraft|pushup|Mittel|Liegestütz in drei Varianten, dazu Dips und Stütz.|rest 8,armcircle 25,rest 12,wallpush 30,rest 12,pushup 30,rest 12,chairdip 30,rest 12,shouldertap 35,rest 12,closepush 25,rest 12,tristretch 40
    """

    /// Was der Coach beim Boxen zuruft
    static let calls: String = """
    shadowbox|Jab~Jab, Cross~Doppelter Jab~Hände hoch~Ausweichen~Jab, Cross, Haken~Beweg dich
    combo12|Jab, Cross~Schneller~Doppelt, Jab, Cross~Hüfte drehen~Hände hoch~Jab, Cross
    combo123|Jab, Cross, Haken~Locker bleiben~Jab, Cross, Haken~Ferse drehen~Hände zurück ans Kinn
    comboupper|Jab, Cross, Aufwärtshaken~Aus den Beinen~Noch mal~Ausatmen
    comboduck|Jab, Cross, ducken~Blick nach vorn~Jab, Cross, ducken~Aus den Knien
    combokick|Jab, Cross, Kick~Hände oben lassen~Jab, Cross, Kick~Fester Stand
    fastpunch|Schneller~Weiter~Kurz und schnell~Atmen
    slip|Links~Rechts~Links~Rechts~Hände hoch
    rollunder|Links durch~Rechts durch~Tief aus den Beinen
    jab|Jab~Doppelter Jab~Schnell zurück~Jab
    cross|Cross~Hüfte drehen~Cross~Ausatmen
    hook|Haken~Ellbogen hoch~Haken
    shuffle|Vor~Zurück~Links~Rechts
    duck|Ducken~Hoch~Ducken~Blick nach vorn
    frontkick|Kick links~Kick rechts~Knie hoch~Schnell zurück
    kneestrike|Knie~Kräftig~Knie~Hüfte vor
    roundhouse|Kick~Fuß eindrehen~Hände oben~Kick
    """

    static let miniGroups: [(id: String, name: String)] = [("alltag", "Alltag"), ("dehnen", "Dehnen"), ("boxen", "Boxen"), ("kraft", "Kraft und Puls")]
}
