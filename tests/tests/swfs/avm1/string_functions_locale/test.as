// Lists the codes of the characters.
function codes(string) {
    var list = "";

    for (var i = 0; i < string.length; i++) {
        list += " " + string.charCodeAt(i).toString(16);
    }

    return "[" + list + " ]";
}

// Rascal compiles the start of substring() and mbsubstring() incorrectly.
function byteSubstring(string, start, count) {
    var result;

    @PCode {
        Push "result", "string"
        GetVariable
        Push "start"
        GetVariable
        Push "count"
        GetVariable
        StringExtract
        SetVariable
    }

    return result;
}

function characterSubstring(string, start, count) {
    var result;

    @PCode {
        Push "result", "string"
        GetVariable
        Push "start"
        GetVariable
        Push "count"
        GetVariable
        MBStringExtract
        SetVariable
    }

    return result;
}

function testRange(string, start, count) {
    trace("  substring(" + start + ", " + count + "): " + codes(byteSubstring(string, start, count)));
    trace("  mbsubstring(" + start + ", " + count + "): " + codes(characterSubstring(string, start, count)));
}

function test(label, string) {
    trace(label + ": " + codes(string));
    trace("  ord(): " + ord(string));
    trace("  mbord(): " + mbord(string));

    testRange(string, 0, 1);
    testRange(string, 1, 1);
    testRange(string, 1, 2);
    testRange(string, 2, 1);
    testRange(string, 2, 2);
    testRange(string, 3, 2);
    testRange(string, 3, -1);
    testRange(string, -1, 3);
    testRange(string, 2, 100);
    testRange(string, 100, 1);

    trace("  escape(): " + escape(string));
    trace("  unescape(escape()): " + codes(unescape(escape(string))));
}

function testUnescape(string) {
    trace("  " + string + ": " + codes(unescape(string)));
}

function testCode(code) {
    trace("  " + code.toString(16) + ": chr " + codes(chr(code)) + ", mbchr " + codes(mbchr(code)));
}

function testOrder(first, second) {
    var a = mbchr(first);
    var b = mbchr(second);

    trace("  " + first.toString(16) + ", " + second.toString(16) + ": "
        + "< " + (a < b) + ", > " + (a > b)
        + ", lt " + (a lt b) + ", gt " + (a gt b)
        + ", == " + (a == b) + ", eq " + (a eq b));
}

test("Mixed", mixed);
test("Trailing letters", trailingLetters);
test("Chinese", chinese);
test("Letters", letters);
test("Incomplete", incomplete);
test("Empty", "");

trace("unescape");
testUnescape("%93%FA");
testUnescape("a%93b");
testUnescape("%E9");
testUnescape("%C3%A9");
testUnescape("%80%81");

trace("chr and mbchr");
var codeList = [0, 0x41, 0x80, 0x82, 0xA0, 0xB1, 0xE9, 0xFF, 0x100, 0x141, 0x3042, 0x4100, 0x8000, 0x82A0, 0x93FA, 0xD6D0, 0xD800, 0xFFFF, 0x10041, -1];

for (var i = 0; i < codeList.length; i++) {
    testCode(codeList[i]);
}

trace("Two halves of a character");
trace("  chr + chr: " + codes(chr(0x93) + chr(0xFA)));
trace("  substring + substring: " + codes(byteSubstring(mixed, 2, 1) + byteSubstring(mixed, 3, 1)));

trace("Order");
testOrder(0x41, 0x42);
testOrder(0x41, 0x93FA);
testOrder(0x80, 0xFF);
testOrder(0x80, 0x8380);
testOrder(0x93FA, 0x967B);
testOrder(0x93FA, 0xD6D0);
testOrder(0xB1C1, 0xD6D0);
testOrder(0xA1A1, 0xE0A1);

trace("Done");
