import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';
import 'package:taxi_app/ui/app_update/widgets/update_available_dialog.dart';
import 'package:taxi_app/ui/splash/view_models/splash_view_model.dart';

/// Primera pantalla: la marca mientras se decide a dónde entra el usuario.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.screenFor});

  /// La pantalla de cada resultado del arranque. La decide `routing/`: el
  /// splash no conoce las demás pantallas.
  final Widget Function(StartupSession session) screenFor;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final _vm = SplashViewModel(
    updates: context.read(),
    resolveStartup: context.read(),
  );

  late final AnimationController _entrance;
  late final AnimationController _pulse;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _textFade;

  @override
  void initState() {
    super.initState();

    // Entrada (una sola vez): logo aparece con fade + escala, luego el texto.
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _logoFade = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(
        parent: _entrance,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),
      ),
    );
    _textFade = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.45, 1.0, curve: Curves.easeIn),
    );
    _entrance.forward();

    // Pulso continuo y sutil del logo: comunica "cargando" sin peso.
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _start();
  }

  @override
  void dispose() {
    _entrance.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _passUpdate() || !mounted) return;
    final session = await _vm.resolve();
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (!session.isSignedIn) {
      navigator.pushReplacementNamed(RutasApp.login);
      return;
    }
    navigator.pushReplacement(
      MaterialPageRoute<void>(builder: (_) => widget.screenFor(session)),
    );
  }

  /// `false` si no puede entrar: la obligatoria se queda encima para siempre.
  Future<bool> _passUpdate() async {
    final update = await _vm.checkUpdate();
    if (update == null) return true;
    if (!mounted) return false;
    if (update.isMandatory) {
      showMandatoryUpdate(update, onUpdate: () => _vm.openStore(update));
      return false;
    }
    if (!await showUpdateDialog(context, update)) return true;
    final opened = await _vm.openStore(update);
    if (mounted && !opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir la tienda. Intenta nuevamente.'),
        ),
      );
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    // El wordmark (ícono + "IDE" en un solo PNG, proporción ancha ~3:1) se
    // dimensiona por ancho, acotado para que no se vea ni chico ni desbordado
    // en tablets.
    final double logoWidth = (MediaQuery.of(context).size.width * 0.48).clamp(
      160.0,
      260.0,
    );

    return Scaffold(
      // El splash nativo (launch screen) es blanco fijo — con tema oscuro
      // hay un flash breve blanco→oscuro al pasar a este Scaffold, pero es
      // mejor que dejar esta pantalla blanca mientras el resto de la app
      // navega en oscuro.
      backgroundColor: context.palette.background,
      body: Stack(
        children: [
          // ── Logo + marca: centrados en el medio exacto de la pantalla ──
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FadeTransition(
                  opacity: _logoFade,
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.97, end: 1.03).animate(
                        CurvedAnimation(
                          parent: _pulse,
                          curve: Curves.easeInOut,
                        ),
                      ),
                      child: Image.asset(
                        'assets/img/RIDE_transparent.png',
                        width: logoWidth,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.local_taxi_rounded,
                          size: logoWidth * 0.4,
                          color: AppColores.primary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FadeTransition(
                  opacity: _textFade,
                  child: Column(
                    children: [
                      Text(
                        AppConstants.splashMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: context.palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Indicador de carga anclado abajo ──────────────────────────
          // Padding = inset real de la barra de navegación (gestos/3 botones)
          // + margen, para que SIEMPRE quede por encima de la barra de Android
          // en modo edge-to-edge y se vea completa.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewPaddingOf(context).bottom + 28,
              ),
              child: Center(
                child: FadeTransition(
                  opacity: _textFade,
                  child: SizedBox(
                    width: 130,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        minHeight: 3.5,
                        backgroundColor: AppColores.primary.withValues(
                          alpha: 0.18,
                        ),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColores.primary,
                        ),
                      ),
                    ),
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
