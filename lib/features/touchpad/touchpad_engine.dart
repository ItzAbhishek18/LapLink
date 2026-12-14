import 'dart:math' as math;

/// Output of the gesture engine; the screen turns these into `mouse.*` commands.
sealed class PadAction {
  const PadAction();
}

class PadMove extends PadAction {
  final int dx, dy;
  const PadMove(this.dx, this.dy);
}

class PadClick extends PadAction {
  final String button; // left | right | middle
  const PadClick(this.button);
}

class PadScroll extends PadAction {
  final double dx, dy;
  const PadScroll(this.dx, this.dy);
}

class PadZoom extends PadAction {
  final double delta;
  const PadZoom(this.delta);
}

class PadDrag extends PadAction {
  final bool down;
  const PadDrag(this.down);
}

class _P {
  double x, y;
  final double sx, sy;
  final int t0;
  _P(this.x, this.y, this.t0) : sx = x, sy = y;
}

/// Turns raw pointer events into touchpad actions. Pure Dart so it can be unit-tested.
///
/// - one finger: move (with light acceleration); quick tap = left click
/// - tap, then touch again and move quickly = drag & drop (press, move, release)
/// - two fingers: scroll, or pinch = zoom; quick two-finger tap = right click
class TouchpadEngine {
  TouchpadEngine({
    this.sensitivity = 1.6,
    this.naturalScroll = false,
    this.tapToClick = true,
  });

  double sensitivity;
  bool naturalScroll;
  bool tapToClick;

  static const int tapMaxMs = 230;
  static const int dragGapMs = 320;
  static const double slop = 9;
  static const double scrollPxPerUnit = 22;
  static const double zoomPxPerUnit = 38;

  final Map<int, _P> _p = {};
  bool _moved = false,
      _dragging = false,
      _dragArmed = false,
      _twoFinger = false,
      _twoUsed = false;
  int _twoStart = 0, _lastTapUp = -100000;
  double _lastDist = 0, _scrollAccX = 0, _scrollAccY = 0, _zoomAcc = 0;
  double _remX = 0, _remY = 0;

  bool get isDragging => _dragging;

  List<PadAction> down(int id, double x, double y, int t) {
    _p[id] = _P(x, y, t);
    if (_p.length == 1) {
      _moved = false;
      _twoFinger = false;
      _twoUsed = false;
      _dragArmed = t - _lastTapUp <= dragGapMs;
    } else if (_p.length == 2) {
      _twoFinger = true;
      _twoStart = t;
      _twoUsed = false;
      _lastDist = _dist();
      _scrollAccX = _scrollAccY = _zoomAcc = 0;
    }
    return const [];
  }

  List<PadAction> move(int id, double x, double y, int t) {
    final p = _p[id];
    if (p == null) return const [];
    final dx = x - p.x, dy = y - p.y;
    p.x = x;
    p.y = y;
    final out = <PadAction>[];
    if (_p.length == 1 && !_twoFinger) {
      if (!_moved &&
          math.sqrt(math.pow(x - p.sx, 2) + math.pow(y - p.sy, 2)) > slop) {
        _moved = true;
        if (_dragArmed) {
          _dragging = true;
          out.add(const PadDrag(true));
        }
      }
      if (_moved) {
        final speed = math.sqrt(dx * dx + dy * dy);
        final gain = sensitivity * (1 + math.min(speed, 30) / 30);
        _remX += dx * gain;
        _remY += dy * gain;
        final ix = _remX.truncate(), iy = _remY.truncate();
        _remX -= ix;
        _remY -= iy;
        if (ix != 0 || iy != 0) out.add(PadMove(ix, iy));
      }
    } else if (_p.length == 2) {
      final ids = _p.values.toList();
      final avgDx = dx / 2, avgDy = dy / 2;
      final d = _dist();
      final dd = d - _lastDist;
      _lastDist = d;
      if (dd.abs() > (avgDx.abs() + avgDy.abs()) * 1.5 && dd.abs() > 0.5) {
        _zoomAcc += dd / zoomPxPerUnit;
        if (_zoomAcc.abs() >= 1) {
          final u = _zoomAcc.truncate();
          _zoomAcc -= u;
          out.add(PadZoom(u.toDouble()));
          _twoUsed = true;
        }
      } else {
        final sign = naturalScroll ? -1 : 1;
        _scrollAccX += avgDx * sign;
        _scrollAccY += avgDy * sign;
        final ux = (_scrollAccX / scrollPxPerUnit).truncate(),
            uy = (_scrollAccY / scrollPxPerUnit).truncate();
        if (ux != 0 || uy != 0) {
          _scrollAccX -= ux * scrollPxPerUnit;
          _scrollAccY -= uy * scrollPxPerUnit;
          // pointer moving down should scroll content down on the laptop (like a touchpad): dy>0 => positive scroll
          out.add(PadScroll(ux.toDouble(), -uy.toDouble()));
          _twoUsed = true;
        }
      }
      if (ids.isEmpty) return const [];
    }
    return out;
  }

  List<PadAction> up(int id, double x, double y, int t) {
    final p = _p.remove(id);
    if (p == null) return const [];
    final out = <PadAction>[];
    if (_twoFinger) {
      if (_p.isEmpty) {
        if (!_twoUsed && t - _twoStart <= tapMaxMs + 80)
          out.add(const PadClick('right'));
        _twoFinger = false;
        _lastTapUp = -100000;
      }
      return out;
    }
    if (_dragging) {
      _dragging = false;
      _lastTapUp = -100000;
      return const [PadDrag(false)];
    }
    if (!_moved && tapToClick && t - p.t0 <= tapMaxMs) {
      out.add(const PadClick('left'));
      _lastTapUp = t;
    } else {
      _lastTapUp = -100000;
    }
    _remX = _remY = 0;
    return out;
  }

  double _dist() {
    final v = _p.values.toList();
    if (v.length < 2) return 0;
    return math.sqrt(
      math.pow(v[0].x - v[1].x, 2) + math.pow(v[0].y - v[1].y, 2),
    );
  }
}
