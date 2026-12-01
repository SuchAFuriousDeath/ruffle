// Math grid probe: traces the exact bits of Math functions, arithmetic and
// conversions for a fixed input set (Inputs.as, made by gen_inputs.py), plus
// number formatting and parsing, a chunk per frame.
package {
    import flash.display.Sprite;
    import flash.events.Event;
    import flash.utils.ByteArray;

    public class Test extends Sprite {
        private var ba:ByteArray = new ByteArray();
        private var stage_:int = 0;
        private var pos:int = 0;

        public function Test() {
            addEventListener(Event.ENTER_FRAME, onFrame);
        }

        private function pad(s:String):String {
            while (s.length < 8) {
                s = "0" + s;
            }

            return s;
        }

        private function hx(x:Number):String {
            ba.position = 0;
            ba.writeDouble(x);
            ba.position = 0;
            var hi:uint = ba.readUnsignedInt();
            var lo:uint = ba.readUnsignedInt();

            return pad(hi.toString(16)) + pad(lo.toString(16));
        }

        private function num(s:String):Number {
            ba.position = 0;
            ba.writeUnsignedInt(uint(parseInt(s.substr(0, 8), 16)));
            ba.writeUnsignedInt(uint(parseInt(s.substr(8, 8), 16)));
            ba.position = 0;

            return ba.readDouble();
        }

        private function unary(i:int):void {
            var x:Number = num(Inputs.U[i]);
            trace("U " + i + " " + hx(x) + " | " + hx(Math.sqrt(x)) + " " + hx(Math.abs(x))
                + " " + hx(Math.floor(x)) + " " + hx(Math.ceil(x)) + " " + hx(Math.round(x))
                + " " + hx(Math.sin(x)) + " " + hx(Math.cos(x)) + " " + hx(Math.tan(x))
                + " " + hx(Math.asin(x)) + " " + hx(Math.acos(x)) + " " + hx(Math.atan(x))
                + " " + hx(Math.exp(x)) + " " + hx(Math.log(x)) + " " + int(x) + " " + uint(x)
                + " " + String(x));
        }

        private function binary(i:int):void {
            var s:String = Inputs.B[i];
            var x:Number = num(s.substr(0, 16));
            var y:Number = num(s.substr(17, 16));
            trace("B " + i + " " + hx(x) + " " + hx(y) + " | " + hx(x + y) + " " + hx(x - y)
                + " " + hx(x * y) + " " + hx(x / y) + " " + hx(x % y) + " " + hx(Math.atan2(x, y))
                + " " + hx(Math.pow(x, y)) + " " + hx(Math.min(x, y)) + " " + hx(Math.max(x, y)));
        }

        private function fmt(i:int):void {
            var x:Number = num(Inputs.F[i]);
            var out:String = "F " + i + " " + hx(x) + " | " + x.toString() + " " + x.toString(2)
                + " " + x.toString(16) + " " + x.toString(36);
            var d:int;
            out += " | fixed";
            for (d = 0; d <= 20; d++) {
                try {
                    out += " " + x.toFixed(d);
                } catch (e:Error) {
                    out += " E" + e.errorID;
                }
            }
            out += " | prec";
            for (d = 1; d <= 21; d++) {
                try {
                    out += " " + x.toPrecision(d);
                } catch (e:Error) {
                    out += " E" + e.errorID;
                }
            }
            out += " | exp";
            for (d = 0; d <= 20; d++) {
                try {
                    out += " " + x.toExponential(d);
                } catch (e:Error) {
                    out += " E" + e.errorID;
                }
            }
            trace(out);
        }

        private function parse(i:int):void {
            var s:String = Inputs.P[i];
            trace("P " + i + " [" + s + "] " + hx(parseFloat(s)) + " " + hx(Number(s)));
        }

        private function onFrame(e:Event):void {
            var n:int = 0;
            while (n < 60) {
                if (stage_ == 0) {
                    if (pos >= Inputs.U.length) { stage_++; pos = 0; continue; }
                    unary(pos++);
                } else if (stage_ == 1) {
                    if (pos >= Inputs.B.length) { stage_++; pos = 0; continue; }
                    binary(pos++);
                } else if (stage_ == 2) {
                    if (pos >= Inputs.F.length) { stage_++; pos = 0; continue; }
                    fmt(pos++);
                } else if (stage_ == 3) {
                    if (pos >= Inputs.P.length) { stage_++; pos = 0; continue; }
                    parse(pos++);
                } else {
                    trace("Done.");
                    removeEventListener(Event.ENTER_FRAME, onFrame);
                    return;
                }
                n++;
            }
        }
    }
}
