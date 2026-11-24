import 'dart:io' show exit;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import 'datos.dart';
import 'exportar.dart';
import 'graficas.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');
  final datos = Datos();
  await datos.cargar();
  runApp(CosechaApp(datos: datos));
}

double? leerNumero(String texto) => double.tryParse(texto.trim().replaceAll('.', '').replaceAll(',', '.'));
double? leerKilos(String texto) => double.tryParse(texto.trim().replaceAll(',', '.'));

/// Versión visible en la app (debe coincidir con `version:` en pubspec.yaml).
const versionApp = '1.5.0';

const verdeOscuro = Color(0xFF1B5E20);
const verde = Color(0xFF2E7D32);
const verdeClaro = Color(0xFF66BB6A);

ThemeData _tema(Brightness brillo) {
  final cs = ColorScheme.fromSeed(seedColor: verde, brightness: brillo);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: brillo == Brightness.light ? const Color(0xFFF2F6F1) : cs.surface,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cs.surfaceContainerHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: cs.primary, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}

class CosechaApp extends StatelessWidget {
  final Datos datos;
  const CosechaApp({super.key, required this.datos});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cosecha de Café',
      debugShowCheckedModeBanner: false,
      theme: _tema(Brightness.light),
      darkTheme: _tema(Brightness.dark),
      home: PantallaPrincipal(datos: datos),
    );
  }
}

class PantallaPrincipal extends StatefulWidget {
  final Datos datos;
  const PantallaPrincipal({super.key, required this.datos});

  @override
  State<PantallaPrincipal> createState() => _PantallaPrincipalState();
}

class _PantallaPrincipalState extends State<PantallaPrincipal> {
  DateTime lunes = lunesDe(DateTime.now());
  int _direccion = 1;

  Datos get datos => widget.datos;
  ColorScheme get cs => Theme.of(context).colorScheme;

  void _irASemana(DateTime nuevoLunes) {
    if (nuevoLunes == lunes) return;
    HapticFeedback.selectionClick();
    setState(() {
      _direccion = nuevoLunes.isBefore(lunes) ? -1 : 1;
      lunes = nuevoLunes;
    });
  }

  void _cambiarSemana(int semanas) => _irASemana(DateTime(lunes.year, lunes.month, lunes.day + 7 * semanas));

