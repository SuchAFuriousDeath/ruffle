package {
	import flash.display.Sprite;

	public class Test extends Sprite {}
}

import flash.utils.ByteArray;

// Constants
trace("Math.E =", Math.E);
trace("Math.LN10 =", Math.LN10);
trace("Math.LN2 =", Math.LN2);
trace("Math.LOG10E =", Math.LOG10E);
trace("Math.LOG2E =", Math.LOG2E);
trace("Math.PI =", Math.PI);
trace("Math.SQRT1_2 =", Math.SQRT1_2);
trace("Math.SQRT2 =", Math.SQRT2);
trace();

var obj = {valueOf: function():Number { return 10.1; }};

function runTest(name, func, val) {
	trace(name + "(" + val + ") =");
	trace(func(val));
}

function test(name, func) {
	runTest(name, func, 0);
	runTest(name, func, 1);
	runTest(name, func, -1);
	runTest(name, func, 1234.5);
	runTest(name, func, -1234.5);
	runTest(name, func, Infinity);
	runTest(name, func, -Infinity);
	runTest(name, func, NaN);
	runTest(name, func, true);
	runTest(name, func, false);
	runTest(name, func, undefined);
	runTest(name, func, null);
	runTest(name, func, "55.5");
	runTest(name, func, obj);
	trace();
}

function runTest2(name, func, val1, val2) {
	trace(name + "(" + val1 + ", " + val2 + ") =");
	trace(func(val1, val2));
}

function test2(name, func) {
	runTest2(name, func, 0, 0);
	runTest2(name, func, 1, 2);
	runTest2(name, func, 2, -4);
	runTest2(name, func, 4, -2);
	runTest2(name, func, -99, -100);
	runTest2(name, func, Infinity, -Infinity);
	runTest2(name, func, NaN, 100);
	runTest2(name, func, 999, NaN);
	runTest2(name, func, true, false);
	runTest2(name, func, undefined, null);
	runTest2(name, func, "55.5", "-1234");
	runTest2(name, func, obj, obj);
	trace();
}

test("Math.abs", Math.abs);
test("Math.acos", Math.acos);
test("Math.asin", Math.asin);
test("Math.atan", Math.atan);
test2("Math.atan2", Math.atan2);
test("Math.ceil", Math.ceil);
test("Math.cos", Math.cos);
test("Math.exp", Math.exp);
test("Math.floor", Math.floor);
test("Math.log", Math.log);
test2("Math.max", Math.max);
test2("Math.min", Math.min);
test2("Math.pow", Math.pow);
test("Math.round", Math.round);
test("Math.sin", Math.sin);
test("Math.sqrt", Math.sqrt);
test("Math.tan", Math.tan);

// Test varargs in min/max
trace("Math.min() =", Math.min());
trace("Math.min(0) =", Math.min(0));
trace("Math.min(1, 2, 3) =", Math.min(1, 2, 3));
trace("Math.min(-1.1, -2.2, -3.3) =", Math.min(-1.1, -2.2, -3.3));
trace("Math.min(9, NaN, false, true, Infinity, undefined) =", Math.min(9, NaN, false, true, Infinity, undefined));
trace();

trace("Math.max() =", Math.max());
trace("Math.max(0) =", Math.max(0));
trace("Math.max(1, 2, 3) =", Math.max(1, 2, 3));
trace("Math.max(-1.1, -2.2, -3.3) =", Math.max(-1.1, -2.2, -3.3));
trace("Math.max(9, NaN, false, true, Infinity, undefined) =", Math.max(9, NaN, false, true, Infinity, undefined));
trace();

// Exact results for a grid of inputs.
//
// Every value is traced as the 16 hex digits of its IEEE 754 bits (from
// ByteArray.writeDouble), so a difference in the last bit shows; NaN is
// traced as "NaN" because its payload isn't the subject. The inputs are a
// table of edge cases plus values from a seeded LCG, so the output is
// deterministic.
//
// Flash Player 32 gives different results per platform, so each host
// checks the output recorded on its own platform:
// - output.txt: Linux x64
// - output.macos.txt: macOS x64
// - output.windows.txt: Windows x64
// - output.windows_aarch64.txt: Windows arm64 (x86 emulation)

var bytes:ByteArray = new ByteArray();
var seed:Number;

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

