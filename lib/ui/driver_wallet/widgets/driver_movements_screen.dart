import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/driver_wallet_view_model.dart';
import 'wallet_movement_tile.dart';

enum _Filter {
  all('Todos', 'Aún no tienes movimientos.'),
  trips('Carreras', 'No hay carreras en estos movimientos.'),
  topUps('Abonos', 'No hay abonos en estos movimientos.');

  const _Filter(this.label, this.empty);

  final String label;
  final String empty;

  bool matches(WalletMovement m) => switch (this) {
    all => true,
    trips => const {
      WalletMovementType.commission,
      WalletMovementType.firstTrip,
      WalletMovementType.freeTripCredit,
    }.contains(m.type),
    topUps => const {
      WalletMovementType.recharge,
      WalletMovementType.bonus,
    }.contains(m.type),
  };
}

/// Todos los movimientos, por día. Se abre desde "Mis comisiones" y usa su
/// mismo [vm].
class DriverMovementsScreen extends StatefulWidget {
  const DriverMovementsScreen({super.key, required this.vm});

  final DriverWalletViewModel vm;

  @override
  State<DriverMovementsScreen> createState() => _DriverMovementsScreenState();
}

class _DriverMovementsScreenState extends State<DriverMovementsScreen> {
  _Filter _filter = _Filter.all;

  DriverWalletViewModel get _vm => widget.vm;

  /// Seguidos del mismo día, del más reciente al más viejo.
  static List<(DateTime, List<WalletMovement>)> _byDay(
    Iterable<WalletMovement> movements,
    DateTime now,
  ) {
    final days = <(DateTime, List<WalletMovement>)>[];
    for (final m in movements) {
      // Sin fecha aún: el servidor lo acaba de escribir.
      final at = m.createdAt;
      final day = dateOnly(at == null ? now : colombiaTime(at));
      if (days.isEmpty || days.last.$1 != day) days.add((day, []));
      days.last.$2.add(m);
    }
    return days;
  }

  static String _dayTitle(DateTime day, DateTime today) {
    final date = shortDayText(day, today);
    if (day == today) return 'Hoy · $date';
    if (day == DateTime(today.year, today.month, today.day - 1)) {
      return 'Ayer · $date';
    }
    return date;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Movimientos'),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => _list(context),
        ),
      ),
    ),
  );

  Widget _list(BuildContext context) {
    final palette = context.palette;
    final now = colombiaTime(DateTime.now());
    final days = _byDay(
      (_vm.movements ?? const []).where(_filter.matches),
      now,
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in _Filter.values)
              ChoiceBox(
                selected: f == _filter,
                onTap: () => setState(() => _filter = f),
                minHeight: 44,
                horizontalPadding: 16,
                child: Text(
                  f.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: f == _filter ? Colors.white : palette.textPrimary,
                  ),
                ),
              ),
          ],
        ),
        if (days.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              _filter.empty,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: palette.textSecondary),
            ),
          ),
        for (final (day, movements) in days) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 6),
            child: Text(
              _dayTitle(day, dateOnly(now)),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
              ),
            ),
          ),
          MovementsCard(vm: _vm, movements: movements, showDay: false),
        ],
        if (_vm.olderFailed)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              'No pudimos cargar más movimientos. Revisa tu conexión e '
              'intenta de nuevo.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, color: palette.errorText),
            ),
          ),
        if (_vm.hasOlderMovements)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: AppButton(
              label: 'Ver más antiguos',
              secondary: true,
              height: 48,
              loading: _vm.loadingOlder,
              onPressed: _vm.loadOlderMovements,
            ),
          ),
      ],
    );
  }
}

/// Movimientos en un recuadro; al tocar uno, su detalle.
class MovementsCard extends StatelessWidget {
  const MovementsCard({
    super.key,
    required this.vm,
    required this.movements,
    this.showDay = true,
    this.header,
  });

  final DriverWalletViewModel vm;
  final List<WalletMovement> movements;
  final bool showDay;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 2, 8, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            for (final (i, m) in movements.indexed) ...[
              if (i > 0 || header != null)
                Divider(height: 1, color: palette.divider),
              WalletMovementTile(
                movement: m,
                showDay: showDay,
                reviewOpen: vm.reviewOpen,
                recharges: vm.recharges,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opción para elegir; la elegida, con los colores del botón principal.
class ChoiceBox extends StatelessWidget {
  const ChoiceBox({
    super.key,
    required this.selected,
    required this.onTap,
    required this.minHeight,
    required this.horizontalPadding,
    required this.child,
  });

  final bool selected;
  final VoidCallback? onTap;
  final double minHeight;
  final double horizontalPadding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = controlColors(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.primary : context.palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? colors.primaryBorder : colors.border,
            width: selected ? 2 : 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 8,
              ),
              child: Center(widthFactor: 1, heightFactor: 1, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
