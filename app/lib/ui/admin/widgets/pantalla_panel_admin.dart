import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/admin/admin_repository.dart';
import '../../../domain/models/admin.dart';
import '../../../domain/models/analitica.dart';
import '../../../domain/models/categoria.dart';
import '../../../domain/models/usuario.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../routing/rutas.dart';
import '../../../utils/paises_estados.dart';
import '../../../utils/result.dart';
import '../../core/mensajes.dart';
import '../../core/tema/colores.dart';
import '../../core/tema/medidas.dart';
import '../../core/widgets/aviso_kaizen.dart';
import '../../core/widgets/dialogo_confirmacion.dart';
import '../../core/widgets/encabezado_pantalla.dart';
import '../../core/widgets/estados.dart';
import '../../core/widgets/tarjeta_kaizen.dart';
import '../../core/widgets/tarjeta_kpi.dart';
import '../view_models/panel_admin_viewmodel.dart';
import 'dialogos_admin.dart';

/// "1,204" (separador de miles como en el bosquejo).
String formatoMiles(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) {
      b.write(',');
    }
    b.write(s[i]);
  }
  return b.toString();
}

/// "47 %" o "47.3 %".
String formatoPorcentaje(double v) => '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} %';

/// "18:42" en la hora del equipo.
String formatoHora(DateTime instante) {
  final l = instante.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// `/admin` (Paso 17, bosquejo 09; solo escritorio y web; la guarda del router y la API verifican el rol).
class PantallaPanelAdmin extends StatefulWidget {
  const PantallaPanelAdmin({super.key});

  /// Desde este ancho, las tarjetas van en dos columnas como en el bosquejo.
  static const double anchoDosColumnas = 1000;

  @override
  State<PantallaPanelAdmin> createState() => _PantallaPanelAdminState();
}

class _PantallaPanelAdminState extends State<PantallaPanelAdmin> {
  late final PanelAdminViewModel _vm;
  final _correo = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm = PanelAdminViewModel(admin: context.read<AdminRepository>());
    _vm.cargar.ejecutarConCopia();
  }

  @override
  void dispose() {
    _vm.dispose();
    _correo.dispose();
    super.dispose();
  }

  void _avisar(String texto) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _suspender(UsuarioAdmin u) async {
    final t = AppLocalizations.of(context);
    final hecho = await DialogoSuspender.mostrar(context, comando: _vm.suspender, id: u.id, correo: u.emailMascara);
    if (hecho && mounted) {
      _avisar(t.adminSuspendidoAviso(u.emailMascara));
    }
  }

  Future<void> _reactivar(UsuarioAdmin u) async {
    final t = AppLocalizations.of(context);
    final si = await DialogoConfirmacion.mostrar(
      context,
      titulo: t.adminReactivarTitulo(u.emailMascara),
      mensaje: t.adminReactivarTexto,
      textoConfirmar: t.adminReactivar,
    );
    if (!si || !mounted) {
      return;
    }
    await _vm.reactivar.ejecutar(u.id);
    if (!mounted) {
      return;
    }
    switch (_vm.reactivar.resultado) {
      case Exito():
        _avisar(t.adminReactivadoAviso(u.emailMascara));
      case Fallo(:final error):
        _avisar(mensajeDeError(error, t));
      case null:
        break;
    }
  }

  Future<void> _categoria([Categoria? c]) async {
    final t = AppLocalizations.of(context);
    final hecho = await DialogoCategoria.mostrar(
      context,
      categoria: c,
      crear: _vm.crearCategoria,
      actualizar: _vm.actualizarCategoria,
      actualizarSub: _vm.actualizarSubcategoria,
    );
    if (!hecho || !mounted) {
      return;
    }
    final creada = _vm.crearCategoria.resultado?.valorONulo?.nombre;
    _avisar(c == null && creada != null ? t.adminCategoriaCreada(creada) : t.adminCategoriaGuardada);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final dos = limites.maxWidth >= PantallaPanelAdmin.anchoDosColumnas;
        return ListenableBuilder(
          listenable: Listenable.merge([_vm, _vm.cargar, _vm.buscarUsuarios]),
          builder: (context, _) {
            if (_vm.metricas == null && _vm.usuarios == null) {
              if (_vm.cargar.error case final error?) {
                return EstadoError(mensaje: mensajeDeError(error, t), onReintentar: _vm.cargar.ejecutar);
              }
              return const EstadoCargando();
            }
            final usuarios = _TarjetaUsuarios(
              vm: _vm,
              correo: _correo,
              onSuspender: _suspender,
              onReactivar: _reactivar,
            );
            final region = _TarjetaRegiones(regiones: _vm.porRegion);
            final cluster = _vm.cluster == null ? null : _TarjetaCluster(cluster: _vm.cluster!);
            final catalogo = _TarjetaCatalogo(categorias: _vm.categorias, onNueva: _categoria, onEditar: _categoria);
            Widget fila(Widget a, Widget? b, {int fa = 3, int fb = 2}) => dos && b != null
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: fa, child: a),
                      const SizedBox(width: KaizenMedidas.e16),
                      Expanded(flex: fb, child: b),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      a,
                      if (b != null) ...[const SizedBox(height: KaizenMedidas.e16), b],
                    ],
                  );
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: ListView(
                  key: const ValueKey('lista-panel-admin'),
                  padding: const EdgeInsets.fromLTRB(KaizenMedidas.e32, 28, KaizenMedidas.e32, KaizenMedidas.e32),
                  children: [
                    EncabezadoPantalla(
                      titulo: t.tituloAdmin,
                      subtitulo: t.adminSubtitulo,
                      acciones: [
                        OutlinedButton.icon(
                          key: const ValueKey('boton-ver-indicadores'),
                          onPressed: () => context.go(Rutas.indicadores),
                          icon: const Icon(Icons.insights_outlined),
                          label: Text(t.adminVerIndicadores),
                        ),
                      ],
                    ),
                    const SizedBox(height: KaizenMedidas.e20),
                    if (_vm.analitica == null) ...[
                      AvisoKaizen(texto: t.adminSinAnalitica),
                      const SizedBox(height: KaizenMedidas.e16),
                    ],
                    _Kpis(vm: _vm, dos: dos),
                    const SizedBox(height: KaizenMedidas.e16),
                    fila(usuarios, region),
                    const SizedBox(height: KaizenMedidas.e16),
                    if (cluster != null) fila(cluster, catalogo) else catalogo,
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Kpis extends StatelessWidget {
  const _Kpis({required this.vm, required this.dos});

  final PanelAdminViewModel vm;
  final bool dos;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final activos = vm.usuariosActivos;
    final cumplimiento = vm.cumplimientoGlobal;
    final cluster = vm.cluster;
    final tarjetas = [
      TarjetaKpi(
        key: const ValueKey('kpi-usuarios'),
        valor: activos == null ? t.adminSinDato : formatoMiles(activos),
        etiqueta: t.adminKpiUsuariosActivos,
        variacion: vm.variacion,
      ),
      TarjetaKpi(
        key: const ValueKey('kpi-cumplimiento'),
        valor: cumplimiento == null ? t.adminSinDato : formatoPorcentaje(cumplimiento),
        etiqueta: t.adminKpiCumplimiento,
      ),
      if (cluster != null)
        TarjetaKpi(
          key: const ValueKey('kpi-nodos'),
          valor: t.adminKpiNodosValor(cluster.enLinea, cluster.total),
          etiqueta: t.adminKpiNodos,
          color: cluster.enLinea < cluster.total ? KaizenColores.error : null,
        ),
      TarjetaKpi(
        key: const ValueKey('kpi-categorias'),
        valor: '${vm.categoriasActivas}',
        etiqueta: t.adminKpiCategorias,
      ),
    ];
    if (!dos) {
      return Wrap(
        spacing: KaizenMedidas.e12,
        runSpacing: KaizenMedidas.e12,
        children: [for (final k in tarjetas) SizedBox(width: 240, child: k)],
      );
    }
    return Row(
      children: [
        for (final (i, k) in tarjetas.indexed) ...[
          if (i > 0) const SizedBox(width: KaizenMedidas.e16),
          Expanded(child: k),
        ],
      ],
    );
  }
}

/// Usuarios enmascarados con filtros, búsqueda exacta, paginación y Suspender / Reactivar.
class _TarjetaUsuarios extends StatelessWidget {
  const _TarjetaUsuarios({
    required this.vm,
    required this.correo,
    required this.onSuspender,
    required this.onReactivar,
  });

  final PanelAdminViewModel vm;
  final TextEditingController correo;
  final ValueChanged<UsuarioAdmin> onSuspender;
  final ValueChanged<UsuarioAdmin> onReactivar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final pagina = vm.usuarios;
    final encabezado = texto.labelMedium?.copyWith(color: KaizenColores.textoSecundario);
    Widget celda(Widget hijo, int flex) => Expanded(flex: flex, child: hijo);
    return TarjetaKaizen(
      key: const ValueKey('tarjeta-usuarios'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(t.adminUsuarios, style: texto.titleMedium)),
              Text(t.adminCorreosEnmascarados, style: encabezado),
            ],
          ),
          const SizedBox(height: KaizenMedidas.e12),
          Wrap(
            spacing: KaizenMedidas.e12,
            runSpacing: KaizenMedidas.e8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<String?>(
                key: const ValueKey('filtro-region'),
                value: vm.region,
                onChanged: vm.elegirRegion,
                items: [
                  DropdownMenuItem(child: Text(t.adminTodasRegiones)),
                  for (final r in const ['MX-NORTE', 'MX-CENTRO-SUR', 'LATAM'])
                    DropdownMenuItem(value: r, child: Text(nombreRegion(r))),
                ],
              ),
              SegmentedButton<EstadoUsuarios>(
                key: const ValueKey('filtro-estado'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: EstadoUsuarios.todos, label: Text(t.adminEstadoTodos)),
                  ButtonSegment(value: EstadoUsuarios.activos, label: Text(t.adminEstadoActivos)),
                  ButtonSegment(value: EstadoUsuarios.suspendidos, label: Text(t.adminEstadoSuspendidos)),
                ],
                selected: {vm.estado},
                onSelectionChanged: (s) => vm.elegirEstado(s.first),
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  key: const ValueKey('campo-buscar-correo'),
                  controller: correo,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.search,
                  onSubmitted: vm.buscarCorreo,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: t.adminBuscarCorreo,
                    helperText: t.adminBuscarAyuda,
                    helperMaxLines: 2,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: vm.correo.isEmpty
                        ? null
                        : IconButton(
                            tooltip: t.adminLimpiar,
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              correo.clear();
                              vm.buscarCorreo('');
                            },
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: KaizenMedidas.e12),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KaizenMedidas.e8),
            child: Row(
              children: [
                celda(Text(t.adminColCorreo, style: encabezado), 4),
                celda(Text(t.adminColRegion, style: encabezado), 3),
                celda(Text(t.adminColRol, style: encabezado), 2),
                celda(Text(t.adminColEstado, style: encabezado), 2),
                celda(Text(t.adminColAccion, style: encabezado), 2),
              ],
            ),
          ),
          if (pagina == null || pagina.elementos.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: KaizenMedidas.e16),
              child: Text(t.adminSinUsuarios, style: texto.bodyMedium),
            )
          else
            for (final u in pagina.elementos)
              SizedBox(
                key: ValueKey('usuario-${u.id}'),
                height: 44,
                child: Row(
                  children: [
                    celda(Text(u.emailMascara, overflow: TextOverflow.ellipsis), 4),
                    celda(Text(nombreRegion(u.region), overflow: TextOverflow.ellipsis), 3),
                    celda(Text(u.rol == RolUsuario.admin ? t.adminRolAdmin : t.adminRolUsuario), 2),
                    celda(
                      Text(
                        u.suspendido ? t.adminSuspendido : t.adminActivo,
                        style: texto.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: u.suspendido ? KaizenColores.naranjaRacha : KaizenColores.marino800,
                        ),
                      ),
                      2,
                    ),
                    celda(
                      u.rol == RolUsuario.admin
                          ? const Text('—')
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                key: ValueKey('accion-${u.id}'),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 40),
                                  foregroundColor: u.suspendido ? KaizenColores.azul600 : KaizenColores.error,
                                ),
                                onPressed: () => u.suspendido ? onReactivar(u) : onSuspender(u),
                                child: Text(u.suspendido ? t.adminReactivar : t.adminSuspender),
                              ),
                            ),
                      2,
                    ),
                  ],
                ),
              ),
          if (pagina != null && pagina.total > 0) ...[
            const SizedBox(height: KaizenMedidas.e8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  t.adminPaginacion(
                    (pagina.pagina - 1) * pagina.porPagina + 1,
                    ((pagina.pagina - 1) * pagina.porPagina + pagina.elementos.length),
                    pagina.total,
                  ),
                  style: encabezado,
                ),
                IconButton(
                  key: const ValueKey('pagina-anterior'),
                  tooltip: t.adminPaginaAnterior,
                  onPressed: vm.hayAnterior ? vm.paginaAnterior : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  key: const ValueKey('pagina-siguiente'),
                  tooltip: t.adminPaginaSiguiente,
                  onPressed: vm.haySiguiente ? vm.paginaSiguiente : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Barras: usuarios activos por región (la mayor en marino, las demás en azul claro, como el bosquejo).
class _TarjetaRegiones extends StatelessWidget {
  const _TarjetaRegiones({required this.regiones});

  final List<RegionAnalitica> regiones;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final etiqueta = Theme.of(context).textTheme.labelSmall!.copyWith(color: KaizenColores.textoSecundario);
    final maximo = regiones.isEmpty ? 1 : regiones.first.usuariosActivos.clamp(1, 1 << 30);
    return TarjetaKaizen(
      key: const ValueKey('tarjeta-regiones'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.adminPorRegion, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: KaizenMedidas.e12),
          if (regiones.isEmpty)
            Text(t.adminPorRegionVacio)
          else
            Semantics(
              label: [for (final r in regiones) '${nombreRegion(r.region)}: ${r.usuariosActivos}'].join(', '),
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 200,
                  child: BarChart(
                    duration: Duration.zero,
                    BarChartData(
                      minY: 0,
                      maxY: maximo * 1.15,
                      alignment: BarChartAlignment.spaceAround,
                      barTouchData: const BarTouchData(enabled: false),
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: const AxisTitles(),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 36,
                            getTitlesWidget: (v, _) {
                              final r = regiones[v.round()];
                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${nombreRegion(r.region)}\n${formatoMiles(r.usuariosActivos)}',
                                  style: etiqueta,
                                  textAlign: TextAlign.center,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (final (i, r) in regiones.indexed)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: r.usuariosActivos.toDouble(),
                                width: 52,
                                color: i == 0 ? KaizenColores.marino800 : KaizenColores.azul200,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TarjetaCluster extends StatelessWidget {
  const _TarjetaCluster({required this.cluster});

  final EstadoCluster cluster;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final texto = Theme.of(context).textTheme;
    final nodos = [...cluster.nodos]..sort((a, b) => a.nombre.compareTo(b.nombre));
    return TarjetaKaizen(
      key: const ValueKey('tarjeta-cluster'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.adminCluster, style: texto.titleMedium),
          const SizedBox(height: KaizenMedidas.e8),
          for (final n in nodos)
            Padding(
              key: ValueKey('nodo-${n.nombre}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.dns_outlined, size: 20, color: KaizenColores.marino700),
                  const SizedBox(width: KaizenMedidas.e12),
                  SizedBox(width: 72, child: Text(n.nombre, style: texto.titleSmall)),
                  Expanded(
                    child: Text(switch (n.rol) {
                      RolNodo.primario => t.adminRolPrimario,
                      RolNodo.sincrona => t.adminRolSincrona,
                      RolNodo.replica => t.adminRolReplica,
                    }),
                  ),
                  Text(
                    !n.enLinea
                        ? t.adminNodoCaido
                        : n.rol == RolNodo.primario
                        ? t.adminNodoEnLinea
                        : (n.retrasoBytes ?? 0) > 0
                        ? t.adminNodoRetraso((n.retrasoBytes! / 1024).ceil())
                        : t.adminNodoAlDia,
                    style: texto.labelLarge?.copyWith(color: n.enLinea ? KaizenColores.azul600 : KaizenColores.error),
                  ),
                ],
              ),
            ),
          if (cluster.consultadoEn case final c?) ...[
            const SizedBox(height: KaizenMedidas.e4),
            Text(
              t.adminClusterConsultado(formatoHora(c)),
              style: texto.bodySmall?.copyWith(color: KaizenColores.textoSecundario),
            ),
          ],
        ],
      ),
    );
  }
}

class _TarjetaCatalogo extends StatelessWidget {
  const _TarjetaCatalogo({required this.categorias, required this.onNueva, required this.onEditar});

  final List<Categoria> categorias;
  final VoidCallback onNueva;
  final ValueChanged<Categoria> onEditar;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return TarjetaKaizen(
      key: const ValueKey('tarjeta-catalogo'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(t.adminCatalogo, style: Theme.of(context).textTheme.titleMedium)),
              TextButton.icon(
                key: const ValueKey('boton-nueva-categoria'),
                onPressed: onNueva,
                icon: const Icon(Icons.add, size: 18),
                label: Text(t.adminNuevaCategoria),
              ),
            ],
          ),
          const SizedBox(height: KaizenMedidas.e8),
          Wrap(
            spacing: KaizenMedidas.e8,
            runSpacing: KaizenMedidas.e8,
            children: [
              for (final c in categorias)
                ActionChip(
                  key: ValueKey('categoria-${c.nombre}'),
                  label: Text(c.activa ? c.nombre : '${c.nombre} (${t.adminInactiva})'),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: c.activa ? KaizenColores.marino800 : KaizenColores.textoSecundario,
                    decoration: c.activa ? null : TextDecoration.lineThrough,
                  ),
                  side: const BorderSide(color: KaizenColores.bordeControl),
                  backgroundColor: KaizenColores.superficie,
                  shape: const StadiumBorder(),
                  onPressed: () => onEditar(c),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
