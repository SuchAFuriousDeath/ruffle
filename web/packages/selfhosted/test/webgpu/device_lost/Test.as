package {
    import flash.display.MovieClip;
    import flash.display.Shape;
    import flash.events.Event;

    [SWF(width="200", height="100")]
    public class Test extends MovieClip {
        private var square: Shape = new Shape();

        public function Test() {
            square.graphics.beginFill(0xFF0000);
            square.graphics.drawRect(0, 0, 50, 50);
            square.graphics.endFill();
            addChild(square);

            addEventListener(Event.ENTER_FRAME, onEnterFrame);

            trace("Loaded test!");
        }

        private function onEnterFrame(event: Event): void {
            square.x = (square.x + 1) % 150;
        }
    }
}
