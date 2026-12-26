package {
import flash.display.Sprite; import flash.utils.ByteArray; import flash.system.*; import flash.globalization.*;
public class Mb extends Sprite {
    private function codes(s:String):String { var r:String = ""; for (var i:int = 0; i < s.length; i++) r += s.charCodeAt(i).toString(16) + " "; return r; }
    public function Mb() {
        var data:Object = { a_utf8: [0xe6,0x97,0xa5], b_sjis: [0x93,0xfa], c_eucjp: [0xc6,0xfc], d_euckr: [0xec,0xed], e_w1252: [0x63,0xe9,0x21] };
        for each (var cs:String in ["", "unknown", "shift_jis", "euc-jp"]) for each (var k:String in ["a_utf8", "b_sjis", "c_eucjp", "d_euckr", "e_w1252"]) {
            var b:ByteArray = new ByteArray(); for each (var x:int in data[k]) b.writeByte(x); b.position = 0;
            trace("read '" + cs + "' " + k + ": " + codes(b.readMultiByte(b.length, cs)));
        }
        for each (cs in ["", "unknown"]) { b = new ByteArray(); b.writeMultiByte("\u65e5\u00e9", cs); var r:String = ""; for (var i:int = 0; i < b.length; i++) r += b[i].toString(16) + " "; trace("write '" + cs + "': " + r); }
        trace("language " + Capabilities.language);
        try { var l:LocaleID = new LocaleID(LocaleID.DEFAULT); trace("LocaleID " + l.name + " " + l.lastOperationStatus);
            var f:DateTimeFormatter = new DateTimeFormatter(LocaleID.DEFAULT); trace("dtf " + f.actualLocaleIDName + " " + codes(f.format(new Date(2020, 0, 2)))); 
            var c:CurrencyFormatter = new CurrencyFormatter(LocaleID.DEFAULT); trace("currency " + c.currencyISOCode + " " + codes(c.currencySymbol));
        } catch (e:Error) { trace(e); }
        trace("Done");
    }
}}
