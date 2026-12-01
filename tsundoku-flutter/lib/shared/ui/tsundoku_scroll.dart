/// Единая конфигурация и хелперы плавного скролла колёсиком мыши на базе
/// `package:flutter_smooth_wheel_scroll` + изоляция вложенного скролла
/// (`overscroll-behavior: contain`) и блокировка проваливания колеса сквозь оверлеи.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_smooth_wheel_scroll/flutter_smooth_wheel_scroll.dart';

export 'package:flutter_smooth_wheel_scroll/flutter_smooth_wheel_scroll.dart'
    show
        ScrollbarController,
        SmoothScrollController,
        SmoothWheelBinding,
        SmoothWheelBindingMixin,
        WheelMotion;

/// Множитель шага колеса мыши для всего приложения.
const double kTsundokuWheelScale = 1.00;

/// Кривая и длительность доводки колеса мыши для всего приложения.
/// Используем critically damped spring, чтобы серия тиков колеса
/// сохраняла текущую скорость без рывков на каждом retarget.
const WheelMotion kTsundokuWheelMotion = WheelMotion.spring(
  duration: Duration(milliseconds: 400),
  bounce: 0.0,
);

/// Защёлка края (`edgeCooldown`) для удержания остаточных тиков колеса внутри
/// вложенного скроллера при достижении границы `minScrollExtent` / `maxScrollExtent`.
const Duration kTsundokuEdgeCooldown = Duration(milliseconds: 400);

/// Глобальная защёлка, отслеживающая активный `edgeCooldown` вложенного скролла,
/// пока курсор находится над ним.
class _NestedEdgeCooldownRegistry {
  _NestedEdgeCooldownRegistry._();

  static DateTime? _lockedUntil;
  static Object? _activeOwner;

  static void arm(Object owner) {
    _activeOwner = owner;
    _lockedUntil = DateTime.now().add(kTsundokuEdgeCooldown);
  }

  static void clearIfOwner(Object owner) {
    if (identical(_activeOwner, owner)) {
      _activeOwner = null;
      _lockedUntil = null;
    }
  }

  static bool isLockedFor(Object? owner) {
    final until = _lockedUntil;
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _lockedUntil = null;
      _activeOwner = null;
      return false;
    }
    return owner == null || !identical(_activeOwner, owner);
  }
}

/// Контроллер плавного скролла на базе [SmoothScrollController].
/// При [containOverscroll] == true (по умолчанию) никогда не пробрасывает
/// остаточные тики колеса в родительский [Scrollable] при достижении границы.
class TsundokuSmoothScrollController extends SmoothScrollController {
  final bool containOverscroll;
  final bool _useAppMotion;

  TsundokuSmoothScrollController({
    super.initialScrollOffset,
    super.keepScrollOffset,
    super.debugLabel,
    super.onAttach,
    super.onDetach,
    WheelMotion? motion,
    this.containOverscroll = true,
  })  : _useAppMotion = motion == null,
        super(motion: motion ?? kTsundokuWheelMotion);

