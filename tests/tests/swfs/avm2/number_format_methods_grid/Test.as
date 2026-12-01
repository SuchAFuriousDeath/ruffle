// Number.toString (radixes 10, 2, 16, 36), toFixed, toPrecision and
// toExponential with every allowed digit count, for numbers with tricky
// roundings, large and tiny exponents and special values.
//
// The values are given as the hex digits of their IEEE 754 bits, so the
// compiler doesn't round them.
//
// Flash Player 32 gives the same output on Linux x64, macOS x64, Windows x64
// and Windows arm64 (x86 emulation), so there is one output file for
// every host.
package {
    import flash.display.Sprite;
    import flash.utils.ByteArray;

    public class Test extends Sprite {
        private var bytes:ByteArray = new ByteArray();

        public function Test() {
            var values:Array = [
                "0000000000000000", // 0
                "8000000000000000", // -0
                "444b1ae4d6e2ef50", // 1e21
                "444b1ae4d6e2ef50", // largest double below 1e21
                "3e7ad7f29abcaf48", // 1e-7
                "3eb0c6f7a0b5ed8d", // 1e-6
                "405edd2f1a9fbe77", // 123.456
                "3fb999999999999a", // 0.1
                "3fd5555555555555", // 1/3
                "3fe5555555555555", // 2/3
                "0000000000000001", // smallest denormal
                "0000000000000002", // 2 * smallest denormal
                "0010000000000000", // smallest normal
                "7fefffffffffffff", // MAX_VALUE
                "3ff0147ae147ae14", // 1.005
                "3ff4147ae147ae14", // 1.255
                "3fe0000000000000", // 0.5
                "3ff8000000000000", // 1.5
                "4004000000000000", // 2.5
                "bff8000000000000", // -1.5
                "430c6bf526340002", // 1e15 + 0.3
                "4340000000000001", // 2^53 + 2
                "419d6f34547e6b75", // 123456789.12345679
                "4011666666666666", // 4.35
                "3eb4b3fd5942cd96", // 0.000001234
                "3ff7333333333333", // 1.45
                "4020b0a3d70a3d71", // 8.345
                "4415af1d78b58c40", // 1e20
                "54b249ad2594c37d", // 1e100
                "4023fd70a3d70a3d", // 9.995
                "3fa70a3d70a3d70a", // 0.045
                "40934a456d5cfaad", // 1234.5678
                "7ff0000000000000", // Infinity
                "fff0000000000000", // -Infinity
                "7ff8000000000000", // NaN
                "3fd3333333333334", // 0.1 + 0.2
                "3ea0c6f7a0b5ed8d", // 5e-7
                "3ff0000000000001", // smallest double above 1
                "c0934a0000000000", // -1234.5
                "3fa999999999999a", // 0.05
                "3fc3333333333333", // 0.15
                "3fd0000000000000", // 0.25
                "3fd6666666666666", // 0.35
                "3ee4f8b588e368f1", // 1e-5
                "41efffffffe00000", // 2^32 - 1
                "41f0000000080000", // 2^32 + 0.5
                "3eb0000000000000", // 2^-20
                "01aa74fe1c132c0e", // 1.23456789e-300
                "44dfe185ca57c517", // 6.02214076e23
            ];

            for each (var s:String in values) {
                var x:Number = fromHex(s);
                trace(s + " String: " + String(x) + " radix 2/16/36: " + x.toString(2) + " "
                    + x.toString(16) + " " + x.toString(36));
                trace("  toFixed(0..20):" + calls(x, "toFixed", 0, 20));
                trace("  toPrecision(1..21):" + calls(x, "toPrecision", 1, 21));
                trace("  toExponential(0..20):" + calls(x, "toExponential", 0, 20));
            }

            trace("Done.");
        }

        private function fromHex(s:String):Number {
            bytes.position = 0;
            bytes.writeUnsignedInt(uint(parseInt(s.substr(0, 8), 16)));
            bytes.writeUnsignedInt(uint(parseInt(s.substr(8, 8), 16)));
            bytes.position = 0;

            return bytes.readDouble();
        }

        private function calls(x:Number, name:String, from:int, to:int):String {
            var out:String = "";
            for (var d:int = from; d <= to; d++) {
                try {
                    out += " " + x[name](d);
                } catch (e:Error) {
                    out += " Error" + e.errorID;
                }
            }

            return out;
        }
    }
}
