package {
    import flash.display.MovieClip;
    import flash.events.Event;
    import flash.events.ProgressEvent;

    // The root's frame 1 script listens to the root LoaderInfo's events and
    // then calls gotoAndStop() on a timeline clip, first while the clip is off
    // the display list and then while it's on the stage. This shows whether
    // the LoaderInfo events are dispatched during these gotos or only after
    // the frame script has returned.
    public class Test extends MovieClip {
        private var frames:int = 0;

        public function Test() {
            addFrameScript(0, frame1);
            addEventListener(Event.ENTER_FRAME, onEnterFrame);
            addEventListener(Event.EXIT_FRAME, onExitFrame);
        }

        private function frame1():void {
            stop();
            trace("frame1 start");
            loaderInfo.addEventListener(Event.INIT, onLoaderInfoEvent);
            loaderInfo.addEventListener(ProgressEvent.PROGRESS, onLoaderInfoEvent);
            loaderInfo.addEventListener(Event.COMPLETE, onLoaderInfoEvent);

            var orphan:Child = new Child();
            orphan.gotoAndStop(2);
            trace("after orphan goto");

            var child:Child = new Child();
            stage.addChild(child);
            child.gotoAndStop(2);
            trace("after stage goto");

            trace("frame1 end");
        }

        private function onLoaderInfoEvent(e:Event):void {
            var progress:ProgressEvent = e as ProgressEvent;

            if (progress) {
                trace("loaderInfo progress, fully loaded: " + (progress.bytesLoaded == progress.bytesTotal));
            } else {
                trace("loaderInfo " + e.type);
            }
        }

        private function onEnterFrame(e:Event):void {
            frames++;

            if (frames > 2) {
                removeEventListener(Event.ENTER_FRAME, onEnterFrame);
                removeEventListener(Event.EXIT_FRAME, onExitFrame);
                trace("Done");
                return;
            }

            trace("enterFrame");
        }

        private function onExitFrame(e:Event):void {
            trace("exitFrame");
        }
    }
}