function fromBits(hi:uint, lo:uint):Number {
    bytes.position = 0;
    bytes.writeUnsignedInt(hi);
    bytes.writeUnsignedInt(lo);
    bytes.position = 0;

    return bytes.readDouble();
}

function fromHex(s:String):Number {
    return fromBits(uint(parseInt(s.substr(0, 8), 16)), uint(parseInt(s.substr(8, 8), 16)));
}

// 32-bit LCG; every step is exact in doubles.
function next():Number {
    seed = (seed * 1664525 + 1013904223) % 4294967296;

    return seed;
}

// A uniformly distributed double with 53 random bits in [a, b).
function uniform(a:Number, b:Number):Number {
    var u:Number = (next() * 2097152 + Math.floor(next() / 2048)) / 9007199254740992;

    return a + (b - a) * u;
}

// A random finite double, built from random bits.
function randomBits():Number {
    while (true) {
        var hi:uint = uint(next());
        var lo:uint = uint(next());
        if (((hi >>> 20) & 0x7ff) != 0x7ff) {
            return fromBits(hi, lo);
        }
    }

    return 0;
}

function roundingBits():void {
    seed = 20261201;

    var edges:Array = [
        "0000000000000000", // 0
        "8000000000000000", // -0
        "0000000000000001", // smallest denormal
        "8000000000000001", // -smallest denormal
        "0010000000000000", // smallest normal
        "8010000000000000", // -smallest normal
        "000fffffffffffff", // largest denormal
        "7fefffffffffffff", // MAX_VALUE
        "ffefffffffffffff", // -MAX_VALUE
        "7ff0000000000000", // Infinity
        "fff0000000000000", // -Infinity
        "7ff8000000000000", // NaN
        "3fe0000000000000", // 0.5
        "bfe0000000000000", // -0.5
        "3ff8000000000000", // 1.5
        "bff8000000000000", // -1.5
        "4004000000000000", // 2.5
        "c004000000000000", // -2.5
        "3fdfffffffffffff", // largest double below 0.5
        "bfdfffffffffffff", // -largest double below 0.5
        "3fe0000000000001", // smallest double above 0.5
        "3ff0000000000000", // 1
        "bff0000000000000", // -1
        "3fefffffffffffff", // largest double below 1
        "3ff0000000000001", // smallest double above 1
        "bfefffffffffffff", // -largest double below 1
        "430c6bf526340000", // 1e15
        "430c6bf526340004", // 1e15 + 0.5
        "4330000000000000", // 2^52
        "432fffffffffffff", // 2^52 - 0.5
        "4330000000000001", // 2^52 + 1
        "4340000000000000", // 2^53
        "433fffffffffffff", // 2^53 - 1
        "4340000000000001", // 2^53 + 2
        "41e0000000000000", // 2^31
        "41dfffffffc00000", // 2^31 - 1
        "c1e0000000000000", // -2^31
        "c1e0000000200000", // -2^31 - 1
        "41e0000000100000", // 2^31 + 0.5
        "41f0000000000000", // 2^32
        "41efffffffe00000", // 2^32 - 1
        "41f0000000080000", // 2^32 + 0.5
        "c1f0000000100000", // -2^32 - 1
        "43f0000000000000", // 2^64
        "444b1ae4d6e2ef50", // 1e21
        "c44b1ae4d6e2ef50", // -1e21
        "3fb999999999999a", // 0.1
        "3fd5555555555555", // 1/3
        "bfe5555555555555", // -2/3
        "4005bf0a8b145769", // e
        "3fe6a09e667f3bcd", // sqrt(0.5)
        "3fefffffca501acb", // 0.9999999
        "3e45798ee2308c3a", // 1e-8
        "01a56e1fc2f8f359", // 1e-300
        "81a56e1fc2f8f359", // -1e-300
        "7e37e43c8800759c", // 1e300
        "4059000000000000", // 100
        "40c81cd6c8b43958", // 12345.678
    ];

    trace("x | sqrt abs floor ceil round int uint");
    var x:Number;
    for each (var s:String in edges) {
        x = fromHex(s);
        trace(roundingBitsRow(x));
    }

    var i:int;
    for (i = 0; i < 40; i++) {
        x = uniform(-10, 10);
        trace(roundingBitsRow(x));
    }

    for (i = 0; i < 20; i++) {
        x = uniform(-10000000000.0, 10000000000.0);
        trace(roundingBitsRow(x));
    }

    for (i = 0; i < 30; i++) {
        x = randomBits();
        trace(roundingBitsRow(x));
    }
}