  @override
  WheelMotion get motion => _useAppMotion ? kTsundokuWheelMotion : super.motion;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    if (!containOverscroll) {
      return super.createScrollPosition(physics, context, oldPosition);
    }
    return _ContainedSmoothScrollPosition(
      controller: this,
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

class _ContainedSmoothScrollPosition extends ScrollPositionWithSingleContext {
  _ContainedSmoothScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  final TsundokuSmoothScrollController controller;

  @override
  void pointerScroll(double delta) {
    // Если сработал edgeCooldown вложенного списка под курсором, не двигаем внешний список.
    if (_NestedEdgeCooldownRegistry.isLockedFor(null) &&
        _hasNestedScrollableLock()) {
      return;
    }

    final motion = controller.motion;
    if (delta == 0.0 || _isInstant(motion)) {
      super.pointerScroll(delta);
      return;
    }

    final current = activity;
    final animating = current is _ContainedWheelMotionActivity;
    final base = animating ? current.target : pixels;
    final target = (base + delta).clamp(minScrollExtent, maxScrollExtent);

    if (animating ? target == current.target : target == pixels) {
      // На границе скролла намеренно гасим событие (overscroll-behavior: contain),
      // не передавая его родительским скроллерам.
      return;
    }

    if (animating) {
      current.retarget(target, motion);
    } else {
      beginActivity(
        _ContainedWheelMotionActivity(
          this,
          motion: motion,
          target: target,
          vsync: context.vsync,
        ),
      );
    }
    updateUserScrollDirection(
      delta > 0.0 ? ScrollDirection.reverse : ScrollDirection.forward,
    );
  }

  bool _hasNestedScrollableLock() {
    // Если наш собственный context находится внутри активного оверлея или
    // имеет потомка, выставившего edgeCooldown, не трогаем предка —
    // блокируем только когда этот скроллер является предком активного владельца.
    final owner = _NestedEdgeCooldownRegistry._activeOwner;
    if (owner is! BuildContext || !owner.mounted) return false;
    final selfCtx = context.notificationContext;
    if (selfCtx == null || !selfCtx.mounted) return false;
    if (identical(selfCtx, owner)) return false;
    final selfRo = selfCtx.findRenderObject();
    final ownerRo = owner.findRenderObject();
    if (selfRo == null || ownerRo == null) return false;
    for (RenderObject? n = ownerRo; n != null; n = n.parent) {
      if (identical(n, selfRo)) return true;
    }
    return false;
  }

  @override
  void correctBy(double correction) {
    super.correctBy(correction);
    final current = activity;
    if (current is _ContainedWheelMotionActivity) current.shift(correction);
  }

  static bool _isInstant(WheelMotion motion) => switch (motion) {
        SpringWheelMotion(:final duration) => duration == Duration.zero,
        CurveWheelMotion(:final duration) => duration == Duration.zero,
        LerpWheelMotion(:final timeConstant) => timeConstant == Duration.zero,
      };
}

class _ContainedWheelMotionActivity extends ScrollActivity {
  _ContainedWheelMotionActivity(
    ScrollPositionWithSingleContext super.delegate, {
    required WheelMotion motion,
    required double target,
    required TickerProvider vsync,
  })  : _motion = motion,
        _follower = _ContainedFollower.of(
          motion,
          x: delegate.pixels,
          v: 0.0,
          target: target,
        ) {
    _ticker = vsync.createTicker(_tick)..start();
  }

  ScrollMetrics get metrics => delegate as ScrollMetrics;

  late final Ticker _ticker;
  WheelMotion _motion;
  _ContainedFollower _follower;
  Duration _last = Duration.zero;

  double get target => _follower.target;

  void retarget(double target, WheelMotion motion) {
    _motion = motion;
    _follower = _ContainedFollower.of(
      motion,
      x: _follower.x,
      v: _follower.v,
      target: target,
    );
  }

  void shift(double delta) => _follower.shift(delta);

  @override
  void applyNewDimensions() {
    final clamped = target.clamp(
      metrics.minScrollExtent,
      metrics.maxScrollExtent,
    );
    if (clamped != target) retarget(clamped, _motion);
  }

  void _tick(Duration elapsed) {
    final rawDt =
        (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    // Cap dt on a single dropped frame so the picture glides rather than leaping.
    final dt = rawDt.clamp(0.0, 0.025);

    final done = _follower.advance(dt);
    final x = _follower.x;
    final clamped = x.clamp(metrics.minScrollExtent, metrics.maxScrollExtent);
    final overscroll = delegate.setPixels(clamped);

    if (clamped != x || overscroll != 0.0) {
      delegate.goIdle();
    } else if (done) {
      delegate.goBallistic(0.0);
    }
  }

  @override
  bool get shouldIgnorePointer => false;

  @override
  bool get isScrolling => true;

  @override
  double get velocity => _follower.v;

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

sealed class _ContainedFollower {
  _ContainedFollower({required this.x, required this.v, required this.target});

  factory _ContainedFollower.of(
    WheelMotion motion, {
    required double x,
    required double v,
    required double target,
  }) =>
      switch (motion) {
        SpringWheelMotion() =>
          _ContainedSpringFollower(motion, x: x, v: v, target: target),
        CurveWheelMotion() =>
          _ContainedCurveFollower(motion, x: x, v: v, target: target),
        LerpWheelMotion() =>
          _ContainedLerpFollower(motion, x: x, v: v, target: target),
      };

  static const tolerance = Tolerance(distance: 0.2, velocity: 4.0);

  double x;
  double v;
  double target;

  @mustCallSuper
  void shift(double delta) {
    x += delta;
    target += delta;
  }

  bool advance(double dt) {
    final done = step(dt);
    if (done) {
      x = target;
      v = 0.0;
    }
    return done;
  }

  bool step(double dt);
}

class _ContainedSpringFollower extends _ContainedFollower {
  _ContainedSpringFollower(
    SpringWheelMotion motion, {
    required super.x,
    required super.v,
    required super.target,
  }) : _simulation = SpringSimulation(
          SpringDescription.withDurationAndBounce(
            duration: motion.duration,
            bounce: motion.bounce,
          ),
          x,
          target,
          v,
          tolerance: _ContainedFollower.tolerance,
        );

  final SpringSimulation _simulation;
  double _t = 0.0;
  double _offset = 0.0;

  @override
  void shift(double delta) {
    super.shift(delta);
    _offset += delta;
  }

  @override
  bool step(double dt) {
    _t += dt;
    x = _offset + _simulation.x(_t);
    v = _simulation.dx(_t);
    return _simulation.isDone(_t);
  }
}

class _ContainedCurveFollower extends _ContainedFollower {
  _ContainedCurveFollower(
    this.motion, {
    required super.x,
    required super.v,
    required super.target,
  }) : _from = x;

  final CurveWheelMotion motion;
  double _from;
  double _t = 0.0;

  @override
  void shift(double delta) {
    super.shift(delta);
    _from += delta;
  }

  @override
  bool step(double dt) {
    _t += dt;
    final seconds =
        motion.duration.inMicroseconds / Duration.microsecondsPerSecond;
    final progress = (_t / seconds).clamp(0.0, 1.0);
    final next = _from + (target - _from) * motion.curve.transform(progress);
    v = dt > 0.0 ? (next - x) / dt : v;
    x = next;
    return progress == 1.0;
  }
}

class _ContainedLerpFollower extends _ContainedFollower {
  _ContainedLerpFollower(
    this.motion, {
    required super.x,
    required super.v,
    required super.target,
  });

  final LerpWheelMotion motion;

  @override
  bool step(double dt) {
    final tau =
        motion.timeConstant.inMicroseconds / Duration.microsecondsPerSecond;
    final next = x + (target - x) * (1 - math.exp(-dt / tau));
    v = dt > 0.0 ? (next - x) / dt : v;
    x = next;
    return (target - x).abs() < _ContainedFollower.tolerance.distance;
  }
}

/// Создаёт [TsundokuSmoothScrollController] (наследник [SmoothScrollController])
/// с единой конфигурацией приложения и изоляцией overscroll по умолчанию.
SmoothScrollController createTsundokuScrollController({
  double initialScrollOffset = 0.0,
  bool keepScrollOffset = true,
  String? debugLabel,
  bool containOverscroll = true,
}) {
  return TsundokuSmoothScrollController(
    initialScrollOffset: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    debugLabel: debugLabel,
    containOverscroll: containOverscroll,
  );
}

/// Оверлейный барьер для [TsundokuModal], [TsundokuPopoverMenu], [ContextMenu]
/// и [EditMediaWorkspace]: безусловно регистрируется в [pointerSignalResolver]
/// для любого [PointerScrollEvent], не давая событиям колеса мыши проваливаться
/// на фоновую страницу (при этом вложенный в модалку скроллер сработает первым,
/// так как он ниже в дереве и регистрируется раньше).
class TsundokuScrollBarrier extends StatelessWidget {
  final Widget child;
  final HitTestBehavior behavior;

  const TsundokuScrollBarrier({
    super.key,
    required this.child,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: behavior,
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          GestureBinding.instance.pointerSignalResolver.register(
            event,
            (_) {},
          );
        }
      },
      child: child,
    );
  }
}

/// Реализует CSS `overscroll-behavior: contain` для вложенного вертикального скроллера:
/// пока курсор над внутренним скроллером, ВСЕ вертикальные события колеса
/// принадлежат только ему (гасятся на `minScrollExtent`/`maxScrollExtent` через
/// [pointerSignalResolver] + удерживают 400 мс `edgeCooldown`).
class TsundokuScrollContain extends StatefulWidget {
  final Widget child;
  final Axis scrollDirection;

  const TsundokuScrollContain({
    super.key,
    required this.child,
    this.scrollDirection = Axis.vertical,
  });

  @override
  State<TsundokuScrollContain> createState() => _TsundokuScrollContainState();
}

class _TsundokuScrollContainState extends State<TsundokuScrollContain> {
  @override
  void dispose() {
    _NestedEdgeCooldownRegistry.clearIfOwner(context);
    super.dispose();
  }

  bool _matchesAxis(PointerScrollEvent event) {
    final dx = event.scrollDelta.dx.abs();
    final dy = event.scrollDelta.dy.abs();
    if (widget.scrollDirection == Axis.vertical) {
      return dy > 0 && dy >= dx;
    }
    return dx > 0 && dx > dy;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onExit: (_) => _NestedEdgeCooldownRegistry.clearIfOwner(context),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && _matchesAxis(event)) {
            _NestedEdgeCooldownRegistry.arm(context);
            GestureBinding.instance.pointerSignalResolver.register(
              event,
              (_) {},
            );
          }
        },
        child: widget.child,
      ),
    );
  }
}

