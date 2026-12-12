import Toybox.Lang;
import Toybox.WatchUi;

// Raw input delegate instead of BehaviorDelegate: BehaviorDelegate maps
// swipe gestures to onNextPage/onPreviousPage on touch devices, and that
// mapping fires when the finger lifts a drag — producing a half-screen
// page jump at the end of every touch scroll. InputDelegate delivers raw
// key/touch events with no behavior mapping, so the drag stream is the
// only source of touch scrolling.
class LosungDelegate extends WatchUi.InputDelegate {

    private var _view as LosungView or Null;
    private var _lastDragY as Number;
    private var _dragging as Boolean;
    private var _pendingDelta as Number;

    function initialize() {
        InputDelegate.initialize();
        _view = null;
        _lastDragY = 0;
        _dragging = false;
        _pendingDelta = 0;
    }

    function bind(view as LosungView) as Void {
        _view = view;
    }

    // Physical buttons scroll; everything else (BACK etc.) returns false
    // so the system keeps its default behavior.
    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var key = evt.getKey();
        if (key == WatchUi.KEY_UP) { return page(-1); }
        if (key == WatchUi.KEY_DOWN) { return page(1); }
        if (key == WatchUi.KEY_ENTER) { return page(1); }
        return false;
    }

    // Pixel-accurate touch scrolling: track finger Y between drag events
    // and shift the text by the same delta the finger moved. Each delta is
    // deferred by one event, and the final one is dropped on release: near
    // lift-off the sensor can report a jittered coordinate once the contact
    // area collapses. Rolling back more than that moved the view visibly
    // against the drag direction — never do that.
    function onDrag(evt as WatchUi.DragEvent) as Boolean {
        var coords = evt.getCoordinates();
        var y = coords[1] as Number;
        var type = evt.getType();
        if (type == WatchUi.DRAG_TYPE_START) {
            _lastDragY = y;
            _pendingDelta = 0;
            _dragging = true;
            return true;
        }
        if (type == WatchUi.DRAG_TYPE_CONTINUE && _dragging) {
            var delta = _lastDragY - y;
            _lastDragY = y;
            if (_view != null && _pendingDelta != 0) {
                _view.scrollByPx(_pendingDelta);
            }
            _pendingDelta = delta;
            return true;
        }
        if (type == WatchUi.DRAG_TYPE_STOP) {
            _pendingDelta = 0;
            _dragging = false;
            return true;
        }
        return false;
    }

    // Consume swipes so they don't double-scroll on top of the drag stream.
    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        return true;
    }

    // Replacement for the touch-tap behavior Select previously provided.
    // Only a genuine tap pages forward — a drag ends in CLICK_TYPE_RELEASE
    // or CLICK_TYPE_CANCEL and must not scroll.
    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        if (evt.getType() == WatchUi.CLICK_TYPE_TAP) {
            return page(1);
        }
        return true;
    }

    // Consume long-press so it cannot open the system action menu mid-read.
    function onHold(evt as WatchUi.ClickEvent) as Boolean {
        return true;
    }

    private function page(direction as Number) as Boolean {
        if (_view != null) {
            _view.pageScroll(direction);
        }
        return true;
    }
}
