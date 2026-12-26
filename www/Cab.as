package { import flash.display.*; import flash.events.*; import flash.filters.*;
[SWF(width="640", height="480", backgroundColor="#88AACC")]
public class Cab extends Sprite { private var n:int = 0; private var a:Sprite; private var b:Sprite;
 public function Cab() { a = mk(20, 20, 0xCC2200); a.cacheAsBitmap = true; b = mk(250, 60, 0x22AA00); b.filters = [new GlowFilter(0xFFFF00, 1, 12, 12)]; var c:Sprite = mk(100, 250, 0x0000CC); c.alpha = 0.5; c.cacheAsBitmap = true; addEventListener(Event.ENTER_FRAME, f); }
 private function mk(x:int, y:int, col:uint):Sprite { var s:Sprite = new Sprite(); s.graphics.lineStyle(4, 0xFFFFFF); s.graphics.beginFill(col); s.graphics.drawCircle(80, 80, 70); s.graphics.endFill(); s.x = x; s.y = y; addChild(s); return s; }
 private function f(e:Event):void { n++; if (n == 10) { a.scaleX = 1.5; a.graphics.beginFill(0); a.graphics.drawRect(60, 60, 30, 30); } if (n == 20) { trace("DONE"); removeEventListener(Event.ENTER_FRAME, f); } } } }
