import Foundation

// Übungen, die am 29.12.2026 dazugekommen sind, und die Einteilung aller 332 Übungen.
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
    """

    /// Kennung, Art (g = Gewicht, k = Körpergewicht, z = Zeit, a = Ausdauer; s = je Seite), Muskelgruppen
    static let kinds: String = """
    squat k beine po, pushup k brust schultern arme, plank z bauch ruecken, lunge k beine po, jumpingjack k beine brust ruecken schultern arme bauch po, highknees k beine po,
    glutebridge k po beine, wallsit z beine, chairdip k arme schultern, calfraise k beine, kneepush k brust schultern arme, pikepush k schultern arme,
    sideplank zs bauch po, deadbug k bauch, birddog k ruecken po schultern, legraise k bauch po, jumpsquat k beine po, sidelunge k beine po,
    skater k beine po ausdauer, hundred z bauch, splitsquat ks beine po, sitstand k beine po, wallpush k brust schultern arme, hollow z bauch po,
    bearcrawl z bauch schultern beine, shadowbox z schultern bauch ausdauer, wallhand z schultern bauch arme, neckroll z ruecken schultern, catcow k ruecken, mountain k bauch schultern ausdauer,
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
    onelegstand zs beine, standscale zs beine po ruecken, tree zs beine po, childpose z ruecken schultern po, downdog z beine schultern, cobra z bauch schultern ruecken,
    hipflexor zs po beine, forwardfold z beine ruecken, quadstretch zs beine, calfstretch zs beine, cheststretch z brust schultern, pelvictilt k bauch ruecken,
    frontsplit zs po beine, straddle z beine, legswall z beine ruecken, sidebend ks bauch ruecken, butterfly z beine po, kneeschest z ruecken po,
    deepsquat z po beine ruecken, warrior zs beine po schultern, closepush k arme brust schultern, highplank z bauch schultern brust, shouldertap k bauch schultern arme, plankupdown k bauch arme schultern,
    plankleg k bauch po ruecken, reverseplank z po ruecken schultern, sideplankdip ks bauch po, lsit z bauch po arme, wallangel k schultern ruecken, singlebridge ks po beine,
    bridgemarch k po bauch beine, donkeykick ks po beine, legabduct ks po, legkickback ks po beine, sidelyingleg ks po bauch, reverselunge k beine po,
    curtsy k po beine, sumosquat k beine po, pistol k beine po, squathold z beine po, goodmorning k beine ruecken po, singlerdl ks beine po,
    singlecalf ks beine, tibraise k beine, nordic k beine po, reversenordic k beine po, lungejump k beine po ausdauer, tuckjump k beine bauch ausdauer,
    broadjump k beine po, buttkick k beine, march k beine po, stepjack k beine brust ruecken schultern arme bauch po, sealjack k brust schultern beine, inchworm k bauch schultern beine,
    crabhold k po arme schultern, crabwalk k arme schultern po, bearhold z bauch schultern beine, sprawl k beine brust ruecken schultern arme bauch po, situp k bauch po, bicycle k bauch,
    reversecrunch k bauch, flutter k bauch po, vup k bauch po, toetouch k bauch, boat z bauch po ruecken, twist k bauch,
    swimmer k ruecken po schultern, proney k ruecken schultern, backlift k ruecken, jumprope k beine ausdauer, uppercut k schultern arme bauch, frontkick k beine po bauch,
    kneestrike ks bauch po beine, chintuck k ruecken, shoulderroll z schultern ruecken, armcircle z schultern, armcross zs schultern, tristretch zs arme schultern,
    chestwall zs brust schultern, wallshoulder z schultern ruecken, puppy z schultern ruecken brust, wristrock k arme, updog z bauch brust po, sphinx z ruecken bauch,
    rockback k po ruecken, rolldown k ruecken beine, seatedtwist zs bauch ruecken, seatedside zs bauch ruecken, camel z brust po bauch, bow z ruecken brust beine,
    locust z ruecken po, plow z ruecken beine, shoulderstand z bauch schultern, wheel z ruecken schultern po, halfsplit zs beine, crescent zs po beine schultern,
    lizard zs po beine, pigeon zs po, figurefour zs po, seatedfold z beine ruecken, hamlying zs beine, hamchair zs beine,
    cossack k beine po, couch zs po beine, pronequad zs beine, anklerock ks beine, calfbent zs beine, toesit z beine,
    happybaby z po beine ruecken, legswing ks po beine, sideswing ks po beine, hipcircle z po ruecken, morningstretch k ruecken schultern, chairpose z beine po ruecken,
    warriorone zs beine po schultern, triangle zs bauch beine po, sideangle zs beine bauch po, dolphin z schultern beine bauch, dancer zs beine ruecken, tandem z beine,
    tandemwalk z beine, heelwalk z beine, toewalk z beine, seatmarch k po beine, seatkick k beine, seatcat k ruecken,
    seatfold z ruecken po, stufe z ruecken, bellybreath z bauch, savasana z, heelslide k beine, db_front g schultern,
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
    ct_int a beine po schultern, st_int a po beine
    """

    static let groups: [(id: String, name: String)] = [("brust", "Brust"), ("ruecken", "Rücken"), ("schultern", "Schultern"), ("arme", "Arme"), ("bauch", "Bauch"), ("beine", "Beine"), ("po", "Po und Hüfte"), ("ausdauer", "Ausdauer")]
}
