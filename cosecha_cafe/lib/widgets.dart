import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final fmtPesos = NumberFormat('\$ #,##0', 'es_CO');
final fmtKg = NumberFormat('#,##0.#', 'es_CO');

String iniciales(String nombre) {
  final partes = nombre.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  if (partes.length == 1) return partes.first[0].toUpperCase();
  return (partes[0][0] + partes[1][0]).toUpperCase();
}

String mayuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Hace aparecer a su hijo deslizándose hacia arriba con desvanecido.
class Aparecer extends StatefulWidget {
  final Widget child;
  final int retrasoMs;
  const Aparecer({super.key, required this.child, this.retrasoMs = 0});

  @override
  State<Aparecer> createState() => _AparecerState();
}

class _AparecerState extends State<Aparecer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.retrasoMs), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(_a),
          child: widget.child,
        ),
      );
}

/// Se encoge un poco al presionarlo, como un botón físico.
class Presionable extends StatefulWidget {
  final Widget child;
  const Presionable({super.key, required this.child});

  @override
  State<Presionable> createState() => _PresionableState();
}

class _PresionableState extends State<Presionable> {
  bool _abajo = false;

  void _poner(bool v) {
    if (_abajo != v) setState(() => _abajo = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _poner(true),
        onPointerUp: (_) => _poner(false),
        onPointerCancel: (_) => _poner(false),
        child: AnimatedScale(
          scale: _abajo ? 0.95 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// Número que cuenta animado hasta su valor.
class NumeroAnimado extends StatelessWidget {
  final double valor;
  final String Function(double) formato;
  final TextStyle? estilo;
  const NumeroAnimado({super.key, required this.valor, required this.formato, this.estilo});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: valor),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(formato(v), style: estilo, maxLines: 1),
      );
}

/// Tarjeta blanca redondeada con encabezado de ícono y título.
class Seccion extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String? subtitulo;
  final Widget child;
  final Widget? accion;
  final EdgeInsets relleno;
  const Seccion({
    super.key,
    required this.icono,
    required this.titulo,
    this.subtitulo,
    required this.child,
    this.accion,
    this.relleno = const EdgeInsets.fromLTRB(16, 16, 16, 16),
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: Padding(
        padding: relleno,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
              child: Icon(icono, color: cs.onPrimaryContainer, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo,
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                if (subtitulo != null)
                  Text(subtitulo!,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
            ?accion,
          ]),
          const SizedBox(height: 14),
          child,
        ]),
      ),
    );
  }
}

/// Avatar redondo con las iniciales del trabajador.
class AvatarTrabajador extends StatelessWidget {
  final String nombre;
  final Color color;
  final double radio;
  const AvatarTrabajador({super.key, required this.nombre, required this.color, this.radio = 16});

  @override
  Widget build(BuildContext context) => Container(
        width: radio * 2,
        height: radio * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [color.withValues(alpha: 0.75), color],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Text(
          iniciales(nombre),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: radio * 0.8),
        ),
      );
}

/// Etiqueta pequeña redondeada.
class Pildora extends StatelessWidget {
  final IconData icono;
  final String texto;
  final Color color;
  const Pildora({super.key, required this.icono, required this.texto, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, size: 14, color: color),
          const SizedBox(width: 4),
          Text(texto, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
      );
}
