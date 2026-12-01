// Exact results of Math.sin, Math.cos and Math.tan.
//
// Edge values (including multiples of PI and huge angles) first, then
// random values.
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
package {
    import flash.display.Sprite;
    import flash.utils.ByteArray;

    public class Test extends Sprite {
        private var bytes:ByteArray = new ByteArray();
        private var seed:Number = 20261201;

        public function Test() {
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
                trace(row(x));
            }

            var i:int;
            for (i = 0; i < 40; i++) {
                x = uniform(-1, 1);
                trace(row(x));
            }

            for (i = 0; i < 40; i++) {
                x = uniform(-10, 10);
                trace(row(x));
            }

            for (i = 0; i < 20; i++) {
                x = uniform(-1000, 1000);
                trace(row(x));
            }

            for (i = 0; i < 20; i++) {
                x = uniform(-1000000.0, 1000000.0);
                trace(row(x));
            }

            for (i = 0; i < 30; i++) {
                x = randomBits();
                trace(row(x));
            }
            trace("Done.");
        }

        private function hex8(v:uint):String {
            var s:String = v.toString(16);
            while (s.length < 8) {
                s = "0" + s;
            }

            return s;
        }

        private function hx(x:Number):String {
            if (isNaN(x)) {
                return "NaN";
            }

            bytes.position = 0;
            bytes.writeDouble(x);
            bytes.position = 0;
            var hi:uint = bytes.readUnsignedInt();

            return hex8(hi) + hex8(bytes.readUnsignedInt());
        }

        private function fromBits(hi:uint, lo:uint):Number {
            bytes.position = 0;
            bytes.writeUnsignedInt(hi);
            bytes.writeUnsignedInt(lo);
            bytes.position = 0;

            return bytes.readDouble();
        }

        private function fromHex(s:String):Number {
            return fromBits(uint(parseInt(s.substr(0, 8), 16)), uint(parseInt(s.substr(8, 8), 16)));
        }

        // 32-bit LCG; every step is exact in doubles.
        private function next():Number {
            seed = (seed * 1664525 + 1013904223) % 4294967296;

            return seed;
        }

        // A uniformly distributed double with 53 random bits in [a, b).
        private function uniform(a:Number, b:Number):Number {
            var u:Number = (next() * 2097152 + Math.floor(next() / 2048)) / 9007199254740992;

            return a + (b - a) * u;
        }

        // A random finite double, built from random bits.
        private function randomBits():Number {
            while (true) {
                var hi:uint = uint(next());
                var lo:uint = uint(next());
                if (((hi >>> 20) & 0x7ff) != 0x7ff) {
                    return fromBits(hi, lo);
                }
            }

            return 0;
        }

        private function row(x:Number):String {
            return hx(x) + " " + hx(Math.sin(x)) + " " + hx(Math.cos(x)) + " " + hx(Math.tan(x));
        }
    }
}
