#!/usr/bin/env python3
"""Generates the deterministic input set of the Flash math grid probe.

Writes inputs.txt (one "U <hex>" / "B <hex> <hex>" / "P <string>" / "F <hex>"
line per input) plus the AS3 and AS2 include files of both probes.
"""
import math, struct, sys, random
from fractions import Fraction

def h(x):
    return struct.pack('>d', x).hex()

def fb(s):
    return struct.unpack('>d', bytes.fromhex(s))[0]

class LCG:
    def __init__(self, seed):
        self.s = seed & (2**64 - 1)
    def next(self):
        self.s = (self.s * 6364136223846793005 + 1442695040888963407) & (2**64 - 1)
        return self.s >> 11  # 53 bits
    def unit(self):
        return self.next() / 2**53
    def uniform(self, a, b):
        return a + (b - a) * self.unit()

g = LCG(20261201)
INF = float('inf'); NAN = float('nan')
MAXD = sys.float_info.max; MINN = sys.float_info.min; DEN = 5e-324
pi = math.pi

edge = [0.0, -0.0, DEN, -DEN, 2*DEN, MINN, -MINN, MINN - DEN, MAXD, -MAXD,
        INF, -INF, NAN,
        0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 3.5, -3.5, -0.25, 0.25,
        0.49999999999999994, -0.49999999999999994, 0.5000000000000001,
        1.0, -1.0, 2.0, -2.0, 1 - 2**-53, 1 + 2**-52, -1 - 2**-52, -(1 - 2**-53),
        1e15, 1e15 + 0.5, -1e15 - 0.5, 2.0**52, 2.0**52 + 1, 2.0**52 - 1, 2.0**52 - 0.5,
        2.0**52 + 0.5 + 0.5, -(2.0**52 - 0.5), 2.0**53, 2.0**53 + 2, 2.0**53 - 1,
        2.0**31, 2.0**31 - 1, -2.0**31, -2.0**31 - 1, 2.0**31 + 0.5, -2.0**31 - 0.5,
        2.0**32, 2.0**32 - 1, 2.0**32 + 1, 2.0**32 + 0.5, -2.0**32 - 1, 2.0**63, 2.0**64, -2.0**64,
        1e21, 1e-7, 1e-6, 1e20, 0.1, 0.2, 0.3, 1/3, 2/3, -1/3, math.e, math.log(2), math.sqrt(2),
        math.sqrt(0.5), 709.782712893384, 709.7827128933841, 710.0, -745.1332191019411,
        -745.1332191019412, -708.4, 1e-10, 1e-300, -1e-300, 1e300, -1e300, 1e308,
        1e10, -1e10, 1e22, 1e100, 1e200, 0.9999999, -0.9999999, 0.99999999999, 1e-8, 1e-15,
        1e-20, 0.7, -0.7, 0.866, 100.0, 1000.0, 12345.678]
for k in range(-16, 17):
    edge.append(k * pi / 4)
for k in [1, 2, 3, 5, 10, 100, 1000, 1e4, 1e5, 1e6, 1e8]:
    edge.append(k * pi); edge.append(k * pi / 2); edge.append(-k * pi)
edge += [pi / 6, pi / 3, 2 * pi / 3, 5 * pi / 6, 3 * pi / 2, 2 * pi, 6.283185307179586,
         1e6 + 0.5, 1e9, 1e12, 1e13, 1e14, 2.0**30, 2.0**40, 2.0**60, 2.0**100, 1e15 * pi]

rand = []
for _ in range(120): rand.append(g.uniform(-1, 1))
for _ in range(120): rand.append(g.uniform(-10, 10))
for _ in range(60): rand.append(g.uniform(-1000, 1000))
for _ in range(40): rand.append(g.uniform(-1e6, 1e6))
for _ in range(60):
    e = g.uniform(-300, 300); s = -1 if g.unit() < 0.5 else 1
    rand.append(s * 10.0**e)
