import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// La actualización obligatoria que se está mostrando, o `null`.
///
/// La pinta [MandatoryUpdateOverlay] encima del `Navigator` (en el `builder`
/// de `MaterialApp`): ninguna navegación de la app (`pushReplacement`,
/// `popUntil`, `push`) puede quitarla ni taparla (spec 001 RF-74). Como
/// observador, se registra en `main()` antes de `runApp` para recibir atrás
/// antes que el `Navigator`.
final mandatoryUpdate = MandatoryUpdateController();

class MandatoryUpdateController
    extends
        ValueNotifier<({AppUpdate update, Future<bool> Function() onUpdate})?>
    with WidgetsBindingObserver {
  MandatoryUpdateController() : super(null);

  /// Con la pantalla puesta, atrás no llega a la app de debajo.
  @override
  Future<bool> didPopRoute() async => value != null;

  /// Atrás predictivo (Android 14+): se queda con el gesto, así al soltarlo
  /// no se trata como un atrás normal. Las rutas de debajo no lo animan ni
  /// lo cierran porque [MandatoryUpdateOverlay] les quita esa transición.
  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) => value != null;
}

/// Pone la pantalla obligatoria. Si ya está puesta no hace nada: el splash y
/// el aviso al volver a la app la piden los dos. No se quita nunca.
void showMandatoryUpdate(
  AppUpdate update, {
  required Future<bool> Function() onUpdate,
}) {
  mandatoryUpdate.value ??= (update: update, onUpdate: onUpdate);
}

const _noBackGesture = PageTransitionsTheme(
  builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
);

/// Pinta la app y, si hay una actualización obligatoria, la pantalla encima.
/// La app sigue montada debajo, sin pintarse, sin toques ni foco.
class MandatoryUpdateOverlay extends StatelessWidget {
  const MandatoryUpdateOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: mandatoryUpdate,
    // El árbol de la app no cambia de lugar al abrirla: no pierde su estado.
    builder: (context, request, app) => Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: request != null,
          // Sin animar debajo: no gasta batería mientras no se ve.
          child: TickerMode(
            enabled: request == null,
            child: ExcludeFocus(
              excluding: request != null,
              // Las rutas de debajo animan el atrás predictivo y se cierran
              // solas al soltarlo, sin pasar por `didPopRoute`: con la
              // obligatoria, una transición sin ese gesto. Las páginas no
              // pierden su estado al cambiarla.
              child: Theme(
                data: request == null
                    ? Theme.of(context)
                    : Theme.of(
                        context,
                      ).copyWith(pageTransitionsTheme: _noBackGesture),
                child: app!,
              ),
            ),
          ),
        ),
        if (request != null)
          // El suyo: sus avisos no van a las pantallas de debajo, ni al revés.
          ScaffoldMessenger(
            child: MandatoryUpdateScreen(
              update: request.update,
              onUpdate: request.onUpdate,
            ),
          ),
      ],
    ),
    child: child,
  );
}

/// Actualización obligatoria (diseño C, "Pantalla de marca"). No se cierra:
/// ni con atrás ni con el gesto, y "Actualizar" abre la tienda y se queda.
class MandatoryUpdateScreen extends StatefulWidget {
  const MandatoryUpdateScreen({
    super.key,
    required this.update,
    required this.onUpdate,
  });

  static bool get isOpen => mandatoryUpdate.value != null;

  final AppUpdate update;

  /// `false` si no se pudo abrir la tienda.
  final Future<bool> Function() onUpdate;

  @override
  State<MandatoryUpdateScreen> createState() => _MandatoryUpdateScreenState();
}

class _MandatoryUpdateScreenState extends State<MandatoryUpdateScreen> {
  bool _opening = false;

  Future<void> _update() async {
    setState(() => _opening = true);
    final opened = await widget.onUpdate();
    if (!mounted) return;
    setState(() => _opening = false);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir la tienda. Intenta nuevamente.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final update = widget.update;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: palette.brandBackground,
            systemNavigationBarColor: palette.brandBackground,
          ),
      child: Scaffold(
        backgroundColor: palette.brandBackground,
        body: DecoratedBox(
          // Oscuro: brillo ámbar suave detrás de la ilustración.
          decoration: BoxDecoration(
            gradient: dark
                ? RadialGradient(
                    center: const Alignment(0, -0.45),
                    radius: 1.1,
                    colors: [
                      AppColores.primary.withValues(alpha: 0.14),
                      palette.brandBackground,
                    ],
                  )
                : null,
          ),
          child: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                        child: Column(
                          children: [
                            const RideWordmark(),
                            const SizedBox(height: 26),
                            const UpdateIllustration(),
                            const SizedBox(height: 22),
                            Text(
                              update.title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 26,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              update.message,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.45,
                                color: palette.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(height: 28),
                            AppButton(
                              label: 'Actualizar',
                              leading: Icons.system_update_alt_rounded,
                              loading: _opening,
                              onPressed: _update,
                            ),
                            const SizedBox(height: 12),
                            UpdateVersionLine(update: update),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ícono y "Ride".
class RideWordmark extends StatelessWidget {
  const RideWordmark({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    // Con la letra muy grande se achica en vez de salirse.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(size * 0.29),
            child: Image.asset(
              'assets/img/Ride_icon.png',
              width: size,
              height: size,
            ),
          ),
          SizedBox(width: size * 0.21),
          Text(
            'Ride',
            style: TextStyle(
              fontSize: size * 0.79,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
              color: context.palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// El carro y la moto de Ride sobre un halo ámbar. Se achica si no cabe.
class UpdateIllustration extends StatelessWidget {
  const UpdateIllustration({super.key, this.height = 230});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: FittedBox(
        child: SizedBox(
          width: 320,
          height: 230,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColores.primary.withValues(alpha: 0.45),
                      AppColores.primary.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.7],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                bottom: 0,
                child: Image.asset('assets/img/carro.png', width: 210),
              ),
              Positioned(
                right: 0,
                bottom: 6,
                child: Image.asset('assets/img/moto.png', width: 150),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Versión 1.0.14 · Tu versión 1.0.13", en gris y pequeño.
class UpdateVersionLine extends StatelessWidget {
  const UpdateVersionLine({super.key, required this.update});

  final AppUpdate update;

  @override
  Widget build(BuildContext context) => Text(
    update.versionLine,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: 12.5, color: context.palette.textSecondary),
  );
}