/// Оборачивает поддерево в [PrimaryScrollController] с [SmoothScrollController],
/// чтобы верхнеуровневый скроллер без явного `controller` получил плавный
/// скролл колёсиком на всех платформах (включая Linux/Windows/macOS/Web).
class TsundokuSmoothScrollScope extends StatefulWidget {
  final Widget child;
  final Axis scrollDirection;
  final String? debugLabel;
  final bool containOverscroll;

  const TsundokuSmoothScrollScope({
    super.key,
    required this.child,
    this.scrollDirection = Axis.vertical,
    this.debugLabel,
    this.containOverscroll = true,
  });

  @override
  State<TsundokuSmoothScrollScope> createState() =>
      _TsundokuSmoothScrollScopeState();
}

class _TsundokuSmoothScrollScopeState extends State<TsundokuSmoothScrollScope> {
  late final SmoothScrollController _controller =
      createTsundokuScrollController(
    debugLabel: widget.debugLabel,
    containOverscroll: widget.containOverscroll,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scoped = PrimaryScrollController(
      controller: _controller,
      scrollDirection: widget.scrollDirection,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: widget.child,
    );
    if (!widget.containOverscroll) return scoped;
    return TsundokuScrollContain(
      scrollDirection: widget.scrollDirection,
      child: scoped,
    );
  }
}