for _ in range(40):
    # random finite bit patterns
    while True:
        bits = (g.next() << 11 | (g.next() & 0x7ff)) & (2**64 - 1)
        x = struct.unpack('>d', bits.to_bytes(8, 'big'))[0]
        if math.isfinite(x): break
    rand.append(x)
unary = edge + rand

# ---- binary pairs ----
bedge = [0.0, -0.0, DEN, -DEN, MINN, MAXD, -MAXD, INF, -INF, NAN, 0.5, -0.5, 1.0, -1.0,
         1.5, 2.0, -2.0, 2.5, 3.0, -3.0, 0.1, 1e300, 1e-300, pi, 2.0**53, 10.0]
pairs = [(a, b) for a in bedge for b in bedge]
pbases = [0.5, 2.0, 10.0, math.e, 1.0000001, 0.9999999, -2.0, -8.0, -0.5, 7.0, 1e-5, 123.456]
pexps = list(map(float, range(-10, 11))) + [0.5, -0.5, 1/3, -1/3, 2.5, 0.1, 100.0, 1023.0, 1024.0,
         -1074.0, -1075.0, 1e-20, 1.5, 3.7, -2.25, 52.5]
pairs += [(a, b) for a in pbases for b in pexps]
for _ in range(150): pairs.append((g.uniform(0, 100), g.uniform(-20, 20)))
for _ in range(150): pairs.append((g.uniform(-10, 10), g.uniform(-10, 10)))
for _ in range(80):
    pairs.append(((-1 if g.unit() < .5 else 1) * 10.0**g.uniform(-150, 150),
                  (-1 if g.unit() < .5 else 1) * 10.0**g.uniform(-150, 150)))

# ---- double-rounding cases ----
def rnd(fr, p, emin):
    """Round a positive Fraction to p bits, min exponent emin (denormals), half-even."""
    if fr == 0: return fr
    e = fr.numerator.bit_length() - fr.denominator.bit_length()
    while Fraction(2)**e > fr: e -= 1
    while Fraction(2)**(e + 1) <= fr: e += 1
    e = max(e, emin)
    q = Fraction(2)**(e - p + 1)
    n = fr / q
    f = math.floor(n); r = n - f
    if r > Fraction(1, 2) or (r == Fraction(1, 2) and f % 2 == 1): f += 1
    return f * q

def to_d(fr): return rnd(fr, 53, -1022)

def dr_search(op, gen, n_want, ext_p, ext_emin, tries):
    out = []
    for _ in range(tries):
        a, b = gen()
        ex = op(Fraction(a), Fraction(b))
        if ex <= 0: continue
        if to_d(rnd(ex, ext_p, ext_emin)) != to_d(ex):
            out.append((a, b))
            if len(out) >= n_want: break
    print("  double-rounding search:", len(out), file=sys.stderr)
    return out

def mant(lo, hi):
    return g.uniform(lo, hi)

dr = []
mul = lambda a, b: a * b
div = lambda a, b: a / b
add = lambda a, b: a + b
# x87 PC=64: rounding to 64 bits then 53 bits in the normal range
dr += dr_search(mul, lambda: (mant(1, 2), mant(1, 2)), 10, 64, -16382, 40000)
dr += dr_search(div, lambda: (mant(1, 2), mant(1, 2)), 10, 64, -16382, 40000)
dr += dr_search(add, lambda: (mant(1, 2), mant(1, 2) * 2.0**-(53 + int(g.unit() * 12))), 10, 64, -16382, 40000)
# x87 PC=53 with the extended exponent range: denormal results
dr += dr_search(mul, lambda: (mant(1, 2) * 2.0**-530, mant(1, 2) * 2.0**-(500 + int(g.unit() * 40))), 10, 53, -16382, 40000)
dr += dr_search(div, lambda: (mant(1, 2) * 2.0**-1000, mant(1, 2) * 2.0**(30 + int(g.unit() * 40))), 10, 53, -16382, 40000)
print("double-rounding pairs:", len(dr), file=sys.stderr)
pairs += dr

