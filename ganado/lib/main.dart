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
  runApp(PabloApp(datos: datos));
}

/// Versión visible en la app (debe coincidir con `version:` en pubspec.yaml).
const versionApp = '2.0.0';

const rojoOscuro = Color(0xFF7F0000);
const rojo = Color(0xFFC62828);
const rojoClaro = Color(0xFFE57373);

ThemeData _tema(Brightness brillo) {
  final cs = ColorScheme.fromSeed(seedColor: rojo, brightness: brillo);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: brillo == Brightness.light ? const Color(0xFFF9F2F2) : cs.surface,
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

class PabloApp extends StatelessWidget {
  final Datos datos;
  const PabloApp({super.key, required this.datos});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pablo',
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

  Future<void> _dialogoCliente({Trabajador? t}) async {
    final nombreCtrl = TextEditingController(text: t?.nombre ?? '');
    final formKey = GlobalKey<FormState>();

    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(t == null ? Icons.person_add_alt_1_rounded : Icons.manage_accounts_rounded, size: 36),
        title: Text(t == null ? 'Se agrega cliente' : 'Editar cliente'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: nombreCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nombre completo', prefixIcon: Icon(Icons.person_rounded)),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Escriba el nombre' : null,
          ),
        ),
        actions: [
          if (t != null)
            IconButton(
              tooltip: 'Eliminar cliente',
              onPressed: () async {
                final borrar = await _confirmar(Icons.delete_forever_rounded, '¿Eliminar a ${t.nombre}?',
                    'Se borrarán también todos sus viajes registrados.');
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
      if (t == null) {
        datos.agregarTrabajador(lunes, nombre);
        _avisar(Icons.how_to_reg_rounded, '$nombre fue agregado');
      } else {
        datos.editarTrabajador(t, nombre);
        _avisar(Icons.check_circle_rounded, 'Datos actualizados');
      }
    }
  }

  Future<void> _dialogoViaje(Trabajador t, int indice, DateTime dia) async {
    final viajes = datos.viajesDe(t, dia);
    final resultado = await showDialog<String>(
      context: context,
      builder: (ctx) {
        void aceptar() => Navigator.pop(ctx, 'ok');
        return AlertDialog(
          icon: AvatarCliente(nombre: t.nombre, color: colorDe(indice), radio: 26),
          title: Text(t.nombre),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Pildora(
              icono: Icons.event_rounded,
              texto: mayuscula(DateFormat("EEEE d 'de' MMMM", 'es').format(dia)),
              color: colorDe(indice),
            ),
            const SizedBox(height: 16),
            Text(
              viajes == 0 ? 'Sin viajes este día' : '$viajes ${viajes == 1 ? 'viaje' : 'viajes'} este día',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text('Llevadas de vacas registradas', style: Theme.of(ctx).textTheme.bodySmall),
          ]),
          actions: [
            if (viajes > 0)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'quitar'),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Quitar una X'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton.icon(
              onPressed: aceptar,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Agregar viaje'),
            ),
          ],
        );
      },
    );
    if (resultado == 'ok') {
      HapticFeedback.lightImpact();
      datos.agregarViaje(t, dia);
    } else if (resultado == 'quitar') {
      HapticFeedback.lightImpact();
      datos.quitarViaje(t, dia);
    }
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
        final totalViajes = datos.viajesTotalesSemana(lunes);

        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _encabezado()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
                sliver: SliverList.list(children: [
                  Aparecer(retrasoMs: 100, child: _botonesPrincipales()),
                  const SizedBox(height: 14),
                  Aparecer(retrasoMs: 200, child: _indicadores(totalViajes)),
                  const SizedBox(height: 14),
                  Aparecer(
                    retrasoMs: 300,
                    child: Seccion(
                      icono: Icons.table_chart_rounded,
                      titulo: 'Viajes de la semana',
                      subtitulo: 'Toque una X para agregar más llevadas ese día',
                      relleno: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      accion: _botonDescargar(),
                      child: _cambioDeSemana(_contenidoTabla()),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Aparecer(
                    retrasoMs: 400,
                    child: Seccion(
                      icono: Icons.show_chart_rounded,
                      titulo: 'Todos los clientes',
                      subtitulo: 'Viajes con vacas por día',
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
                          Text('Gráfica de cada cliente',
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
                              child: GraficaCliente(
                                datos: datos,
                                lunes: lunes,
                                cliente: datos.trabajadoresDe(lunes)[i],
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
          colors: [rojoOscuro, rojo, Color(0xFFE53935)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
        boxShadow: [BoxShadow(color: Color(0x33C62828), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Stack(children: [
        // Vacas decorativas de fondo
        Positioned(
          right: -30,
          top: -20,
          child: Icon(Icons.pets_rounded, size: 170, color: Colors.white.withValues(alpha: 0.07)),
        ),
        Positioned(
          left: -25,
          bottom: -35,
          child: Icon(Icons.agriculture_rounded, size: 130, color: Colors.white.withValues(alpha: 0.06)),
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
                  child: const Icon(Icons.pets_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Pablo',
                        style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    Text('Viajes de ganado por semana', style: TextStyle(color: blanco70, fontSize: 13)),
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
                                  size: 9, color: esEstaSemana ? const Color(0xFFFFCDD2) : blanco70),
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
            foregroundColor: rojo,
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

  Widget _botonesPrincipales() {
    final n = datos.trabajadoresDe(lunes).length;
    return Row(children: [
      Expanded(
        child: _botonGrande(
          icono: Icons.person_add_alt_1_rounded,
          titulo: 'Se agrega cliente',
          subtitulo: n == 0 ? 'Ninguno esta semana' : '$n esta semana',
          colores: const [Color(0xFF4E342E), Color(0xFF6D4C41)],
          onTap: () => _dialogoCliente(),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _botonGrande(
          icono: Icons.picture_as_pdf_rounded,
          titulo: 'Descargar',
          subtitulo: 'PDF de la semana',
          colores: const [rojo, rojoClaro],
          onTap: _exportarPdf,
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

  Widget _indicadores(double totalViajes) {
    return Row(children: [
      _indicador(Icons.groups_rounded, 'Clientes', datos.trabajadoresDe(lunes).length.toDouble(),
          (v) => '${v.round()}', const Color(0xFF6D4C41)),
      const SizedBox(width: 10),
      _indicador(Icons.local_shipping_rounded, 'Viajes semana', totalViajes, (v) => '${v.round()}', rojo),
      const SizedBox(width: 10),
      _indicador(Icons.pets_rounded, 'Días registrados', _diasConViajes().toDouble(), (v) => '${v.round()}',
          const Color(0xFF1E88E5)),
    ]);
  }

  int _diasConViajes() {
    var n = 0;
    for (final d in diasDeSemana(lunes)) {
      if (datos.kilosDia(d) > 0) n++;
    }
    return n;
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

  Future<void> _quitarCliente(Trabajador t) async {
    final viajes = datos.viajesSemana(t, lunes).round();
    final borrar = await _confirmar(
      Icons.delete_forever_rounded,
      '¿Quitar a ${t.nombre}?',
      viajes > 0
          ? 'Se quitará de esta semana junto con sus $viajes viajes registrados. Las otras semanas no cambian.'
          : 'Se quitará de esta semana. Las otras semanas no cambian.',
    );
    if (!borrar) return;
    datos.eliminarTrabajador(lunes, t);
    _avisar(Icons.delete_rounded, '${t.nombre} fue quitado de esta semana');
  }

  bool _exportando = false;

  Widget _botonDescargar() {
    final hay = datos.trabajadoresDe(lunes).isNotEmpty;
    final ancho = MediaQuery.sizeOf(context).width;
    final icono = _exportando
        ? const SizedBox(
            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : const Icon(Icons.download_rounded, size: 20);
    final estilo = FilledButton.styleFrom(
      backgroundColor: rojo,
      padding: EdgeInsets.symmetric(horizontal: ancho < 420 ? 12 : 16, vertical: 12),
    );
    final alTocar = hay && !_exportando ? _exportarPdf : null;
    return Presionable(
      child: Tooltip(
        message: hay ? 'Descargar la semana en PDF' : 'No hay clientes para descargar',
        child: FilledButton.icon(onPressed: alTocar, style: estilo, icon: icono, label: const Text('Descargar')),
      ),
    );
  }

  Future<void> _exportarPdf() async {
    setState(() => _exportando = true);
    try {
      final r = await compartirPdfSemana(datos, lunes);
      if (r.status == ShareResultStatus.success) {
        _avisar(Icons.check_circle_rounded, 'PDF listo: ${nombreArchivoPdf(lunes)}');
      }
    } catch (e) {
      _avisar(Icons.error_outline_rounded, 'No se pudo generar el PDF: $e');
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  void _copiarDe(DateTime origen) {
    final n = datos.copiarTrabajadores(origen, lunes);
    _avisar(Icons.copy_all_rounded, n == 1 ? 'Se copió 1 cliente' : 'Se copiaron $n clientes');
  }

  Widget _contenidoTabla() {
    if (datos.trabajadoresDe(lunes).isEmpty) {
      final anterior = datos.semanaAnteriorConTrabajadores(lunes);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.pets_rounded, size: 44, color: cs.onPrimaryContainer),
            ),
            const SizedBox(height: 12),
            const Text('No hay clientes en esta semana',
                textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 4),
            Text('Agregue los clientes a los que les lleva vacas esta semana',
                textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
              FilledButton.icon(
                onPressed: () => _dialogoCliente(),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Se agrega cliente'),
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
        child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: _tabla()),
      ),
      const SizedBox(height: 8),
    ]);
  }

  Widget _tabla() {
    final dias = diasDeSemana(lunes);
    final hoy = claveDia(DateTime.now());
    const negrita = TextStyle(fontWeight: FontWeight.w800);
    final totalViajes = datos.viajesTotalesSemana(lunes);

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
        const DataColumn(label: Text('Cliente', style: negrita)),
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
        const DataColumn(numeric: true, label: Text('Total\nviajes', textAlign: TextAlign.center, style: negrita)),
        const DataColumn(label: Text('Quitar', style: negrita)),
      ],
      rows: [
        for (var i = 0; i < datos.trabajadoresDe(lunes).length; i++)
          _filaCliente(datos.trabajadoresDe(lunes)[i], i, dias),
        DataRow(
          color: WidgetStatePropertyAll(cs.secondaryContainer.withValues(alpha: 0.6)),
          cells: [
            const DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.functions_rounded, size: 18),
              SizedBox(width: 6),
              Text('TOTAL VIAJES', style: negrita),
            ])),
            for (final d in dias)
              DataCell(Text(
                  datos.kilosDia(d) == 0 ? '' : 'x${datos.kilosDia(d).round()}',
                  style: negrita)),
            DataCell(Text('${totalViajes.round()}', style: negrita.copyWith(color: rojo))),
            const DataCell(Text('')),
          ],
        ),
      ],
    );
  }

  DataRow _filaCliente(Trabajador t, int indice, List<DateTime> dias) {
    final viajes = datos.viajesSemana(t, lunes).round();
    final color = colorDe(indice);
    return DataRow(cells: [
      DataCell(
        Row(mainAxisSize: MainAxisSize.min, children: [
          AvatarCliente(nombre: t.nombre, color: color),
          const SizedBox(width: 8),
          Text(t.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 4),
          Icon(Icons.edit_rounded, size: 14, color: cs.outline),
        ]),
        onTap: () => _dialogoCliente(t: t),
      ),
      for (final d in dias) DataCell(_casillaViajes(t, indice, d)),
      DataCell(Text('$viajes', style: const TextStyle(fontWeight: FontWeight.w800))),
      DataCell(
        Presionable(
          child: IconButton(
            tooltip: 'Quitar a ${t.nombre}',
            onPressed: () => _quitarCliente(t),
            style: IconButton.styleFrom(backgroundColor: Colors.red.withValues(alpha: 0.1)),
            icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade700),
          ),
        ),
      ),
    ]);
  }

  /// Casilla con una "X" por cada llevada de vacas ese día.
  Widget _casillaViajes(Trabajador t, int indice, DateTime d) {
    final viajes = datos.viajesDe(t, d);
    final color = colorDe(indice);
    final lleno = viajes > 0;
    return Presionable(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _dialogoViaje(t, indice, d),
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            width: 58,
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
                  ? Text('X' * viajes,
                      key: ValueKey(viajes),
                      style: TextStyle(fontWeight: FontWeight.w900, color: Color.lerp(color, cs.onSurface, 0.3)))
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
            color: rojo.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(30),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.pets_rounded, color: rojo, size: 18),
            SizedBox(width: 8),
            Text('Hecho por Daniel Rojas Arevalo',
                style: TextStyle(color: rojo, fontWeight: FontWeight.w800, fontSize: 15)),
            SizedBox(width: 10),
            Text('v$versionApp', style: TextStyle(color: rojo, fontSize: 12)),
          ]),
        ),
      );
}