function roundingBitsRow(x:Number):String {
    return hx(x) + " " + hx(Math.sqrt(x)) + " " + hx(Math.abs(x)) + " " + hx(Math.floor(x))
        + " " + hx(Math.ceil(x)) + " " + hx(Math.round(x)) + " " + hx(int(x))
        + " " + hx(uint(x));
}

function trigBits():void {
    seed = 20261201;

    var edges:Array = [
        "0000000000000000", // 0
        "8000000000000000", // -0
        "0000000000000001", // smallest denormal
        "8000000000000001", // -smallest denormal
        "0010000000000000", // smallest normal
        "8010000000000000", // -smallest normal
        "000fffffffffffff", // largest denormal
        "7fefffffffffffff", // MAX_VALUE
        "ffefffffffffffff", // -MAX_VALUE
        "7ff0000000000000", // Infinity
        "fff0000000000000", // -Infinity
        "7ff8000000000000", // NaN
        "3fe0000000000000", // 0.5
        "bfe0000000000000", // -0.5
        "3ff8000000000000", // 1.5
        "bff8000000000000", // -1.5
        "4004000000000000", // 2.5
        "c004000000000000", // -2.5
        "3fdfffffffffffff", // largest double below 0.5
        "bfdfffffffffffff", // -largest double below 0.5
        "3fe0000000000001", // smallest double above 0.5
        "3ff0000000000000", // 1
        "bff0000000000000", // -1
        "3fefffffffffffff", // largest double below 1
        "3ff0000000000001", // smallest double above 1
        "bfefffffffffffff", // -largest double below 1
        "c01921fb54442d18", // -8*PI/4
        "c015fdbbe9bba775", // -7*PI/4
        "c012d97c7f3321d2", // -6*PI/4
        "c00f6a7a2955385e", // -5*PI/4
        "c00921fb54442d18", // -4*PI/4
        "c002d97c7f3321d2", // -3*PI/4
        "bff921fb54442d18", // -2*PI/4
        "bfe921fb54442d18", // -1*PI/4
        "3fe921fb54442d18", // 1*PI/4
        "3ff921fb54442d18", // 2*PI/4
        "4002d97c7f3321d2", // 3*PI/4
        "400921fb54442d18", // 4*PI/4
        "400f6a7a2955385e", // 5*PI/4
        "4012d97c7f3321d2", // 6*PI/4
        "4015fdbbe9bba775", // 7*PI/4
        "401921fb54442d18", // 8*PI/4
        "4022d97c7f3321d2", // 3*PI
        "402f6a7a2955385e", // 5*PI
        "403f6a7a2955385e", // 10*PI
        "4073a28c59d5433b", // 100*PI
        "40a88b2f704a9409", // 1000*PI
        "40deadfb4c5d390c", // 10000*PI
        "4147f7ec53a8d491", // 1e+06*PI
        "41b2b9b0a15be611", // 1e+08*PI
        "3fe0c152382d7365", // PI/6
        "3ff0c152382d7365", // PI/3
        "412e848100000000", // 1e6 + 0.5
        "41cdcd6500000000", // 1e9
        "4202a05f20000000", // 1e10
        "426d1a94a2000000", // 1e12
        "43265286144ada42", // 1e15*PI
        "43b0000000000000", // 2^60
        "4480f0cf064dd592", // 1e22
        "54b249ad2594c37d", // 1e100
        "7e37e43c8800759c", // 1e300
        "7fe1ccf385ebc8a0", // 1e308
    ];

    trace("x | sin cos tan");
    var x:Number;
    for each (var s:String in edges) {
        x = fromHex(s);
        trace(trigBitsRow(x));
    }

    var i:int;
    for (i = 0; i < 40; i++) {
        x = uniform(-1, 1);
        trace(trigBitsRow(x));
    }

    for (i = 0; i < 40; i++) {
        x = uniform(-10, 10);
        trace(trigBitsRow(x));
    }

    for (i = 0; i < 20; i++) {
        x = uniform(-1000, 1000);
        trace(trigBitsRow(x));
    }

    for (i = 0; i < 20; i++) {
        x = uniform(-1000000.0, 1000000.0);
        trace(trigBitsRow(x));
    }

    for (i = 0; i < 30; i++) {
        x = randomBits();
        trace(trigBitsRow(x));
    }
}

