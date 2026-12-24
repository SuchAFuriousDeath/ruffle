function test(label, string) {
    trace(label);
    trace("  length(): " + length(string));
    trace("  mblength(): " + mblength(string));
    trace("  String.length: " + string.length);
}

test("ASCII", "abc");
test("Shift-JIS", shiftJis);
test("Shift-JIS, half-width katakana", katakana);
test("GBK", gbk);
test("EUC-KR", eucKr);
test("Big5", big5);
test("Windows-1252", windows1252);
test("Two-byte character with a space as the second byte", leadAndSpace);

// Every byte on its own, to see which ones are the first half of a character.
trace("Single bytes");

for (var row = 0; row < 256; row += 16) {
    var line = "  " + row + ":";

    for (var column = 0; column < 16; column++) {
        line += " " + chr(row + column).length;
    }

    trace(line);
}
