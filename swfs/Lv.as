class Lv {
    static function codes(s) { if (s == undefined) return "undefined"; var r = ""; for (var i = 0; i < s.length; i++) r += s.charCodeAt(i).toString(16) + " "; return r; }
    static function go(names, i, cp) {
        if (i >= names.length) { if (cp) { trace("language " + System.capabilities.language); trace("Done"); } else go(names, 0, true); return; }
        System.useCodepage = cp;
        var lv = new LoadVars();
        lv.onLoad = function(ok) { trace((cp ? "codepage " : "unicode ") + names[i] + " " + ok + ": " + Lv.codes(lv.v)); Lv.go(names, i + 1, cp); };
        lv.load(names[i] + ".txt");
    }
    static function main() { go(["utf8", "sjis", "eucjp", "euckr", "w1252"], 0, false); }
}
