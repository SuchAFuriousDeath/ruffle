package {
import flash.display.Sprite; import flash.system.*;
public class Lang2 extends Sprite {
    public function Lang2() {
        trace("avm2 language=" + Capabilities.language);
        trace("serverString L=" + /[&]L=([^&]*)/.exec(Capabilities.serverString)[1]);
        try { var s:Sprite = null; addChild(s); } catch (e:Error) { var m:String = ""; for (var i:int = 0; i < e.message.length; i++) m += e.message.charCodeAt(i) < 127 ? e.message.charAt(i) : "\\u" + e.message.charCodeAt(i).toString(16); trace("error=" + m); }
        trace("Done");
        fscommand("quit");
    }
}}
