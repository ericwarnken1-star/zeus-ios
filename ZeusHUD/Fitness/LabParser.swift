import Foundation

// Laborbefund: aus erkanntem Text werden Werte, Einheiten und Referenzbereiche.
// Reines Foundation ohne UIKit, Gegenstück auf Android: fitness/LabParser.kt. Änderungen bitte in beiden Dateien machen.
// Bewusst ohne eigene Grenzwerte: Als „außerhalb“ gilt nur, was der Befund selbst so angibt.

/// Ein Wort (oder eine Zeile) aus der Texterkennung mit Mitte, Breite, Höhe und Neigung in Grad (Ursprung oben links)
struct OcrWord {
    var text: String
    var cx: Double, cy: Double, w: Double, h: Double
    var angle: Double = 0
}

struct LabValue: Codable, Hashable {
    enum Place { case low, inside, high, marked, unknown }

    /// Kennung aus `LabCatalog` oder "x:" + Name vom Befund
    var id: String
    var name: String
    var value: Double
    /// "<" oder ">", wenn das Labor nur eine Grenze angibt
    var sign = ""
    var unit = ""
    /// Referenzbereich vom Befund
    var lo: Double?
    var hi: Double?
    /// Zeichen vom Befund: "+", "-" oder "!"
    var mark = ""

    /// Lage zum Bereich, der auf dem Befund steht. Ohne Bereich zählt das Zeichen vom Befund.
    var place: Place {
        if let lo, value < lo || (sign == "<" && value <= lo) { return .low }
        if let hi, value > hi || (sign == ">" && value >= hi) { return .high }
        // „< 5“ bei Bereich ab 3 oder „> 60“ bei Bereich bis 90 lässt sich nicht einordnen
        if (sign == "<" && lo != nil) || (sign == ">" && hi != nil) { return .unknown }
        if lo != nil || hi != nil { return mark == "!" ? .marked : .inside }
        switch mark {
        case "+": return .high
        case "-": return .low
        case "!": return .marked
        default: return .unknown
        }
    }
    var outside: Bool { place == .low || place == .high || place == .marked }
    /// Nur Werte mit gleicher Einheit gehören in denselben Verlauf
    var series: String { "\(id)|\(unit)" }
}

struct LabRead { var value: LabValue; var unsure: Bool }
struct LabPage { var date: Date?; var values: [LabRead] }

/// Regulärer Ausdruck mit Fundstellen als `NSRange`
struct Rx {
    struct Hit {
        let range: NSRange
        let groups: [NSRange]
        let text: [String]   // 0 = ganzer Fund, fehlende Gruppen sind leer
        var end: Int { range.location + range.length }
    }
    private let re: NSRegularExpression
    init(_ pattern: String, ignoreCase: Bool = false) {
        // Alle Muster stehen fest im Code
        re = try! NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }
    func first(_ s: String, from: Int = 0) -> Hit? {
        let n = s as NSString
        guard from <= n.length else { return nil }
        return re.firstMatch(in: s, options: [.withTransparentBounds, .withoutAnchoringBounds], range: NSRange(location: from, length: n.length - from)).map { hit($0, n) }
    }
    func all(_ s: String) -> [Hit] {
        let n = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: n.length)).map { hit($0, n) }
    }
    func has(_ s: String) -> Bool { first(s) != nil }
    func replace(_ s: String, _ t: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: NSRegularExpression.escapedTemplate(for: t))
    }
    private func hit(_ m: NSTextCheckingResult, _ n: NSString) -> Hit {
        let g = (0..<m.numberOfRanges).map { m.range(at: $0) }
        return Hit(range: m.range, groups: g, text: g.map { $0.location == NSNotFound ? "" : n.substring(with: $0) })
    }
}

private extension String {
    func cut(_ r: NSRange, _ t: String) -> String { (self as NSString).replacingCharacters(in: r, with: t) }
    func upTo(_ i: Int) -> String { (self as NSString).substring(to: i) }
    func from(_ i: Int) -> String { (self as NSString).substring(from: i) }
}

enum LabCatalog {
    struct Item { let id: String, name: String, group: String, words: [String] }

    static let other = "Weitere Werte"
    static let groups = ["Zucker", "Blutbild", "Blutfette", "Niere", "Leber", "Schilddrüse", "Entzündung", "Mineralstoffe", "Eisen und Vitamine", "Gerinnung", "Herz und Muskeln", "Eiweiß", other]

