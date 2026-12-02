import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'motion.dart';

/// Fondo con destellos suaves magenta/cian que derivan despacio (alfa bajo: la
/// pantalla sigue siendo ~80 % oscura). El grano ya lo pone `GrainOverlay` global.
class FxAmbient extends StatefulWidget {
  const FxAmbient({super.key, required this.child});

  final Widget child;

  @override
  State<FxAmbient> createState() => _FxAmbientState();
}

class _FxAmbientState extends State<FxAmbient>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) {
                    final v = Curves.easeInOut.transform(_c.value);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-1.1 + 0.5 * v, -1.1 + 0.3 * v),
                          radius: 0.9,
                          colors: [
                            Brand.punkMagenta.withValues(alpha: 0.09),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: Alignment(1.1 - 0.5 * v, 1.1 - 0.3 * v),
                            radius: 0.9,
                            colors: [
                              Brand.electricCyan.withValues(alpha: 0.08),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}
