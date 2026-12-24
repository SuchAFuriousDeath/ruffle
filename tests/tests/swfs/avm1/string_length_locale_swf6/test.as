function test(label, string) {
    trace(label);
    trace("  length(): " + length(string));
    trace("  mblength(): " + mblength(string));
    trace("  String.length: " + string.length);
}

function testAll(useCodepage) {
    System.useCodepage = useCodepage;
    trace("// System.useCodepage: " + System.useCodepage);

    test("ASCII", "abc");
    test("Japanese", "日本語");
    test("Half-width katakana", "ｱｲｳ");
    test("Latin", "café");

    trace("Single characters");

    for (var row = 0; row < 256; row += 16) {
        var line = "  " + row + ":";

        for (var column = 0; column < 16; column++) {
            line += " " + chr(row + column).length;
        }

        trace(line);
    }
}

testAll(false);
testAll(true);