    /// Kennung | Name | Gruppe | Schreibweisen auf Befunden
    static let items: [Item] = """
    leuko|Leukozyten|Blutbild|leukozyten,leukocyten,wbc,leukos
    ery|Erythrozyten|Blutbild|erythrozyten,erythrocyten,rbc,erys
    hb|Hämoglobin|Blutbild|hämoglobin,haemoglobin,hb,hgb
    hkt|Hämatokrit|Blutbild|hämatokrit,haematokrit,hkt,hct,hk
    mcv|MCV|Blutbild|mcv,mittleres zellvolumen
    mch|MCH|Blutbild|mch,hbe
    mchc|MCHC|Blutbild|mchc
    rdw|RDW|Blutbild|rdw,rdw cv,ery verteilungsbreite,erythrozytenverteilungsbreite
    thrombo|Thrombozyten|Blutbild|thrombozyten,thrombocyten,plt,thrombos
    mpv|MPV|Blutbild|mpv
    neutro|Neutrophile|Blutbild|neutrophile granulozyten,neutrophile,neutrophile gran,segmentkernige
    lympho|Lymphozyten|Blutbild|lymphozyten,lymphocyten
    mono|Monozyten|Blutbild|monozyten,monocyten
    eos|Eosinophile|Blutbild|eosinophile granulozyten,eosinophile,eosinophile gran
    baso|Basophile|Blutbild|basophile granulozyten,basophile,basophile gran
    reti|Retikulozyten|Blutbild|retikulozyten
    glukose|Glukose|Zucker|glukose,glucose,blutzucker,nüchternglukose,nüchternblutzucker,bz nüchtern
    hba1c|HbA1c|Zucker|hba1c,hb a1c,hbalc,hbaic,hb alc,hämoglobin a1c,glykohämoglobin
    insulin|Insulin|Zucker|insulin
    cpeptid|C-Peptid|Zucker|c peptid
    chol|Cholesterin gesamt|Blutfette|cholesterin gesamt,gesamtcholesterin,gesamt cholesterin,cholesterin,cholesterol
    hdl|HDL-Cholesterin|Blutfette|hdl cholesterin,hdl cholesterol,hdl chol,hdl,cholesterin hdl
    ldl|LDL-Cholesterin|Blutfette|ldl cholesterin,ldl cholesterol,ldl chol,ldl,cholesterin ldl
    nonhdl|Non-HDL-Cholesterin|Blutfette|non hdl cholesterin,non hdl chol,non hdl,nicht hdl cholesterin
    tg|Triglyzeride|Blutfette|triglyzeride,triglyceride,triglyc,neutralfette
    lpa|Lipoprotein(a)|Blutfette|lipoprotein a,lp a,lipoprotein
    krea|Kreatinin|Niere|kreatinin,creatinin,krea
    egfr|eGFR|Niere|egfr,gfr,glomeruläre filtrationsrate,gfr ckd epi,egfr ckd epi,gfr mdrd
    harnstoff|Harnstoff|Niere|harnstoff,urea
    harnsaeure|Harnsäure|Niere|harnsäure,harnsaeure,urat
    cystatin|Cystatin C|Niere|cystatin c
    got|GOT (AST)|Leber|got,ast,got ast,asat,got asat,ast got,asat got
    gpt|GPT (ALT)|Leber|gpt,alt,gpt alt,alat,gpt alat,alt gpt,alat gpt
    ggt|Gamma-GT|Leber|gamma gt,ggt,γ gt,y gt,g gt,gammagt,γgt
    ap|Alkalische Phosphatase|Leber|alkalische phosphatase,alk phosphatase,ap,alp
    bili|Bilirubin gesamt|Leber|bilirubin gesamt,bilirubin,gesamtbilirubin,bilirubin ges
    bilid|Bilirubin direkt|Leber|bilirubin direkt,direktes bilirubin,bilirubin dir
    lipase|Lipase|Leber|lipase
    amylase|Amylase|Leber|amylase,pankreas amylase
    tsh|TSH|Schilddrüse|tsh,tsh basal,thyreotropin
    ft3|fT3|Schilddrüse|ft3,freies t3,ft 3,freies trijodthyronin
    ft4|fT4|Schilddrüse|ft4,freies t4,ft 4,freies thyroxin
    crp|CRP|Entzündung|crp,c reaktives protein,crp hs,hs crp,crp sensitiv
    bsg|Blutsenkung|Entzündung|bsg,blutsenkung,bks
    pct|Procalcitonin|Entzündung|procalcitonin
    na|Natrium|Mineralstoffe|natrium,na
    k|Kalium|Mineralstoffe|kalium
    ca|Kalzium|Mineralstoffe|kalzium,calcium
    mg|Magnesium|Mineralstoffe|magnesium
    cl|Chlorid|Mineralstoffe|chlorid
    phos|Phosphat|Mineralstoffe|phosphat,phosphat anorganisch
    zink|Zink|Mineralstoffe|zink
    selen|Selen|Mineralstoffe|selen
    fe|Eisen|Eisen und Vitamine|eisen
    ferritin|Ferritin|Eisen und Vitamine|ferritin
    transferrin|Transferrin|Eisen und Vitamine|transferrin
    tfs|Transferrinsättigung|Eisen und Vitamine|transferrinsättigung,transferrin sättigung
    b12|Vitamin B12|Eisen und Vitamine|vitamin b12,vit b12,b12,cobalamin
    holotc|Holotranscobalamin|Eisen und Vitamine|holotranscobalamin,holo tc
    fol|Folsäure|Eisen und Vitamine|folsäure,folat
    vitd|Vitamin D (25-OH)|Eisen und Vitamine|vitamin d 25 oh,25 oh vitamin d,25 oh vitamin d3,vitamin d,vitamin d3,vit d,25 hydroxy vitamin d,vitamin d3 25 oh
    quick|Quick|Gerinnung|quick,quick wert,thromboplastinzeit,tpz
    inr|INR|Gerinnung|inr
    ptt|PTT|Gerinnung|ptt,aptt
    ddimer|D-Dimere|Gerinnung|d dimere,d dimer
    ck|CK|Herz und Muskeln|ck,creatinkinase,kreatinkinase,ck nac
    ldh|LDH|Herz und Muskeln|ldh,laktatdehydrogenase
    tropo|Troponin|Herz und Muskeln|troponin,troponin t,troponin i,troponin t hs
    bnp|NT-proBNP|Herz und Muskeln|nt probnp,nt pro bnp
    eiweiss|Gesamteiweiß|Eiweiß|gesamteiweiß,gesamteiweiss,eiweiß gesamt,gesamtprotein,protein gesamt
    albumin|Albumin|Eiweiß|albumin
    psa|PSA|Weitere Werte|psa,psa gesamt
    testo|Testosteron|Weitere Werte|testosteron
    cortisol|Cortisol|Weitere Werte|cortisol
    homocystein|Homocystein|Weitere Werte|homocystein
    """.split(separator: "\n").map { l in
        let p = l.split(separator: "|").map(String.init)
        return Item(id: p[0], name: p[1], group: p[2], words: p[3].components(separatedBy: ","))
    }
    private static let index: [String: Int] = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0) })
    static func group(_ id: String) -> String { index[id].map { items[$0].group } ?? other }
    /// Reihenfolge wie im Verzeichnis, unbekannte Werte am Ende
    static func order(_ id: String) -> Int { index[id] ?? Int.max }

    private static let words: [(w: [String], item: Item)] = items.flatMap { i in i.words.map { (w: $0.components(separatedBy: " "), item: i) } }
        .enumerated().sorted { a, b in
            func rank(_ w: [String]) -> Int { w.count * 100 + w.reduce(0) { $0 + $1.count } }
            let x = rank(a.element.w), y = rank(b.element.w)
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)

    /// Nur Buchstaben und Ziffern, klein, einzelne Leerzeichen
    static func norm(_ s: String) -> String {
        String(s.lowercased().map { (c: Character) -> Character in c.isLetter || ("0"..."9").contains(c) ? c : " " }).split(separator: " ").joined(separator: " ")
    }

    /// Übliche Einheiten. Steht etwas anderes da, hat die Kamera sich vermutlich verlesen (µg/l und ng/l sehen ähnlich aus).
    private static let usual: [String: [String]] = {
        var m: [String: [String]] = [:]
        for l in """
        /nl /µl|leuko,thrombo
        /pl|ery
        g/dl mmol/l g/l|hb
        % l/l|hkt
        fl|mcv,mpv
        pg fmol|mch
        g/dl g/l mmol/l|mchc
        % /nl /µl|neutro,lympho,mono,eos,baso
        mg/dl mmol/l|glukose,chol,hdl,ldl,nonhdl,tg,harnstoff
        % mmol/mol|hba1c
        mg/dl µmol/l|krea,bili,bilid,harnsaeure
        ml/min|egfr
        U/l|got,gpt,ggt,ap,lipase,amylase,ck,ldh
        mU/l|tsh
        pg/ml ng/l pmol/l|ft3
        ng/dl ng/l pg/ml pmol/l|ft4
        mg/l mg/dl|crp
        mmol/l|na,k,cl
        mmol/l mg/dl|ca,mg,phos
        µg/dl µmol/l|fe
        µg/l ng/ml|ferritin
        mg/dl g/l|transferrin
        %|tfs,quick
        ng/l pg/ml pmol/l|b12
        ng/ml µg/l nmol/l|fol,vitd
        s|ptt
        """.split(separator: "\n") {
            let p = l.trimmingCharacters(in: .whitespaces).components(separatedBy: "|")
            for id in p[1].components(separatedBy: ",") { m[id] = p[0].components(separatedBy: " ") }
        }
        return m
    }()
    static func usualUnits(_ id: String) -> [String]? { usual[id] }

    /// Spannen, in denen ein Messwert überhaupt vorkommt. Nur gegen verlorene Kommas („59“ statt „5,9“), sagt nichts über gesund oder krank.
    private static let range: [String: ClosedRange<Double>] = [
        "glukose|mmol/l": 0.5...50.0, "chol|mmol/l": 0.8...30.0, "hdl|mmol/l": 0.1...6.0, "ldl|mmol/l": 0.1...25.0, "nonhdl|mmol/l": 0.2...30.0,
        "hba1c|%": 3.0...20.0, "hba1c|mmol/mol": 8.0...200.0, "leuko|/nl": 0.05...600.0, "ery|/pl": 0.8...11.0, "hb|g/dl": 2.0...27.0,
        "hb|mmol/l": 1.2...17.0, "hkt|%": 6.0...80.0, "hkt|l/l": 0.06...0.8, "mcv|fl": 45.0...160.0, "mch|pg": 10.0...60.0,
        "mchc|g/dl": 20.0...45.0, "krea|mg/dl": 0.1...30.0, "krea|µmol/l": 8.0...2700.0, "harnsaeure|mg/dl": 0.2...30.0, "harnsaeure|µmol/l": 12.0...1800.0,
        "na|mmol/l": 90.0...200.0, "k|mmol/l": 1.0...12.0, "ca|mmol/l": 0.5...6.0, "mg|mmol/l": 0.1...5.0, "phos|mmol/l": 0.1...6.0,
        "cl|mmol/l": 60.0...150.0, "bili|mg/dl": 0.05...60.0, "ft3|pg/ml": 0.2...35.0, "ft4|ng/dl": 0.05...9.0, "fol|ng/ml": 0.2...60.0,
        "inr|": 0.4...15.0, "quick|%": 3.0...180.0, "albumin|g/l": 8.0...70.0, "albumin|g/dl": 0.8...7.0,
    ]
    static func possible(_ v: LabValue) -> Bool { range[v.series]?.contains(v.value) ?? true }

    struct Match { let item: Item, used: Int, fuzzy: Bool }

    /// Sucht den Wert am Anfang von `tokens`. Erst genau, dann mit einem Lesefehler, aber nur wenn das eindeutig ist (Kalium ist nicht Kalzium).
    static func match(_ tokens: [String]) -> Match? {
        func hits(_ same: (String, String) -> Bool) -> [(w: [String], item: Item)] {
            words.filter { e in e.w.count <= tokens.count && e.w.indices.allSatisfy { same(e.w[$0], tokens[$0]) } }
        }
        if let h = hits(==).first { return Match(item: h.item, used: h.w.count, fuzzy: false) }
        let f = hits { a, b in a == b || (a.count >= 7 && b.count >= 7 && abs(a.count - b.count) <= 1 && distance(a, b) <= 1) }
        guard let h = f.first, f.allSatisfy({ $0.item.id == h.item.id }) else { return nil }
        return Match(item: h.item, used: h.w.count, fuzzy: true)
    }

    static func find(_ name: String) -> Item? {
        let t = norm(name).components(separatedBy: " ")
        guard let m = match(t), m.used == t.count, !m.fuzzy else { return nil }
        return m.item
    }

    private static func distance(_ s: String, _ t: String) -> Int {
        let a = Array(s), b = Array(t)
        var p = Array(0...b.count)
        for i in 1...a.count {
            var c = [Int](repeating: 0, count: b.count + 1)
            c[0] = i
            for j in 1...b.count { c[j] = min(p[j] + 1, c[j - 1] + 1, p[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)) }
            p = c
        }
        return p[b.count]
    }
}

