import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'motion.dart';

/// Imagen de la moneda (ficha) de Skip.
class SkipCoin extends StatelessWidget {
  const SkipCoin({super.key, this.size = 24});

  static const asset = 'assets/images/skip_token.png';
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    width: size,
    height: size,
    excludeFromSemantics: true,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, e, _) {
      debugPrint('Skip coin asset failed: $e');
      return Icon(Icons.skip_next, size: size, color: Brand.punkMagenta);
    },
  );
}

/// Contador de fichas de Skip: moneda + cantidad (y gastadas si [showUsed]).
/// Al cambiar la cantidad la moneda gira/salta y aparece un "+1" / "−1" flotante.
class SkipCoins extends StatefulWidget {
  const SkipCoins({
    super.key,
    required this.count,
    required this.used,
    this.size = 24,
    this.showUsed = false,
  });

  final int count;
  final int used;
  final double size;
  final bool showUsed;

  @override
  State<SkipCoins> createState() => _SkipCoinsState();
}

class _SkipCoinsState extends State<SkipCoins>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  int _delta = 0;

  @override
  void didUpdateWidget(SkipCoins old) {
    super.didUpdateWidget(old);
    final d = widget.count - old.count;
    if (d == 0) return;
    _delta = d;
    if (reduceMotion(context)) return;
    unawaited(_anim.forward(from: 0));
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gained = _delta > 0;
    final deltaColor = gained ? Brand.neonYellow : Brand.punkMagenta;
    final label =
        'Fichas de skip: ${widget.count}'
        '${widget.showUsed ? ', usadas ${widget.used}' : ''}';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final t = _anim.value;
          final running = _anim.isAnimating;
          // Salto + giro de la moneda durante el primer tercio.
          final pop = running && t < 0.35 ? (t / 0.35) : 1.0;
          final scale = running
              ? 1 + 0.5 * (1 - pop) * (gained ? 1 : -0.4)
              : 1.0;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..scaleByDouble(scale, scale, 1, 1)
                      ..rotateZ(running ? (1 - pop) * 6.283 : 0),
                    child: SkipCoin(size: widget.size),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '×${widget.count}',
                    style: TextStyle(
                      fontFamily: Brand.fontHeading,
                      fontWeight: FontWeight.w900,
                      fontSize: widget.size * 0.62,
                      color: running ? deltaColor : Brand.white,
                    ),
                  ),
                  if (widget.showUsed) ...[
                    const SizedBox(width: 8),
                    Text(
                      'usadas: ${widget.used}',
                      style: TextStyle(
                        color: Brand.textSecondary,
                        fontSize: widget.size * 0.45,
                      ),
                    ),
                  ],
                ],
              ),
              if (running)
                Positioned(
                  left: widget.size * 0.6,
                  top: -widget.size * (0.2 + 0.9 * t),
                  child: Opacity(
                    opacity: (1 - t).clamp(0.0, 1.0),
                    child: Text(
                      gained ? '+$_delta' : '−${-_delta}',
                      style: TextStyle(
                        fontFamily: Brand.fontHeading,
                        fontWeight: FontWeight.w900,
                        fontSize: widget.size * 0.7,
                        color: deltaColor,
                        shadows: Brand.glow(deltaColor, strength: 0.6)
                            .map(
                              (b) => Shadow(
                                color: b.color,
                                blurRadius: b.blurRadius,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
