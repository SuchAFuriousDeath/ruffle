// Lists the codes of the characters.
function codes(string) {
    var list = "";

    for (var i = 0; i < string.length; i++) {
        list += " " + string.charCodeAt(i).toString(16);
    }

    return "[" + list + " ]";
}

function traceArray(label, array) {
    var list = "";

    for (var i = 0; i < array.length; i++) {
        list += " " + codes(array[i]);
    }

    trace("  " + label + ":" + list);
}

function testRange(string, start, end) {
    trace("  slice(" + start + ", " + end + "): " + codes(string.slice(start, end)));
    trace("  substring(" + start + ", " + end + "): " + codes(string.substring(start, end)));
    trace("  substr(" + start + ", " + end + "): " + codes(string.substr(start, end)));
}

function testSearch(string, label, pattern) {
    trace("  indexOf(" + label + "): " + string.indexOf(pattern));
    trace("  indexOf(" + label + ", 2): " + string.indexOf(pattern, 2));
    trace("  lastIndexOf(" + label + "): " + string.lastIndexOf(pattern));
    trace("  lastIndexOf(" + label + ", 2): " + string.lastIndexOf(pattern, 2));
    traceArray("split(" + label + ")", string.split(pattern));
}

function test(label, string) {
    trace(label + ": " + codes(string));

    for (var i = -1; i <= 6; i++) {
        trace("  charAt(" + i + "): " + codes(string.charAt(i)));
        trace("  charCodeAt(" + i + "): " + string.charCodeAt(i));
    }

    testRange(string, 0, 1);
    testRange(string, 1, 3);
    testRange(string, 1, 0);
    testRange(string, -3, -1);
    testRange(string, 2, 100);

    testSearch(string, "b", "b");
    testSearch(string, "A", "A");
    testSearch(string, "backslash", "\\");
    testSearch(string, "third character", string.charAt(2));
    testSearch(string, "empty string", "");

    trace("  toUpperCase(): " + codes(string.toUpperCase()));
    trace("  toLowerCase(): " + codes(string.toLowerCase()));
    trace("  concat(): " + codes(string.concat("A", string)));
}

function testFromCharCode(first, second) {
    var string = String.fromCharCode(first, second);

    trace("  " + first.toString(16) + ", " + second.toString(16) + ": " + codes(string));
}

test("Mixed", mixed);
test("Trailing letters", trailingLetters);
test("Chinese", chinese);
test("Letters", letters);
test("Incomplete", incomplete);

trace("String.fromCharCode");
testFromCharCode(0x41, 0x42);
testFromCharCode(0xE9, 0x41);
testFromCharCode(0x41, 0xE9);
testFromCharCode(0x93FA, 0x41);
testFromCharCode(0x82, 0xA0);
testFromCharCode(0x3042, 0x41);
testFromCharCode(0x141, 0);
testFromCharCode(0x8000, 0x41);
testFromCharCode(0x4100, 0x41);
testFromCharCode(-1, 0x10041);

trace("Case of single bytes");

for (var i = 0x80; i < 0xFA; i++) {
    var character = chr(i);

    if (character.toUpperCase() != character) {
        trace("  " + i.toString(16) + " toUpperCase(): " + codes(character.toUpperCase()));
    }
}

trace("Array.sort");
var array = new Array("z", letters, trailingLetters, chinese, mixed, chr(0x80), "a");
array.sort();
traceArray("sort()", array);

trace("Done");