function trigBitsRow(x:Number):String {
    return hx(x) + " " + hx(Math.sin(x)) + " " + hx(Math.cos(x)) + " " + hx(Math.tan(x));
}

function inverseTrigBits():void {
    seed = 20261201;

    var edges:Array = [
        "0000000000000000", // 0
        "8000000000000000", // -0
        "0000000000000001", // smallest denormal
        "8000000000000001", // -smallest denormal
        "0010000000000000", // smallest normal
        "8010000000000000", // -smallest normal
        "000fffffffffffff", // largest denormal
        "7fefffffffffffff", // MAX_VALUE
        "ffefffffffffffff", // -MAX_VALUE
        "7ff0000000000000", // Infinity
        "fff0000000000000", // -Infinity
        "7ff8000000000000", // NaN
        "3fe0000000000000", // 0.5
        "bfe0000000000000", // -0.5
        "3ff8000000000000", // 1.5
        "bff8000000000000", // -1.5
        "4004000000000000", // 2.5
        "c004000000000000", // -2.5
        "3fdfffffffffffff", // largest double below 0.5
        "bfdfffffffffffff", // -largest double below 0.5
        "3fe0000000000001", // smallest double above 0.5
        "3ff0000000000000", // 1
        "bff0000000000000", // -1
        "3fefffffffffffff", // largest double below 1
        "3ff0000000000001", // smallest double above 1
        "bfefffffffffffff", // -largest double below 1
        "3fb999999999999a", // 0.1
        "3fd5555555555555", // 1/3
        "bfe5555555555555", // -2/3
        "4005bf0a8b145769", // e
        "3fe6a09e667f3bcd", // sqrt(0.5)
        "3fefffffca501acb", // 0.9999999
        "3e45798ee2308c3a", // 1e-8
        "01a56e1fc2f8f359", // 1e-300
        "81a56e1fc2f8f359", // -1e-300
        "7e37e43c8800759c", // 1e300
        "4059000000000000", // 100
        "40c81cd6c8b43958", // 12345.678
    ];

    trace("x | asin acos atan");
    var x:Number;
    for each (var s:String in edges) {
        x = fromHex(s);
        trace(inverseTrigBitsRow(x));
    }

    var i:int;
    for (i = 0; i < 80; i++) {
        x = uniform(-1, 1);
        trace(inverseTrigBitsRow(x));
    }

    for (i = 0; i < 30; i++) {
        x = uniform(-10, 10);
        trace(inverseTrigBitsRow(x));
    }

    for (i = 0; i < 10; i++) {
        x = uniform(-1000000.0, 1000000.0);
        trace(inverseTrigBitsRow(x));
    }

    for (i = 0; i < 30; i++) {
        x = randomBits();
        trace(inverseTrigBitsRow(x));
    }
}

function inverseTrigBitsRow(x:Number):String {
    return hx(x) + " " + hx(Math.asin(x)) + " " + hx(Math.acos(x)) + " " + hx(Math.atan(x));
}

function atan2Bits():void {
    seed = 20261201;

    var xs:Array = [
        "0000000000000000", // 0
        "8000000000000000", // -0
        "0000000000000001", // smallest denormal
        "8000000000000001", // -smallest denormal
        "0010000000000000", // smallest normal
        "8010000000000000", // -smallest normal
        "000fffffffffffff", // largest denormal
        "7fefffffffffffff", // MAX_VALUE
        "ffefffffffffffff", // -MAX_VALUE
        "7ff0000000000000", // Infinity
        "fff0000000000000", // -Infinity
        "7ff8000000000000", // NaN
        "3fe0000000000000", // 0.5
        "bfe0000000000000", // -0.5
        "3ff0000000000000", // 1
        "bff0000000000000", // -1
        "4000000000000000", // 2
        "c008000000000000", // -3
        "7e37e43c8800759c", // 1e300
        "81a56e1fc2f8f359", // -1e-300
    ];
    var ys:Array = [
        "0000000000000000", // 0
        "8000000000000000", // -0
        "0000000000000001", // smallest denormal
        "8000000000000001", // -smallest denormal
        "0010000000000000", // smallest normal
        "8010000000000000", // -smallest normal
        "000fffffffffffff", // largest denormal
        "7fefffffffffffff", // MAX_VALUE
        "ffefffffffffffff", // -MAX_VALUE
        "7ff0000000000000", // Infinity
        "fff0000000000000", // -Infinity
        "7ff8000000000000", // NaN
        "3fe0000000000000", // 0.5
        "bfe0000000000000", // -0.5
        "3ff0000000000000", // 1
        "bff0000000000000", // -1
        "4000000000000000", // 2
        "c008000000000000", // -3
        "7e37e43c8800759c", // 1e300
        "81a56e1fc2f8f359", // -1e-300
    ];

    trace("y x | atan2(y,x)");
    var x:Number;
    var y:Number;
    for each (var sx:String in xs) {
        for each (var sy:String in ys) {
            x = fromHex(sx);
            y = fromHex(sy);
            trace(atan2BitsRow(x, y));
        }
    }

    var i:int;
    for (i = 0; i < 60; i++) {
        x = uniform(-10, 10);
        y = uniform(-10, 10);
        trace(atan2BitsRow(x, y));
    }

    for (i = 0; i < 20; i++) {
        x = uniform(-1000000.0, 1000000.0);
        y = uniform(-1, 1);
        trace(atan2BitsRow(x, y));
    }
}

