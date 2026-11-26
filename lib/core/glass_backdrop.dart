import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Shares one decoded, pre-blurred wallpaper across all visible glass cards.
/// Cards paint a crop at their screen position instead of filtering the scene
/// below them. Overlapping navigation and recycled list rows cannot change it.
class GlassBackdrop extends StatefulWidget {
  const GlassBackdrop({
    super.key,
    required this.child,
    this.image,
    this.color,
    this.gradient,
    this.shade = 0,
    this.lighten = 0,
  });

  final Widget child;
  final ImageProvider? image;
  final Color? color;
  final Gradient? gradient;
  final double shade, lighten;

  static Widget? surface(BuildContext context) {
    final data = context
        .dependOnInheritedWidgetOfExactType<_GlassBackdropScope>()
        ?.data;
    if (data == null ||
        (data.image == null && data.color == null && data.gradient == null)) {
      return null;
    }
    return _WallpaperCrop(
      data: data,
      scroll: Scrollable.maybeOf(context)?.position,
    );
  }

  /// Opaque modal sheets have their own surface, rather than the page wallpaper.
  static Widget exclude({required Widget child}) =>
      _GlassBackdropScope(data: null, child: child);

  @override
  State<GlassBackdrop> createState() => _GlassBackdropState();
}

class _GlassBackdropState extends State<GlassBackdrop> {
  final _viewport = GlobalKey();
  ImageStream? _stream;
  ImageInfo? _image;
  late final _listener = ImageStreamListener(
    (image, synchronous) {
      final previous = _image;
      _image = image;
      previous?.dispose();
      if (!synchronous && mounted) setState(() {});
    },
    onError: (Object error, StackTrace? stack) {
      // Keep the previous prepared image while a replacement is unavailable.
      // Never fall back to an unblurred image on an already visible card.
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(GlassBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _resolve();
  }

  void _resolve() {
    final next = widget.image?.resolve(createLocalImageConfiguration(context));
    if (next?.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = next;
    if (next == null) {
      _image?.dispose();
      _image = null;
    } else {
      next.addListener(_listener);
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    key: _viewport,
    child: _GlassBackdropScope(
      data: _GlassBackdropData(
        viewport: _viewport,
        image: _image,
        color: widget.color,
        gradient: widget.gradient,
        shade: widget.shade,
        lighten: widget.lighten,
      ),
      child: widget.child,
    ),
  );
}

class _GlassBackdropData {
  const _GlassBackdropData({
    required this.viewport,
    required this.image,
    required this.color,
    required this.gradient,
    required this.shade,
    required this.lighten,
  });

  final GlobalKey viewport;
  final ImageInfo? image;
  final Color? color;
  final Gradient? gradient;
  final double shade, lighten;
}

class _GlassBackdropScope extends InheritedWidget {
  const _GlassBackdropScope({required this.data, required super.child});
  final _GlassBackdropData? data;

  @override
  bool updateShouldNotify(_GlassBackdropScope oldWidget) =>
      data?.image != oldWidget.data?.image ||
      data?.color != oldWidget.data?.color ||
      data?.gradient != oldWidget.data?.gradient ||
      data?.shade != oldWidget.data?.shade ||
      data?.lighten != oldWidget.data?.lighten;
}

class _WallpaperCrop extends LeafRenderObjectWidget {
  const _WallpaperCrop({required this.data, this.scroll});
  final _GlassBackdropData data;
  final Listenable? scroll;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWallpaperCrop(data, scroll);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderWallpaperCrop renderObject,
  ) => renderObject.update(data, scroll);
}

class _RenderWallpaperCrop extends RenderBox {
  _RenderWallpaperCrop(this._data, this._scroll);
  _GlassBackdropData _data;
  Listenable? _scroll;

  void update(_GlassBackdropData data, Listenable? scroll) {
    if (_scroll != scroll && attached) {
      _scroll?.removeListener(markNeedsPaint);
      scroll?.addListener(markNeedsPaint);
    }
    _scroll = scroll;
    _data = data;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _scroll?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() => size = computeDryLayout(constraints);

  @override
  void paint(PaintingContext context, Offset offset) {
    final viewport = _data.viewport.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final origin = localToGlobal(Offset.zero, ancestor: viewport);
    final rect = (offset - origin) & viewport.size;
    final canvas = context.canvas;
    canvas.save();
    canvas.clipRect(offset & size);
    if (_data.color case final color?) {
      canvas.drawRect(rect, Paint()..color = color);
    }
    if (_data.gradient case final gradient?) {
      canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
    }
    if (_data.image case final image?) {
      paintImage(
        canvas: canvas,
        rect: rect,
        image: image.image,
        scale: image.scale,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
      );
    }
    canvas.drawRect(
      rect,
      Paint()..color = Colors.black.withValues(alpha: _data.shade),
    );
    if (_data.lighten > 0) {
      canvas.drawRect(
        rect,
        Paint()..color = Colors.white.withValues(alpha: _data.lighten),
      );
    }
    canvas.drawRect(
      rect,
      Paint()..shader = wallpaperFalloff.createShader(rect),
    );
    canvas.restore();
  }
}

/// Shared with the photograph itself so a card's crop has the same bottom veil.
const wallpaperFalloff = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Colors.transparent, Colors.transparent, Color(0x19060a1b)],
  stops: [0, .65, 1],
);