enum LabParser {
    static func parse(_ words: [OcrWord], today: Date = Date()) -> LabPage {
        let lines = rows(words)
        var out: [LabRead] = []
        var urine = false
        let refFirst = isRefFirst(lines)
        for l in lines {
            let n = LabCatalog.norm(l)
            if !l.contains(where: { ("0"..."9").contains($0) }) {
                if urineHead.has(n) { urine = true } else if bloodHead.has(n) { urine = false }
            }
            guard let r = row(l, urine: urine, refFirst: refFirst) else { continue }
            // Steht derselbe Wert schon da (Wiederholung, zweite Seite), bleibt der erste
            if !out.contains(where: { $0.value.series == r.value.series }) { out.append(r) }
        }
        // Markiert der Befund Auffälliges selbst, muss ein Wert außerhalb auch ein Zeichen tragen. Fehlt es, ist wohl eine Zahl falsch gelesen.
        if out.filter({ !$0.value.mark.isEmpty }).count >= 2 {
            for i in out.indices where out[i].value.outside && out[i].value.mark.isEmpty { out[i].unsure = true }
        }
        // Gibt es eine Spalte mit Vorwerten und fehlt das Ergebnis, stünde sonst der alte Wert als neuer da
        if lines.contains(where: { previousHead.has($0) && (refHead.has($0) || valueHead.has($0)) }) {
            for i in out.indices { out[i].unsure = true }
        }
        return LabPage(date: date(lines, today: today), values: out)
    }
    private static let urineHead = Rx("^(urin|harn)")
    private static let bloodHead = Rx("blutbild|klinische chemie|serum|plasma|gerinnung|hormone|schilddr|vitamine|elektrolyte|fettstoffwechsel|lipide|enzyme")
    private static let refHead = Rx("referenz|normal|norm-|richtwert|sollwert", ignoreCase: true)
    private static let previousHead = Rx(#"vorwert|vorbefund|vorergebnis|letzter wert|früher"#, ignoreCase: true)
    private static let unread = Rx(#"\p{L}{2,}"#)
    private static let valueHead = Rx(#"ergebnis|messwert|resultat|(?<!\p{L})werte?(?!\p{L})"#, ignoreCase: true)

    /// Steht der Referenzbereich vor dem Ergebnis? Erst die Spaltenköpfe fragen, sonst die Zeilen abstimmen lassen.
    private static func isRefFirst(_ lines: [String]) -> Bool {
        for l in lines {
            guard let r = refHead.first(l), let v = valueHead.first(l) else { continue }
            return r.range.location < v.range.location
        }
        var before = 0, after = 0
        for l in lines {
            let m = pair.all(l)
            guard m.count == 1 else { continue }
            let head = l.upTo(m[0].range.location)
            if numberRe.has(head.components(separatedBy: ")").last ?? head) { before += 1 } else if numberRe.has(l.from(m[0].end)) { after += 1 }
        }
        return after > before
    }

    // MARK: Zeilen

    /// Setzt Wörter zu Tabellenzeilen zusammen. Schiefe Fotos werden gerade gedreht, gewölbtes Papier gleicht aus,
    /// dass jedes Wort mit seinem linken Nachbarn verglichen wird und nicht mit der ganzen Zeile.
    static func rows(_ words: [OcrWord]) -> [String] {
        guard !words.isEmpty else { return [] }
        struct P { let w: OcrWord, x: Double, y: Double; var left: Double { x - w.w / 2 } }
        let a = -tilt(words) * .pi / 180, c = cos(a), s = sin(a)
        // In Schritten mit festen Typen, sonst bricht der Swift-Compiler auf langsamen Macs ab
        let filled = words.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        let turned = filled.map { (w: OcrWord) -> P in
            let x: Double = w.cx * c - w.cy * s
            let y: Double = w.cx * s + w.cy * c
            return P(w: w, x: x, y: y)
        }
        let pts = turned.sorted { $0.left < $1.left }
        var rows: [[P]] = []
        for p in pts {
            var best: Int?, dist = Double.infinity
            for i in rows.indices {
                let q = rows[i][rows[i].count - 1], d = abs(q.y - p.y)
                let h = max(min(q.w.h, p.w.h), 0.6 * max(q.w.h, p.w.h))
                if d < 0.55 * h, p.x - p.w.w / 2 > q.x + q.w.w / 2 - 0.5 * p.w.h, d < dist { best = i; dist = d }
            }
            if let best { rows[best].append(p) } else { rows.append([p]) }
        }
        func mid(_ r: [P]) -> Double { r.reduce(0) { $0 + $1.y } / Double(r.count) }
        return rows.sorted { mid($0) < mid($1) }.map { r in r.map { $0.w.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") }
    }

    /// Neigung des Fotos in Grad: dort, wo die Wörter am dichtesten auf gemeinsamen Zeilen liegen
    private static func tilt(_ words: [OcrWord]) -> Double {
        let start = words.map(\.angle).sorted()[words.count / 2], h = max(1, words.map(\.h).sorted()[words.count / 2])
        func score(_ deg: Double) -> Double {
            let s = sin(-deg * .pi / 180), c = cos(-deg * .pi / 180)
            var n: [Int: Double] = [:]
            for w in words {
                let y = (w.cx * s + w.cy * c) / (h * 0.5), i = Int(y.rounded(.down)), f = y - Double(i)
                n[i, default: 0] += 1 - f
                n[i + 1, default: 0] += f
            }
            // Fest sortiert, damit Rundungsreste nicht von der Reihenfolge im Speicher abhängen
            return n.keys.sorted().reduce(0) { $0 + n[$1]! * n[$1]! }
        }
        // Von der Mitte nach außen, damit bei Gleichstand die kleinere Drehung gewinnt
        var best = start, top = -Double.infinity
        for i in 0...24 { for d in [Double(i) * 0.25, Double(-i) * 0.25] {
            let v = score(start + d)
            if v > top { top = v; best = start + d }
        } }
        return best
    }

    // MARK: Eine Zeile

    private static let num = #"\d+(?:[.,]\d+)*"#
    private static let numberRe = Rx(#"(?<![\w.,])"# + num + #"(?![\w])"#)
    private static let pair = Rx(#"(?<![\w.,])("# + num + #")\s*(?:-|–|—|bis)\s*("# + num + #")(?![\w])"#)
    private static let oneSided = Rx(#"(<=?|≤|>=?|≥|(?<![\p{L}])(?:bis|unter|kleiner|ab|über|größer)(?![\p{L}]))\s*("# + num + #")(?![\w])"#)
    /// Lesart → Schreibweise. Reihenfolge: das Längste zuerst
    private static let unitPatterns: [(String, String)] = [
        (#"m@/min(?:/1[.,]73\s*(?:m\S{0,3}|qm))?"#, "ml/min"),
        (#"mmol/mol(?:\s*hb)?"#, "mmol/mol"),
        (#"(?:10\^?9|10⁹|10\*9)/@"#, "/nl"),
        (#"(?:10\^?12|10¹²|10\*12)/@"#, "/pl"),
        (#"tsd\.?\s*/[µμupM]@"#, "/nl"),
        (#"(?:10\^?3|10³|x10\^?3)\s*/[µμu]@"#, "/nl"),
        (#"(?:10\^?6|10⁶|mio\.?|x10\^?6)\s*/[µμu]@"#, "/pl"),
        (#"G/@"#, "/nl"),
        (#"T/@"#, "/pl"),
        (#"/n@"#, "/nl"),
        (#"/p@"#, "/pl"),
        (#"/[µμu]@"#, "/µl"),
        (#"[I1|]?n@"#, "/nl"),
        (#"[I1|]?p@"#, "/pl"),
        (#"mgj?/d[lLI1|i]{1,2}"#, "mg/dl"),
        (#"g/d[lLI1|i]"#, "g/dl"),
        (#"[µμuH]g/d@"#, "µg/dl"),
        (#"ng/d@"#, "ng/dl"),
        (#"mg/@"#, "mg/l"),
        (#"[µμuHНнy]g/@"#, "µg/l"),
        (#"g/@"#, "g/l"),
        (#"ng/m@"#, "ng/ml"),
        (#"pg/m@"#, "pg/ml"),
        (#"[µμu]g/m@"#, "µg/ml"),
        (#"ng/@"#, "ng/l"),
        (#"pg/@"#, "pg/l"),
        (#"mmo@[/lI1|]@"#, "mmol/l"),
        (#"[µμuHA]mo@[/lI1|]@"#, "µmol/l"),
        (#"nmo@[/lI1|]@"#, "nmol/l"),
        (#"pmo@[/lI1|]@"#, "pmol/l"),
        (#"m(?:I?U|IE|E)/@"#, "mU/l"),
        (#"[µμu](?:I?U|IE|E)/m@"#, "mU/l"),
        (#"m(?:I?U|IE|E)/m@"#, "U/l"),
        (#"k(?:U|IE|E)/@"#, "kU/l"),
        (#"(?:IU|IE|U|E)/m@"#, "U/ml"),
        (#"(?:IU|IE|U|E)/@"#, "U/l"),
        (#"U[lI1|]@"#, "U/l"),
        (#"@/@"#, "l/l"),
        (#"mm/h"#, "mm/h"),
        (#"f@"#, "fl"),
        (#"pg"#, "pg"),
        (#"sek\.?|sec\.?"#, "s"),
        (#"%"#, "%"),
    ]
    /// Groß und klein zählt nur bei G/l (Giga) gegen g/l (Gramm); das kleine l liest die Kamera oft als I, 1 oder |
    private static let units: [(find: Rx, tail: Rx, unit: String)] = unitPatterns.map { p, u in
        let r = #"(?<![\p{L}/])(?:"# + p.replacingOccurrences(of: "@", with: "[lLI1|]") + #")(?![\p{L}\d/])"#
        let ci = !(p.hasPrefix("G/") || p.hasPrefix("g/") || p.hasPrefix("T/"))
        return (Rx(r, ignoreCase: ci), Rx(r + #"\s*$"#, ignoreCase: ci), u)
    }
    private static let thousands = Rx(#"^\d{1,3}(\.\d{3})+$"#)

    /// Deutsche und englische Schreibweise. `ambiguous`: „4.500“ kann beides heißen.
    static func number(_ s: String) -> (value: Double, ambiguous: Bool)? {
        let t = s.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
        let dots = t.filter { $0 == "." }.count, commas = t.filter { $0 == "," }.count
        if thousands.has(t) {
            if t.hasPrefix("0") { return Double(t).map { ($0, false) } }
            return Double(t.replacingOccurrences(of: ".", with: "")).map { ($0, dots == 1) }
        }
        let n: String
        if commas == 1, let c = t.lastIndex(of: ","), t.lastIndex(of: ".").map({ c > $0 }) ?? true { n = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        else if commas == 0, dots <= 1 { n = t }
        else if dots == 1, commas > 0 { n = t.replacingOccurrences(of: ",", with: "") }
        else { return nil }
        return Double(n).map { ($0, false) }
    }

    private static let digitLike = Rx(#"^[<>+*\-]?[\dOoIl|.,]+[+*\-]?$"#)
    private static let digitProof = Rx(#"[.,]|\d[OoIl|]|[OoIl|]\d"#)
    /// Buchstaben, die zwischen Ziffern sicher Ziffern sind
    private static func fixDigits(_ t: String) -> String {
        guard t.contains(where: { ("0"..."9").contains($0) }), digitLike.has(t), digitProof.has(t) else { return t }
        return String(t.map { (c: Character) -> Character in "Oo".contains(c) ? "0" : "Il|".contains(c) ? "1" : c })
    }

    private static let noise = Rx("^(seite|tel|fax|datum|geb|patient|befund|auftrag|eingang|abnahme|entnahme|ausgang|straße|plz|labor|dr|arzt|kasse|versicher|uhrzeit|probe|tagebuch|nr)")
    private static let token = Rx(#"[\p{L}\d]+"#)
    private static let brackets = Rx(#"\((?![^)]*(?:[<>≤≥]|\d\s*[-–]\s*\d))[^)]*\)"#)
    private static let at37 = Rx(#"(?:bei\s*)?37\s*°\s*C?"#, ignoreCase: true)
    private static let upper = Rx("<|≤|bis|unter|kleiner")
    private static let markAfter = Rx(#"^\s*(\++|[-–]+|↑+|↓+|[HL](?![\p{L}\d])|[*!]+)"#)
    private static let markBefore = Rx(#"(?<![\p{L}\d])(\++|↑+|↓+|[HL]|[*!]+)$"#)
    private static let urineWord = Rx(#"(?<!\p{L})(urin|i\.\s?u\.|stuhl|liquor)"#, ignoreCase: true)
    private static let ratioWord = Rx(#"quotient|ratio|index|/\s*hdl"#, ignoreCase: true)
    private static let firstDigit = Rx(#"[<>]?\s*(?<![\w.,])\d"#)
    private static let trailing = Rx(#"\s+$"#)
    private static let decimals = Rx(#"[.,](\d+)$"#)

    private static func overlaps(_ i: Int, _ h: Rx.Hit) -> Bool { i >= h.range.location && i < h.end }
    private static func markOf(_ s: String?) -> String {
        switch s?.trimmingCharacters(in: .whitespaces).first {
        case "+", "↑", "H": return "+"
        case "-", "–", "↓", "L": return "-"
        case "*", "!": return "!"
        default: return ""
        }
    }

    static func row(_ line: String, urine: Bool = false, refFirst: Bool = false) -> LabRead? {
        let raw = line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{03BC}", with: "\u{00B5}")
            .replacingOccurrences(of: "‹", with: "<").replacingOccurrences(of: "›", with: ">")
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.map(fixDigits).joined(separator: " ")
        // Name: bekannte Werte am Zeilenanfang (davor darf ein Zeichen wie „*“ stehen)
        let spans = token.all(raw), toks = spans.map { $0.text[0].lowercased() }
        var hit: LabCatalog.Match?, skip = 0
        while skip < min(2, toks.count) {
            hit = LabCatalog.match(Array(toks.dropFirst(skip)))
            if hit != nil { break }
            if toks[skip].count > 2 || toks[skip].allSatisfy({ $0.isNumber }) { break }
            skip += 1
        }
        var unsure = hit?.fuzzy == true
        var rest = raw
        if let hit {
            rest = raw.from(spans[skip + hit.used - 1].end)
            // Der Name kann mitten in einer Klammer enden: GFR (CKD-EPI 2009)
            let c = (rest as NSString).range(of: ")").location
            if c != NSNotFound, !rest.upTo(c).contains("(") { rest = rest.from(c + 1) }
        }
        // Zusätze in Klammern ohne Zahlenbereich gehören zum Namen: (Hb), (photometrisch), (CKD-EPI 2009)
        rest = at37.replace(brackets.replace(rest, " "), " ")
        rest = String(rest.map { (c: Character) -> Character in "()[]".contains(c) ? " " : c })

        var unit = ""
        for u in units {
            let m = u.find.all(rest)
            if m.isEmpty { continue }
            unit = u.unit
            for h in m.reversed() { rest = rest.cut(h.range, " ¦ ") }
            break
        }

        // Referenzbereich: der letzte „von – bis“ der Zeile (bei „3,1 - 3,5-5,1“ gehört der erste Strich zum Wert)
        var pairs: [Rx.Hit] = [], next = pair.first(rest)
        while let m = next {
            if let a = number(m.text[1])?.value, let b = number(m.text[2])?.value, a < b { pairs.append(m) }
            next = pair.first(rest, from: m.groups[2].location)
        }
        var lo: Double?, hi: Double?
        var left = rest
        if let m = pairs.last {
            lo = number(m.text[1])?.value; hi = number(m.text[2])?.value
            left = rest.cut(m.range, " ¦ ")
            // Getrennte Bereiche, etwa für Frauen und Männer: nicht raten
            if pairs.count > 1, pairs[pairs.count - 2].end <= m.range.location {
                for p in pairs.dropLast().reversed() { left = left.cut(p.range, " ¦ ") }
                lo = nil; hi = nil; unsure = true
            }
        }
        var ones = oneSided.all(left)
        let plain = numberRe.all(left).filter { n in !ones.contains { overlaps(n.range.location, $0) } }
        if lo == nil, hi == nil, !ones.isEmpty, !plain.isEmpty || ones.count > 1 {
            let m = refFirst ? ones[0] : ones[ones.count - 1], v = number(m.text[2])?.value
            if upper.has(m.text[1]) { hi = v } else { lo = v }
            left = left.cut(m.range, " ¦ "); ones = oneSided.all(left)
        }

        // Messwert: die erste Zahl, die übrig ist
        let found = numberRe.all(left)
        guard let first = found.first, let v = number(first.text[0]) else { return nil }
        let q = ones.first { overlaps(first.range.location, $0) }
        let sign: String
        switch q?.text[1] {
        case "<", "<=", "≤", "unter", "kleiner": sign = "<"
        case ">", ">=", "≥", "über", "größer": sign = ">"
        default: sign = ""
        }
        if v.ambiguous, unit != "/µl" { unsure = true }
        if found.count > 1 { unsure = true }   // Vorwerte oder etwas Unklares in der Zeile

        let before = trailing.replace(left.upTo(q?.range.location ?? first.range.location), "")
        let after = left.from(first.end).replacingOccurrences(of: "¦", with: " ")
        var mark = markOf(markAfter.first(after)?.text[0])
        if mark.isEmpty { mark = markOf(markBefore.first(before)?.text[0]) }

        let inUrine = urine || urineWord.has(raw)
        let value: LabValue
        if let item = hit?.item, !inUrine, !ratioWord.has(before + raw.prefix(40)) {
            let usual = LabCatalog.usualUnits(item.id)
            if unit.isEmpty {
                // Steht hinter dem Wert noch Text, war das wohl eine Einheit, die nicht lesbar ist
                unsure = unsure || usual != nil || (lo == nil && hi == nil) || unread.has(after)
                if let usual, usual.count == 1 { unit = usual[0] }
            } else if let usual, !usual.contains(unit) { unsure = true }
            value = LabValue(id: item.id, name: item.name, value: v.value, sign: sign, unit: unit, lo: lo, hi: hi, mark: mark)
        } else {
            // Unbekannter Name: nur übernehmen, wenn Einheit und Bereich dabeistehen
            if unit.isEmpty || (lo == nil && hi == nil) { return nil }
            let start = spans.first { $0.text[0].count > 1 }.map { $0.end - 1 } ?? 0
            var name = firstDigit.first(raw, from: start).map { raw.upTo($0.range.location) } ?? raw
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: " :*+-.<>|("))
            for u in units { name = u.tail.replace(name, "").trimmingCharacters(in: .whitespaces) }
            if name.filter(\.isLetter).count < 2 || name.count > 48 || noise.has(name.lowercased()) { return nil }
            if inUrine, !name.lowercased().contains("urin") { name += " (Urin)" }
            value = LabValue(id: "x:" + LabCatalog.norm(name), name: name, value: v.value, sign: sign, unit: unit, lo: lo, hi: hi, mark: mark)
            unsure = true
        }
        // Verlorenes Komma: der Wert liegt um ein Vielfaches neben dem Bereich
        if let hi, hi > 0, v.value > hi * 8 { unsure = true }
        if let lo, lo > 0, v.value < lo / 8 { unsure = true }
        // Einmal mit, einmal ohne Komma („3,5 - 51“): vermutlich ging eins verloren
        func dec(_ s: String) -> Int { decimals.first(s)?.text[1].count ?? 0 }
        if let lo, hi != nil, let m = pairs.last {
            let a = dec(m.text[1]), b = dec(m.text[2])
            if (a != b && lo != 0) || (min(a, b) > 0 && dec(first.text[0]) == 0) { unsure = true }
        }
        if !LabCatalog.possible(value) { unsure = true }
        if !sign.isEmpty, lo == nil, hi == nil { unsure = true }   // „< 150“ allein kann auch der Bereich sein
        // Zeichen und Bereich widersprechen sich: eins von beiden ist falsch gelesen
        if (mark == "+" && value.place != .high) || (mark == "-" && value.place != .low) { unsure = true }
        return LabRead(value: value, unsure: unsure)
    }

    // MARK: Datum

    private static let dateRe = Rx(#"(?<!\d)(\d{1,2})\s?[.,/]\s?(\d{1,2})\s?[.,/]\s?(\d{4}|\d{2})(?!\d)"#)
    private static let ranks = [Rx("entnahme|abnahme|entnommen"), Rx("eingang|material|probe"), Rx("befund|ausgang|bericht|datum")]
    private static let birth = Rx("geb|geburt")

    /// Tag der Blutabnahme (0 Uhr): „Entnahme“ vor „Eingang“ vor irgendeinem Datum. Geburtstage zählen nicht.
    static func date(_ lines: [String], today: Date) -> Date? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let day0 = cal.startOfDay(for: today)
        var all: [(d: Date, rank: Int)] = []
        for l in lines {
            var from = 0
            for m in dateRe.all(l) {
                let label = LabCatalog.norm((l as NSString).substring(with: NSRange(location: from, length: m.range.location - from)))
                from = m.end
                if birth.has(label) { continue }
                guard let d = Int(m.text[1]), let mo = Int(m.text[2]), let y = Int(m.text[3]) else { continue }
                let c = DateComponents(calendar: cal, year: y < 100 ? 2000 + y : y, month: mo, day: d)
                guard c.isValidDate, let dt = c.date, dt <= day0, dt >= cal.date(byAdding: .year, value: -40, to: day0)! else { continue }
                all.append((dt, ranks.firstIndex { $0.has(label) } ?? 3))
            }
        }
        guard let best = all.map(\.rank).min() else { return nil }
        let c = all.filter { $0.rank == best }.map(\.d)
        // Ohne Beschriftung nur ein Datum der letzten zwei Jahre, sonst könnte es ein Geburtstag sein
        return best < 3 ? c.first : c.filter { $0 > cal.date(byAdding: .year, value: -2, to: day0)! }.max()
    }
}