function atan2BitsRow(x:Number, y:Number):String {
    return hx(x) + " " + hx(y) + " " + hx(Math.atan2(x, y));
}

function expLogBits():void {
    seed = 20261201;

    var edges:Array = [
        "0000000000000000", // 0
        "8000000000000000", // -0
        "0000000000000001", // smallest denormal
        "8000000000000001", // -smallest denormal
        "0010000000000000", // smallest normal
        "8010000000000000", // -smallest normal
        "000fffffffffffff", // largest denormal
        "7fefffffffffffff", // MAX_VALUE
        "ffefffffffffffff", // -MAX_VALUE
        "7ff0000000000000", // Infinity
        "fff0000000000000", // -Infinity
        "7ff8000000000000", // NaN
        "3fe0000000000000", // 0.5
        "bfe0000000000000", // -0.5
        "3ff8000000000000", // 1.5
        "bff8000000000000", // -1.5
        "4004000000000000", // 2.5
        "c004000000000000", // -2.5
        "3fdfffffffffffff", // largest double below 0.5
        "bfdfffffffffffff", // -largest double below 0.5
        "3fe0000000000001", // smallest double above 0.5
        "3ff0000000000000", // 1
        "bff0000000000000", // -1
        "3fefffffffffffff", // largest double below 1
        "3ff0000000000001", // smallest double above 1
        "bfefffffffffffff", // -largest double below 1
        "40862e42fefa39ef", // largest exp argument
        "40862e42fefa39f0", // smallest exp overflow
        "4086300000000000", // 710
        "c0874910d52d3051", // smallest exp argument
        "c0874910d52d3052", // exp underflow
        "c086233333333333", // -708.4
        "3ddb7cdfd9d7bdbb", // 1e-10
        "4000000000000000", // 2
        "4024000000000000", // 10
        "3fe6666666666666", // 0.7
        "bfe6666666666666", // -0.7
        "3fb999999999999a", // 0.1
        "3fd5555555555555", // 1/3
        "bfe5555555555555", // -2/3
        "4005bf0a8b145769", // e
        "3fe6a09e667f3bcd", // sqrt(0.5)
        "3fefffffca501acb", // 0.9999999
        "3e45798ee2308c3a", // 1e-8
        "01a56e1fc2f8f359", // 1e-300
        "81a56e1fc2f8f359", // -1e-300
        "7e37e43c8800759c", // 1e300
        "4059000000000000", // 100
        "40c81cd6c8b43958", // 12345.678
    ];

    trace("x | exp log");
    var x:Number;
    for each (var s:String in edges) {
        x = fromHex(s);
        trace(expLogBitsRow(x));
    }

    var i:int;
    for (i = 0; i < 40; i++) {
        x = uniform(-10, 10);
        trace(expLogBitsRow(x));
    }

    for (i = 0; i < 40; i++) {
        x = uniform(0, 1000);
        trace(expLogBitsRow(x));
    }

    for (i = 0; i < 20; i++) {
        x = uniform(-745, 710);
        trace(expLogBitsRow(x));
    }

    for (i = 0; i < 30; i++) {
        x = randomBits();
        trace(expLogBitsRow(x));
    }
}

function expLogBitsRow(x:Number):String {
    return hx(x) + " " + hx(Math.exp(x)) + " " + hx(Math.log(x));
}

roundingBits();
trigBits();
inverseTrigBits();
atan2Bits();
expLogBits();