# ---- formatting / parsing ----
fvals = [0.0, -0.0, 1e21, 1e-7, 1e-6, 123.456, 0.1, 1/3, 2/3, DEN, MAXD, 1.005, 1.255, 0.5,
         1.5, 2.5, -1.5, 1e15 + 0.3, 2.0**53 + 2, 123456789.12345679, 4.35, 0.000001234, 1.45,
         8.345, 1e20, 1e100, 9.995, 0.045, 1234.5678, INF, -INF, NAN, 0.1 + 0.2, 5e-7, MINN,
         999999999999999900000.0, 1e21 - 65536, 0.000001, 1.0000000000000002, 100.0, 25.0,
         -1234.5, 0.05, 0.15, 0.25, 0.35, 1e-5, 123e-20, 4294967295.0, 4294967296.5,
         2.0**31, 2.0**-20, 7.0e-10, 1.23456789e-300, 2.5e-308, 6.02214076e23]
pstrs = ["0.1", "1e-324", "2.4703282292062327e-324", "2.4703282292062328e-324",
         "1.7976931348623158e308", "1.7976931348623159e308", "9007199254740993",
         "9007199254740992.5000000001", "0.30000000000000004441",
         "123456789012345678901234567890", "4.9e-324", "2.2250738585072011e-308",
         "2.2250738585072012e-308", "1.00000000000000011102230246251565404236316680908203125",
         "1.000000000000000111022302462515654042363166809082031250001",
         "1.00000000000000011102230246251565404236316680908203124999",
         "0x10", "1e400", "-0", ".5e1", "12abc", "Infinity", "-Infinity", "1e", "0.0000001",
         "7.038531e-26", "4503599627370496.5", "4503599627370497.5",
         "89255.0e-22", "9.5e-324", "3.14159265358979323846264338327950288",
         "2.718281828459045235360287", "1e23", "8.533e+68", "4.1006e-184", "9.998e+307",
         "9.9538452227e-280", "6.47660115e-260", "7.4e+47", "5.92e+48", "7.35e+66",
         "8.32116e+55", "0.000000000000000000000000000000000000001", "1." + "0" * 40 + "1",
         "123.456e-5", "-1.5E+2", "  42", "1_000", "+7", "00012", "1e-400", "-1e-400"]

with open(sys.argv[1] if len(sys.argv) > 1 else 'inputs.txt', 'w') as f:
    for x in unary: f.write(f"U {h(x)}\n")
    for a, b in pairs: f.write(f"B {h(a)} {h(b)}\n")
    for x in fvals: f.write(f"F {h(x)}\n")
    for s in pstrs: f.write(f"P {s}\n")
print(len(unary), "unary,", len(pairs), "pairs,", len(fvals), "fvals,", len(pstrs), "strings", file=sys.stderr)

def arr(name, items, as3):
    body = ",\n        ".join('"%s"' % s for s in items)
    if as3:
        return f"        public static const {name}:Array = [\n        {body}];\n"
    return f"var {name} = [\n        {body}];\n"

lists = [("U", [h(x) for x in unary]), ("B", [f"{h(a)} {h(b)}" for a, b in pairs]),
         ("F", [h(x) for x in fvals]), ("P", pstrs)]
if len(sys.argv) > 2:
    with open(sys.argv[2], 'w') as f:
        f.write("// Generated by gen_inputs.py.\npackage {\n    public class Inputs {\n")
        for n, l in lists: f.write(arr(n, l, True))
        f.write("    }\n}\n")
if len(sys.argv) > 3:
    with open(sys.argv[3], 'w') as f:
        f.write("// Generated by gen_inputs.py.\n")
        for n, l in lists: f.write(arr(n, l, False))