  Future<void> _elegirFecha() async {
    final elegido = await showDatePicker(
      context: context,
      initialDate: lunes,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Elija un día de la semana',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (elegido != null) _irASemana(lunesDe(elegido));
  }

  void _avisar(IconData icono, String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 2),
        content: Row(children: [
          Icon(icono, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(child: Text(texto)),
        ]),
      ));
  }

  // ======================= Diálogos =======================

  Future<void> _dialogoTrabajador({Trabajador? t}) async {
    final nombreCtrl = TextEditingController(text: t?.nombre ?? '');
    final cedulaCtrl = TextEditingController(text: t?.cedula ?? '');
    final formKey = GlobalKey<FormState>();

    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(t == null ? Icons.person_add_alt_1_rounded : Icons.manage_accounts_rounded, size: 36),
        title: Text(t == null ? 'Nuevo trabajador' : 'Editar trabajador'),
        content: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: nombreCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre completo', prefixIcon: Icon(Icons.person_rounded)),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Escriba el nombre' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: cedulaCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Cédula', prefixIcon: Icon(Icons.badge_rounded)),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Escriba la cédula';
                if (datos.cedulaExiste(lunes, v.trim(), exceptoId: t?.id)) {
                  return 'Esa cédula ya está en esta semana';
                }
                return null;
              },
            ),
          ]),
        ),
        actions: [
          if (t != null)
            IconButton(
              tooltip: 'Eliminar trabajador',
              onPressed: () async {
                final borrar = await _confirmar(Icons.delete_forever_rounded, '¿Eliminar a ${t.nombre}?',
                    'Se borrarán también todos sus pesos registrados.');
                if (borrar && ctx.mounted) {
                  datos.eliminarTrabajador(lunes, t);
                  Navigator.pop(ctx, false);
                  _avisar(Icons.delete_rounded, '${t.nombre} fue eliminado');
                }
              },
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton.icon(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            icon: const Icon(Icons.check_rounded),
            label: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (guardar == true) {
      final nombre = nombreCtrl.text.trim();
      final cedula = cedulaCtrl.text.trim();
      if (t == null) {
        datos.agregarTrabajador(lunes, nombre, cedula);
        _avisar(Icons.how_to_reg_rounded, '$nombre fue agregado');
      } else {
        datos.editarTrabajador(t, nombre, cedula);
        _avisar(Icons.check_circle_rounded, 'Datos actualizados');
      }
    }
  }

  Future<void> _dialogoPrecio() async {
    final actual = datos.precioSemana(lunes);
    final ctrl = TextEditingController(text: actual > 0 ? actual.toStringAsFixed(0) : '');
    final precio = await showDialog<double>(
      context: context,
      builder: (ctx) {
        void aceptar() {
          final v = leerNumero(ctrl.text);
          if (v != null && v >= 0) Navigator.pop(ctx, v);
        }

        return AlertDialog(
          icon: const Icon(Icons.price_change_rounded, size: 36),
          title: const Text('Precio por kilo'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Pildora(icono: Icons.date_range_rounded, texto: _textoSemana(), color: verde),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                prefixText: '\$ ',
                suffixText: 'COP/kg',
                hintText: '0',
              ),
              onSubmitted: (_) => aceptar(),
            ),
            const SizedBox(height: 8),
            Text('Pesos colombianos que se pagan por cada kilo',
                textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodySmall),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton.icon(onPressed: aceptar, icon: const Icon(Icons.check_rounded), label: const Text('Guardar')),
          ],
        );
      },
    );
    if (precio != null) {
      datos.ponerPrecio(lunes, precio);
      _avisar(Icons.payments_rounded, 'Precio: ${fmtPesos.format(precio)} por kilo');
    }
  }

  Future<void> _dialogoPeso(Trabajador t, int indice, DateTime dia) async {
    final actual = datos.peso(t, dia);
    final ctrl = TextEditingController(text: actual == null ? '' : fmtKg.format(actual).replaceAll('.', ''));
    final resultado = await showDialog<String>(
      context: context,
      builder: (ctx) {
        void aceptar() => Navigator.pop(ctx, ctrl.text);
        return AlertDialog(
          icon: AvatarTrabajador(nombre: t.nombre, color: colorDe(indice), radio: 26),
          title: Text(t.nombre),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Pildora(
              icono: Icons.event_rounded,
              texto: mayuscula(DateFormat("EEEE d 'de' MMMM", 'es').format(dia)),
              color: colorDe(indice),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: const InputDecoration(
                hintText: '0',
                suffixText: 'kg',
                prefixIcon: Icon(Icons.scale_rounded),
              ),
              onSubmitted: (_) => aceptar(),
            ),
            const SizedBox(height: 8),
            Text('Kilos de café cogidos ese día', style: Theme.of(ctx).textTheme.bodySmall),
          ]),
          actions: [
            if (actual != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, ''),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Borrar'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton.icon(onPressed: aceptar, icon: const Icon(Icons.check_rounded), label: const Text('Guardar')),
          ],
        );
      },
    );
    if (resultado == null) return;
    HapticFeedback.lightImpact();
    datos.ponerPeso(t, dia, resultado.trim().isEmpty ? null : leerKilos(resultado));
  }

  Future<bool> _confirmar(IconData icono, String titulo, String mensaje) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(icono, size: 36),
        title: Text(titulo),
        content: Text(mensaje, textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí')),
        ],
      ),
    );
    return r ?? false;
  }

  Future<void> _salir() async {
    if (!await _confirmar(Icons.logout_rounded, 'Salir', '¿Desea salir de la aplicación?')) return;
    if (kIsWeb) {
      _avisar(Icons.info_rounded, 'Para salir, cierre la pestaña o deslice la app hacia arriba.');
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      SystemNavigator.pop();
    } else {
      exit(0);
    }
  }

  String _textoSemana() {
    final dom = DateTime(lunes.year, lunes.month, lunes.day + 6);
    final f = DateFormat("d 'de' MMM", 'es');
    return '${f.format(lunes)} al ${f.format(dom)} ${dom.year}';
  }

  /// Transición de deslizamiento cuando cambia la semana.
  Widget _transicionSemana(Widget child, Animation<double> a) {
    final entra = child.key == ValueKey(lunes);
    final dx = (entra ? 1 : -1) * _direccion * 0.25;
    final curva = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curva,
      child: SlideTransition(
        position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(curva),
        child: child,
      ),
    );
  }

  Widget _cambioDeSemana(Widget hijo) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        transitionBuilder: _transicionSemana,
        layoutBuilder: (actual, anteriores) => Stack(
          alignment: Alignment.topCenter,
          children: [...anteriores, ?actual],
        ),
        child: KeyedSubtree(key: ValueKey(lunes), child: hijo),
      );

  // ======================= Pantalla =======================

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: datos,
      builder: (context, _) {
        final precio = datos.precioSemana(lunes);
        final totalKg = datos.kilosTotalesSemana(lunes);

        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _encabezado()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
                sliver: SliverList.list(children: [
                  Aparecer(retrasoMs: 100, child: _botonesPrincipales(precio)),
                  const SizedBox(height: 14),
                  Aparecer(retrasoMs: 200, child: _indicadores(totalKg, precio)),
                  const SizedBox(height: 14),
                  Aparecer(
                    retrasoMs: 300,
                    child: Seccion(
                      icono: Icons.table_chart_rounded,
                      titulo: 'Pesos de la semana',
                      subtitulo: 'Toque una casilla para escribir los kilos',
                      relleno: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      accion: _botonExcel(),
                      child: _cambioDeSemana(_contenidoTabla(precio)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Aparecer(
                    retrasoMs: 400,
                    child: Seccion(
                      icono: Icons.show_chart_rounded,
                      titulo: 'Todos los trabajadores',
                      subtitulo: 'Kilos de café cogidos por día',
                      child: GraficaTodos(datos: datos, lunes: lunes),
                    ),
                  ),
                  if (datos.trabajadoresDe(lunes).isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Aparecer(
                      retrasoMs: 500,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 6, bottom: 10),
                        child: Row(children: [
                          Icon(Icons.bar_chart_rounded, color: cs.primary),
                          const SizedBox(width: 8),
                          Text('Gráfica de cada trabajador',
                              style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                    LayoutBuilder(builder: (context, c) {
                      final columnas = c.maxWidth > 900 ? 3 : (c.maxWidth > 600 ? 2 : 1);
                      final ancho = (c.maxWidth - 12 * (columnas - 1)) / columnas;
                      return Wrap(spacing: 12, runSpacing: 12, children: [
                        for (var i = 0; i < datos.trabajadoresDe(lunes).length; i++)
                          SizedBox(
                            width: ancho,
                            child: Aparecer(
                              retrasoMs: 550 + 80 * i,
                              child: GraficaTrabajador(
                                datos: datos,
                                lunes: lunes,
                                trabajador: datos.trabajadoresDe(lunes)[i],
                                color: colorDe(i),
                              ),
                            ),
                          ),
                      ]);
                    }),
                  ],
                  const SizedBox(height: 28),
                  _creditos(),
                ]),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _encabezado() {
    final esEstaSemana = lunes == lunesDe(DateTime.now());
    const blanco70 = Color(0xB3FFFFFF);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [verdeOscuro, verde, Color(0xFF43A047)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
        boxShadow: [BoxShadow(color: Color(0x332E7D32), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Stack(children: [
        // Hojas decorativas de fondo
        Positioned(
          right: -30,
          top: -20,
          child: Icon(Icons.eco_rounded, size: 170, color: Colors.white.withValues(alpha: 0.07)),
        ),
        Positioned(
          left: -25,
          bottom: -35,
          child: Icon(Icons.spa_rounded, size: 130, color: Colors.white.withValues(alpha: 0.06)),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 20),
            child: Column(children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.coffee_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Cosecha de Café',
                        style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    Text('Control de recolección y pagos', style: TextStyle(color: blanco70, fontSize: 13)),
                  ]),
                ),
                Presionable(
                  child: FilledButton.icon(
                    onPressed: _salir,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Salir'),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              // Selector de semana
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                ),
                child: Row(children: [
                  _flecha(Icons.chevron_left_rounded, 'Semana anterior', () => _cambiarSemana(-1)),
                  Expanded(
                    child: InkWell(
                      onTap: _elegirFecha,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: ClipRect(
                          child: _cambioDeSemana(Column(children: [
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(esEstaSemana ? Icons.circle : Icons.calendar_today_rounded,
                                  size: 9, color: esEstaSemana ? const Color(0xFFB9F6CA) : blanco70),
                              const SizedBox(width: 6),
                              Text(esEstaSemana ? 'ESTA SEMANA' : 'SEMANA',
                                  style: const TextStyle(
                                      color: blanco70, fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w700)),
                            ]),
                            const SizedBox(height: 2),
                            Text(_textoSemana(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                          ])),
                        ),
                      ),
                    ),
                  ),
                  _flecha(Icons.chevron_right_rounded, 'Semana siguiente', () => _cambiarSemana(1)),
                ]),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                _chipEncabezado(Icons.history_rounded, 'Semana anterior', () => _cambiarSemana(-1)),
                _chipEncabezado(Icons.today_rounded, 'Esta semana',
                    esEstaSemana ? null : () => _irASemana(lunesDe(DateTime.now()))),
                _chipEncabezado(Icons.calendar_month_rounded, 'Cambiar semana', _elegirFecha),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _flecha(IconData icono, String ayuda, VoidCallback onTap) => Presionable(
        child: IconButton.filled(
          tooltip: ayuda,
          onPressed: onTap,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: verde,
            fixedSize: const Size(46, 46),
          ),
          icon: Icon(icono, size: 28),
        ),
      );

  Widget _chipEncabezado(IconData icono, String texto, VoidCallback? onTap) {
    final activo = onTap != null;
    return Presionable(
      child: Material(
        color: Colors.white.withValues(alpha: activo ? 0.16 : 0.06),
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(30),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icono, size: 16, color: Colors.white.withValues(alpha: activo ? 1 : 0.45)),
              const SizedBox(width: 6),
              Text(texto,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: activo ? 1 : 0.45),
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _botonesPrincipales(double precio) {
    final n = datos.trabajadoresDe(lunes).length;
    return Row(children: [
      Expanded(
        child: _botonGrande(
          icono: Icons.person_add_alt_1_rounded,
          titulo: 'Agregar trabajador',
          subtitulo: n == 0 ? 'Ninguno esta semana' : '$n esta semana',
          colores: const [Color(0xFF5D4037), Color(0xFF8D6E63)],
          onTap: () => _dialogoTrabajador(),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _botonGrande(
          icono: Icons.price_change_rounded,
          titulo: 'Precio por kilo',
          subtitulo: precio > 0 ? '${fmtPesos.format(precio)} / kg' : 'Sin definir',
          colores: const [verde, verdeClaro],
          onTap: _dialogoPrecio,
        ),
      ),
    ]);
  }

  Widget _botonGrande({
    required IconData icono,
    required String titulo,
    required String subtitulo,
    required List<Color> colores,
    required VoidCallback onTap,
  }) {
    final radio = BorderRadius.circular(24);
    return Presionable(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radio,
          boxShadow: [BoxShadow(color: colores.first.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radio,
              gradient: LinearGradient(colors: colores, begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: radio,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                      child: Icon(icono, color: Colors.white, size: 26),
                    ),
                    const Spacer(),
                    Icon(Icons.arrow_forward_rounded, color: Colors.white.withValues(alpha: 0.7)),
                  ]),
                  const SizedBox(height: 14),
                  Text(titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 2),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(subtitulo,
                        key: ValueKey(subtitulo),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 13)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _indicadores(double totalKg, double precio) {
    return Row(children: [
      _indicador(Icons.scale_rounded, 'Kilos semana', totalKg, (v) => '${fmtKg.format(v)} kg', const Color(0xFF6D4C41)),
      const SizedBox(width: 10),
      _indicador(Icons.sell_rounded, 'Precio / kg', precio, (v) => fmtPesos.format(v), const Color(0xFF1E88E5)),
      const SizedBox(width: 10),
      _indicador(Icons.account_balance_wallet_rounded, 'Total a pagar', totalKg * precio,
          (v) => fmtPesos.format(v), verde),
    ]);
  }

  Widget _indicador(IconData icono, String etiqueta, double valor, String Function(double) f, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.08), blurRadius: 14, offset: const Offset(0, 6))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(icono, color: color, size: 20),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: NumeroAnimado(
              valor: valor,
              formato: f,
              estilo: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: cs.onSurface),
            ),
          ),
          Text(etiqueta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }

  Future<void> _quitarTrabajador(Trabajador t) async {
    final kg = datos.kilosSemana(t, lunes);
    final borrar = await _confirmar(
      Icons.delete_forever_rounded,
      '¿Quitar a ${t.nombre}?',
      kg > 0
          ? 'Se quitará de esta semana junto con sus ${fmtKg.format(kg)} kg registrados. Las otras semanas no cambian.'
          : 'Se quitará de esta semana. Las otras semanas no cambian.',
    );
    if (!borrar) return;
    datos.eliminarTrabajador(lunes, t);
    _avisar(Icons.delete_rounded, '${t.nombre} fue quitado de esta semana');
  }

  bool _exportando = false;

  Widget _botonExcel() {
    final hay = datos.trabajadoresDe(lunes).isNotEmpty;
    final ancho = MediaQuery.sizeOf(context).width;
    const verdeExcel = Color(0xFF1D6F42);
    final icono = _exportando
        ? const SizedBox(
            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : const Icon(Icons.grid_on_rounded, size: 20);
    final estilo = FilledButton.styleFrom(
      backgroundColor: verdeExcel,
      padding: EdgeInsets.symmetric(horizontal: ancho < 420 ? 12 : 16, vertical: 12),
    );
    final alTocar = hay && !_exportando ? _exportarExcel : null;
    return Presionable(
      child: Tooltip(
        message: hay ? 'Exportar esta semana a Excel' : 'No hay trabajadores para exportar',
        child: FilledButton.icon(onPressed: alTocar, style: estilo, icon: icono, label: const Text('Excel')),
      ),
    );
  }

  Future<void> _exportarExcel() async {
    setState(() => _exportando = true);
    try {
      final r = await compartirExcelSemana(datos, lunes);
      if (r.status == ShareResultStatus.success) {
        _avisar(Icons.check_circle_rounded, 'Excel listo: ${nombreArchivoExcel(lunes)}');
      }
    } catch (e) {
      _avisar(Icons.error_outline_rounded, 'No se pudo exportar el Excel: $e');
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  void _copiarDe(DateTime origen) {
    final n = datos.copiarTrabajadores(origen, lunes);
    _avisar(Icons.copy_all_rounded, n == 1 ? 'Se copió 1 trabajador' : 'Se copiaron $n trabajadores');
  }

  Widget _contenidoTabla(double precio) {
    if (datos.trabajadoresDe(lunes).isEmpty) {
      final anterior = datos.semanaAnteriorConTrabajadores(lunes);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.groups_rounded, size: 44, color: cs.onPrimaryContainer),
            ),
            const SizedBox(height: 12),
            const Text('No hay trabajadores en esta semana',
                textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 4),
            Text('Agregue los trabajadores que van a coger café esta semana',
                textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
              FilledButton.icon(
                onPressed: () => _dialogoTrabajador(),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Agregar trabajador'),
              ),
              if (anterior != null)
                OutlinedButton.icon(
                  onPressed: () => _copiarDe(anterior),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.copy_all_rounded),
                  label: Text('Copiar ${datos.trabajadoresDe(anterior).length} de la semana anterior'),
                ),
            ]),
          ]),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: _tabla(precio)),
      ),
      const SizedBox(height: 14),
      _totalPagoTodos(precio),
      const SizedBox(height: 8),
    ]);
  }

  /// Recuadro aparte, debajo de la tabla, con el pago total de todos los trabajadores.
  Widget _totalPagoTodos(double precio) {
    final n = datos.trabajadoresDe(lunes).length;
    final totalKg = datos.kilosTotalesSemana(lunes);
    final total = totalKg * precio;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [verdeOscuro, verde],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [BoxShadow(color: verde.withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
          child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 26),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Pago total de todos los trabajadores',
                style: TextStyle(color: Color(0xDDFFFFFF), fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(fmtPesos.format(total),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 26)),
            ),
            const SizedBox(height: 2),
            Text(
              precio > 0
                  ? '${n == 1 ? '1 trabajador' : '$n trabajadores'} · ${fmtKg.format(totalKg)} kg × ${fmtPesos.format(precio)}'
                  : 'Defina el precio por kilo para calcular el pago',
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _tabla(double precio) {
    final dias = diasDeSemana(lunes);
    final hoy = claveDia(DateTime.now());
    const negrita = TextStyle(fontWeight: FontWeight.w800);
    final totalSemana = datos.kilosTotalesSemana(lunes);

    String etiquetaDia(DateTime d) =>
        '${mayuscula(DateFormat.E('es').format(d))}\n${DateFormat('dd/MM').format(d)}';

    return DataTable(
      headingRowColor: WidgetStatePropertyAll(cs.primaryContainer.withValues(alpha: 0.6)),
      columnSpacing: 14,
      horizontalMargin: 12,
      dataRowMinHeight: 58,
      dataRowMaxHeight: 62,
      headingRowHeight: 58,
      dividerThickness: 0.5,
      columns: [
        const DataColumn(label: Text('Trabajador', style: negrita)),
        const DataColumn(label: Text('Cédula', style: negrita)),
        for (final d in dias)
          DataColumn(
            numeric: true,
            label: claveDia(d) == hoy
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(10)),
                    child: Text(etiquetaDia(d),
                        textAlign: TextAlign.center, style: negrita.copyWith(color: cs.onPrimary, fontSize: 12)),
                  )
                : Text(etiquetaDia(d), textAlign: TextAlign.center, style: negrita.copyWith(fontSize: 12)),
          ),
        const DataColumn(numeric: true, label: Text('Total\nkg', textAlign: TextAlign.center, style: negrita)),
        const DataColumn(numeric: true, label: Text('A pagar', style: negrita)),
        const DataColumn(label: Text('Quitar', style: negrita)),
      ],
      rows: [
        for (var i = 0; i < datos.trabajadoresDe(lunes).length; i++)
          _filaTrabajador(datos.trabajadoresDe(lunes)[i], i, dias, precio),
        DataRow(
          color: WidgetStatePropertyAll(cs.secondaryContainer.withValues(alpha: 0.6)),
          cells: [
            const DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.functions_rounded, size: 18),
              SizedBox(width: 6),
              Text('TOTAL', style: negrita),
            ])),
            const DataCell(Text('')),
            for (final d in dias) DataCell(Text(fmtKg.format(datos.kilosDia(d)), style: negrita)),
            DataCell(Text(fmtKg.format(totalSemana), style: negrita)),
            DataCell(Text(fmtPesos.format(totalSemana * precio), style: negrita.copyWith(color: verde))),
            const DataCell(Text('')),
          ],
        ),
      ],
    );
  }

  DataRow _filaTrabajador(Trabajador t, int indice, List<DateTime> dias, double precio) {
    final kg = datos.kilosSemana(t, lunes);
    final color = colorDe(indice);
    return DataRow(cells: [
      DataCell(
        Row(mainAxisSize: MainAxisSize.min, children: [
          AvatarTrabajador(nombre: t.nombre, color: color),
          const SizedBox(width: 8),
          Text(t.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 4),
          Icon(Icons.edit_rounded, size: 14, color: cs.outline),
        ]),
        onTap: () => _dialogoTrabajador(t: t),
      ),
      DataCell(Text(t.cedula, style: TextStyle(color: cs.onSurfaceVariant))),
      for (final d in dias) DataCell(_casillaPeso(t, indice, d)),
      DataCell(Text(fmtKg.format(kg), style: const TextStyle(fontWeight: FontWeight.w800))),
      DataCell(Pildora(icono: Icons.payments_rounded, texto: fmtPesos.format(kg * precio), color: verde)),
      DataCell(
        Presionable(
          child: IconButton(
            tooltip: 'Quitar a ${t.nombre}',
            onPressed: () => _quitarTrabajador(t),
            style: IconButton.styleFrom(backgroundColor: Colors.red.withValues(alpha: 0.1)),
            icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade700),
          ),
        ),
      ),
    ]);
  }

  Widget _casillaPeso(Trabajador t, int indice, DateTime d) {
    final kg = datos.peso(t, d);
    final color = colorDe(indice);
    final lleno = kg != null;
    return Presionable(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _dialogoPeso(t, indice, d),
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            width: 54,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: lleno ? color.withValues(alpha: 0.13) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: lleno ? color.withValues(alpha: 0.45) : cs.outlineVariant),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: lleno
                  ? Text(fmtKg.format(kg),
                      key: ValueKey(kg),
                      style: TextStyle(fontWeight: FontWeight.w800, color: Color.lerp(color, cs.onSurface, 0.3)))
                  : Icon(Icons.add_rounded, key: const ValueKey('vacio'), size: 18, color: cs.outline),
            ),
          ),
        ),
      ),
    );
  }

  Widget _creditos() => Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: verde.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(30),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.eco_rounded, color: verde, size: 18),
            SizedBox(width: 8),
            Text('Hecho por Daniel Rojas Arevalo',
                style: TextStyle(color: verde, fontWeight: FontWeight.w800, fontSize: 15)),
            SizedBox(width: 10),
            Text('v$versionApp', style: TextStyle(color: verde, fontSize: 12)),
          ]),
        ),
      );
}