/// Drop-in замена вертикального [SingleChildScrollView] со встроенным
/// [SmoothScrollController] (если внешний [controller] не передан) и поддержкой
/// `overscroll-behavior: contain`.
class TsundokuSmoothScrollView extends StatefulWidget {
  final Widget child;
  final Axis scrollDirection;
  final bool reverse;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;
  final Clip clipBehavior;
  final SmoothScrollController? controller;
  final String? debugLabel;
  final bool containOverscroll;

  const TsundokuSmoothScrollView({
    super.key,
    required this.child,
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
    this.padding,
    this.physics,
    this.clipBehavior = Clip.hardEdge,
    this.controller,
    this.debugLabel,
    this.containOverscroll = true,
  });

  @override
  State<TsundokuSmoothScrollView> createState() =>
      _TsundokuSmoothScrollViewState();
}

class _TsundokuSmoothScrollViewState extends State<TsundokuSmoothScrollView> {
  SmoothScrollController? _ownedController;

  SmoothScrollController get _effectiveController =>
      widget.controller ??
      (_ownedController ??= createTsundokuScrollController(
        debugLabel: widget.debugLabel,
        containOverscroll: widget.containOverscroll,
      ));

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scrollView = SingleChildScrollView(
      scrollDirection: widget.scrollDirection,
      reverse: widget.reverse,
      padding: widget.padding,
      physics: widget.physics,
      clipBehavior: widget.clipBehavior,
      controller: _effectiveController,
      child: widget.child,
    );
    if (!widget.containOverscroll) return scrollView;
    return TsundokuScrollContain(
      scrollDirection: widget.scrollDirection,
      child: scrollView,
    );
  }
}
