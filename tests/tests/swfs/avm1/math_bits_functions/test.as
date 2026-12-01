// Exact results of Math.sqrt, sin, cos, tan, asin, acos, atan, exp and log
// in AVM1.
//
// Edge values first, then random values.
//
// Flash Player 32 gives different results per platform, so each host
// checks the output recorded on its own platform:
// - output.txt: Linux x64
// - output.macos.txt: macOS x64
// - output.windows.txt: Windows x64
// - output.windows_aarch64.txt: Windows arm64 (x86 emulation)
//
// Every value is traced as the 16 hex digits of its IEEE 754 bits, which
// are extracted with exact power-of-two scaling because AVM1 has no
// ByteArray; NaN is traced as "NaN". The inputs are a table of edge cases
// plus values from a seeded LCG, so the output is deterministic.

// Powers of two from 2^-1074 to 2^1023; doubling and halving are exact.
var P2 = [];
var t = 1;
for (var k = 0; k <= 1023; k++) {
    P2[k + 1074] = t;
    t = t * 2;
}
t = 1;
for (var k = 0; k <= 1074; k++) {
    P2[1074 - k] = t;
    t = t / 2;
}

var HEX = "0123456789abcdef";

function hex8(v) {
    var s = "";
    for (var i = 0; i < 8; i++) {
        var d = v % 16;
        s = HEX.charAt(d) + s;
        v = (v - d) / 16;
    }
    return s;
}

// The IEEE 754 bits of x as 16 hex digits, found by scaling x into
// [2^52, 2^53) with exact multiplications by powers of two.
function hx(x) {
    if (isNaN(x)) {
        return "NaN";
    }
    var sign = 0;
    if (x < 0 || (x == 0 && 1 / x < 0)) {
        sign = 1;
        x = x * -1;
    }
    var biased;
    var fraction;
    if (x == Infinity) {
        biased = 2047;
        fraction = 0;
    } else if (x == 0) {
        biased = 0;
        fraction = 0;
    } else {
        var e = 0;
        while (x >= 9007199254740992) {
            if (x >= 19342813113834066795298816) {
                x = x / 4294967296;
                e += 32;
            } else {
                x = x / 2;
                e += 1;
            }
        }
        while (x < 4503599627370496) {
            if (x < 1048576) {
                x = x * 4294967296;
                e -= 32;
            } else {
                x = x * 2;
                e -= 1;
            }
        }
        biased = e + 1075;
        if (biased <= 0) {
            fraction = x / P2[1075 - biased];
            biased = 0;
        } else {
            fraction = x - 4503599627370496;
        }
    }
    var lo = fraction % 4294967296;
    var hi = sign * 2147483648 + biased * 1048576 + (fraction - lo) / 4294967296;
    return hex8(hi) + hex8(lo);
}

function fromWords(hi, lo) {
    var sign = 0;
    if (hi >= 2147483648) {
        sign = 1;
        hi -= 2147483648;
    }
    var biased = Math.floor(hi / 1048576);
    var fraction = (hi - biased * 1048576) * 4294967296 + lo;
    var x;
    if (biased == 2047) {
        x = (fraction == 0) ? Infinity : NaN;
    } else if (biased == 0) {
        x = (fraction * P2[1074 - 52]) * P2[1074 - 1022];
    } else {
        x = (4503599627370496 + fraction) * P2[biased - 1];
    }
    return sign ? x * -1 : x;
}

function word(s) {
    var v = 0;
    for (var i = 0; i < s.length; i++) {
        v = v * 16 + HEX.indexOf(s.charAt(i));
    }
    return v;
}

function fromHex(s) {
    return fromWords(word(s.substr(0, 8)), word(s.substr(8, 8)));
}

// 32-bit LCG; every step is exact in doubles.
var seed = 20261201;
function next() {
    seed = (seed * 1664525 + 1013904223) % 4294967296;
    return seed;
}

// A uniformly distributed double with 53 random bits in [a, b).
function uniform(a, b) {
    var u = (next() * 2097152 + Math.floor(next() / 2048)) / 9007199254740992;
    return a + (b - a) * u;
}

// A random finite double, built from random bits.
function randomBits() {
    while (true) {
        var hi = next();
        var lo = next();
        if (Math.floor(hi / 1048576) % 2048 != 2047) {
            return fromWords(hi, lo);
        }
    }
}

function row(x) {
    return hx(x) + " " + hx(Math.sqrt(x)) + " " + hx(Math.sin(x)) + " " + hx(Math.cos(x))
        + " " + hx(Math.tan(x)) + " " + hx(Math.asin(x)) + " " + hx(Math.acos(x))
        + " " + hx(Math.atan(x)) + " " + hx(Math.exp(x)) + " " + hx(Math.log(x));
}

var edges = [
    "0000000000000000", // 0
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
    "40c81cd6c8b43958"  // 12345.678
];

trace("x | sqrt sin cos tan asin acos atan exp log");
for (var i = 0; i < edges.length; i++) {
    var x = fromHex(edges[i]);
    trace(row(x));
}
for (var i = 0; i < 40; i++) {
    var x = uniform(-1, 1);
    trace(row(x));
}
for (var i = 0; i < 40; i++) {
    var x = uniform(-10, 10);
    trace(row(x));
}
for (var i = 0; i < 20; i++) {
    var x = uniform(-1000, 1000);
    trace(row(x));
}
for (var i = 0; i < 30; i++) {
    var x = randomBits();
    trace(row(x));
}

trace("Done.");
