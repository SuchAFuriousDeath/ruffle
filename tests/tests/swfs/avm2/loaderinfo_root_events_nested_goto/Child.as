package {
    import flash.display.MovieClip;

    public class Child extends MovieClip {
        public function Child() {
            addFrameScript(1, frame2);
        }

        private function frame2():void {
            trace("child frame2 script");
        }
    }
}
