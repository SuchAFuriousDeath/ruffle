// Compiled with:
//  mxmlc -static-link-runtime-shared-libraries -omit-trace-statements=false Test.as -o test.swf

package {
    import flash.display.Sprite;

    public class Test extends Sprite {}
}

import flash.utils.ByteArray;

// Test no arguments.
trace("// parseFloat()");
trace(parseFloat());

// Test integer.
trace("// parseFloat(\"12345\")");
trace(parseFloat("12345"));

// Test decimal point.
trace("// parseFloat(\"012345.67890\")");
trace(parseFloat("012345.67890"));

// Test that leading/trailing whitespace are allowed.
trace("// parseFloat(\"    99999.99999          \")");
trace(parseFloat(" \t\r\n99999.99999\t\r\n      "));

// Test long numbers (more than 15 digits).
trace("// parseFloat(\"-22222222222222222\")");
trace(parseFloat("-22222222222222222"));

trace("// parseFloat(\"-22222222.222222222\")");
trace(parseFloat("-22222222.222222222"));

// Test subnormal number.
trace("// parseFloat(\".0000000000000000000000005\")");
trace(parseFloat(".0000000000000000000000005"));

// Test that trailing garbage is ignored.
trace("// parseFloat(\"0000.12345GIBBERISH\")");
trace(parseFloat("0000.12345GIBBERISH"));

// Test exponent.
trace("// parseFloat(\"9e99999\")");
trace(parseFloat("9e99999"));

trace("// parseFloat(\"+100e-100\")");
trace(parseFloat("+100e-100"));

trace("// parseFloat(\"-123.234E+66\")");
trace(parseFloat("-123.234E+66"));

trace("// parseFloat(\".2E20E1\")");
trace(parseFloat(".2E20E1"));

trace("// parseFloat(\"-034.1+e20\")");
trace(parseFloat("-034.1+e20"));

trace("// parseFloat(\"10e\")");
trace(parseFloat("10e"));

trace("// parseFloat(\"e10\")");
trace(parseFloat("e10"));

trace("// parseFloat(\"10e-\")");
trace(parseFloat("10e-"));

// Test exponent overflow.
trace("// parseFloat(\"1e4294967297\")");
trace(parseFloat("1e4294967297"));

trace("// parseFloat(\"1e2147483648\")");
trace(parseFloat("1e2147483648"));

trace("// parseFloat(\"1e-2147483648\")");
trace(parseFloat("1e-2147483648"));

// Test multiple dots.
trace("// parseFloat(\"1.2345.678\")");
trace(parseFloat("1.2345.678"));

trace("// parseFloat(\"1.2345.6e50\")");
trace(parseFloat("1.2345.6e50"));

// Test Infinity.
trace("// parseFloat(\"Infinity\")");
trace(parseFloat("Infinity"));

trace("// parseFloat(\"-Infinity\")");
trace(parseFloat("-Infinity"));

trace("// parseFloat(\"+Infinity\")");
trace(parseFloat("+Infinity"));

trace("// parseFloat(\"Infinitya\")");
trace(parseFloat("Infinitya"));

trace("// parseFloat(\"Infinity   a\")");
trace(parseFloat("Infinity   a"));

trace("// parseFloat(\".   Infinity\")");
trace(parseFloat(".   Infinity"));

trace("// parseFloat(\"e10   Infinity\")");
trace(parseFloat("e10   Infinity"));

trace("// parseFloat(\".e10   Infinity\")");
trace(parseFloat(".e10   Infinity"));

trace("// parseFloat(\"1   Infinity\")");
trace(parseFloat("1   Infinity"));

// Test invalid strings.
trace("// parseFloat(\"BADBAD\")");
trace(parseFloat("BADBAD"));

trace("// parseFloat(\"\")");
trace(parseFloat(""));

trace("// parseFloat(\"-\")");
trace(parseFloat("-"));

trace("// parseFloat(\"0xff\")");
trace(parseFloat("0xff"));

trace("// parseFloat(String.fromCharCode(305))");
trace(parseFloat(String.fromCharCode(305)));

// Test non-string inputs.
trace("// parseFloat(true)");
var b = true;
trace(parseFloat(b));

trace("// parseFloat(1.2)");
var f = 1.2;
trace(parseFloat(f));

trace("// parseFloat(Infinity)");
f = Infinity;
trace(parseFloat(f));

trace("// parseFloat({ toString })");
var o = {
    toString: function() { return "5"; }
};
trace(parseFloat(o));

trace("// parseFloat(new ClassWithToString())");
class C {
    public function toString(): String { return "6"; }
}
var c = new C();
trace(parseFloat(c));

// parseFloat and Number() on strings that are hard to round correctly
// (halfway cases, long mantissas, the denormal limit) and on malformed
// numbers. Results are traced as the 16 hex digits of their IEEE 754 bits,
// so a difference in the last bit shows; NaN is traced as "NaN".
var bytes:ByteArray = new ByteArray();

function hex8(v:uint):String {
    var s:String = v.toString(16);
    while (s.length < 8) {
        s = "0" + s;
    }

    return s;
}

function hx(x:Number):String {
    if (isNaN(x)) {
        return "NaN";
    }

    bytes.position = 0;
    bytes.writeDouble(x);
    bytes.position = 0;
    var hi:uint = bytes.readUnsignedInt();

    return hex8(hi) + hex8(bytes.readUnsignedInt());
}

var strings:Array = [
    "0.1",
    "1e-324",
    "2.4703282292062327e-324",
    "2.4703282292062328e-324",
    "9007199254740993",
    "9007199254740992.5000000001",
    "0.30000000000000004441",
    "123456789012345678901234567890",
    "4.9e-324",
    "2.2250738585072011e-308",
    "2.2250738585072012e-308",
    "1.00000000000000011102230246251565404236316680908203125",
    "1.000000000000000111022302462515654042363166809082031250001",
    "1.00000000000000011102230246251565404236316680908203124999",
    "0x10",
    "1e400",
    "-0",
    ".5e1",
    "12abc",
    "Infinity",
    "-Infinity",
    "1e",
    "0.0000001",
    "7.038531e-26",
    "4503599627370496.5",
    "4503599627370497.5",
    "89255.0e-22",
    "9.5e-324",
    "3.14159265358979323846264338327950288",
    "2.718281828459045235360287",
    "1e23",
    "8.533e+68",
    "4.1006e-184",
    "9.998e+307",
    "9.9538452227e-280",
    "6.47660115e-260",
    "7.4e+47",
    "5.92e+48",
    "7.35e+66",
    "8.32116e+55",
    "0.000000000000000000000000000000000000001",
    "1.00000000000000000000000000000000000000001",
    "123.456e-5",
    "-1.5E+2",
    "  42",
    "1_000",
    "+7",
    "00012",
    "1e-400",
    "-1e-400",
];

for each (var s:String in strings) {
    trace("[" + s + "] parseFloat: " + hx(parseFloat(s)) + " Number: " + hx(Number(s)));
}
