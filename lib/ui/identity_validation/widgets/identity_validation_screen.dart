import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/account/widgets/edit_profile_screen.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/identity_validation_view_model.dart';

/// "Validar identidad" del conductor (spec 002) y del cliente (004):
/// autorización (sin casilla, 004 RF-12), foto de perfil propia, 3 fotos de
/// frente con la cámara (sin galería) y el estado de la revisión. Los textos
/// van por el modo de la cuenta (004 RF-15). No tiene campos de texto: el
/// teclado nunca se abre aquí.
class IdentityValidationScreen extends StatefulWidget {
  const IdentityValidationScreen({super.key, this.takePhoto});

  /// Solo para pruebas: reemplaza la cámara.
  final TakeFrontPhoto? takePhoto;

  @override
  State<IdentityValidationScreen> createState() =>
      _IdentityValidationScreenState();
}

class _IdentityValidationScreenState extends State<IdentityValidationScreen> {
  late final _vm = IdentityValidationViewModel(
    auth: context.read(),
    status: context.read(),
    identity: context.read(),
    users: context.read(),
    session: context.read(),
    takePhoto: widget.takePhoto,
  );

  @override
  void initState() {
    super.initState();
    _vm.start();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _toSupport() => Navigator.of(context).pushNamed(
    RutasApp.soporteChat,
    arguments: {'userType': _vm.isClient ? 'cliente' : 'conductor'},
  );

  Future<void> _decline() async {
    final support = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Sin autorización no podemos validarte',
          textAlign: TextAlign.center,
        ),
        content: Text(
          _vm.isClient
              ? 'No tomaremos ni enviaremos ninguna foto. Sin validar tu '
                    'identidad no puedes pedir viajes, pero puedes seguir '
                    'usando el resto de Ride. Si tienes dudas, escríbenos por '
                    'el chat de soporte.'
              : _vm.commissionMode
              ? 'No tomaremos ni enviaremos ninguna foto, y sin validar tu '
                    'identidad no recibirás solicitudes. Puedes seguir usando '
                    'tu cuenta, tu historial y el modo cliente. Si tienes '
                    'dudas, escríbenos por el chat de soporte.'
              : 'No tomaremos ni enviaremos ninguna foto. Sin validar tu '
                    'identidad no puedes aceptar solicitudes, aunque te sigan '
                    'llegando. Si tienes dudas, escríbenos por el chat de '
                    'soporte.',
          textAlign: TextAlign.center,
        ),
        actions: [
          DialogActions(
            cancel: 'Cerrar',
            action: 'Escribir a soporte',
            onCancel: () => Navigator.of(ctx).pop(false),
            onAction: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (support == true && mounted) _toSupport();
  }

  Future<void> _confirmWithdraw() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          '¿Retirar tu autorización?',
          textAlign: TextAlign.center,
        ),
        content: Text(
          'Borraremos las fotos que enviaste para validar tu identidad. No '
          '${_vm.isClient
              ? 'podrás pedir viajes'
              : _vm.commissionMode
              ? 'recibirás solicitudes'
              : 'podrás aceptar solicitudes'} '
          'hasta que vuelvas a autorizar y un administrador te valide. Los '
          'intentos que ya usaste no se recuperan.',
          textAlign: TextAlign.center,
        ),
        actions: [
          DialogActions(
            action: 'Retirar',
            danger: true,
            onCancel: () => Navigator.of(ctx).pop(false),
            onAction: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _vm.withdraw.execute();
    if (!mounted) return;
    if (_vm.withdraw.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo retirar',
        mensaje: '$error',
      );
    }
  }

  Future<void> _uploadProfilePhoto() async {
    final uid = _vm.userId;
    final account = _vm.account;
    if (uid == null || account == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditProfileScreen(
          userId: uid,
          profile: account,
          isDriver: !_vm.isClient,
        ),
      ),
    );
    if (mounted) await _vm.reloadAccount();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Validar identidad'),
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        if (_vm.failed) {
          return Center(
            child: SingleChildScrollView(
              child: LoadError(
                title: 'No pudimos cargar tu validación',
                loading: false,
                onRetry: _vm.retry,
              ),
            ),
          );
        }
        final step = _vm.step;
        if (step == IdentityStep.loading) {
          return const Center(child: CircularProgressIndicator());
        }
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  ...switch (step) {
                    IdentityStep.consent => _consent(),
                    IdentityStep.profilePhoto => _profilePhoto(),
                    IdentityStep.capture => _capture(),
                    IdentityStep.inReview => _inReview(),
                    IdentityStep.blocked => _blocked(),
                    IdentityStep.verified => _verified(),
                    IdentityStep.loading => const <Widget>[],
                  },
                  if (_vm.consented && step != IdentityStep.consent)
                    TextButton(
                      onPressed: _vm.withdraw.running ? null : _confirmWithdraw,
                      child: const Text('Retirar mi autorización'),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  // ── Pasos ────────────────────────────────────────────────────────────────

  List<Widget> _consent() => [
    if (_vm.isClient) ..._clientConsentText() else ..._driverConsentText(),
    if (_vm.consent.result case Error(:final error)) _ErrorText('$error'),
    AppButton(
      label: 'Autorizo y continuar',
      loading: _vm.consent.running,
      onPressed: _vm.consent.execute,
    ),
    AppButton(
      label: 'No autorizo',
      secondary: true,
      onPressed: _vm.consent.running ? null : _decline,
    ),
  ];

  /// 004 RF-25: para qué, qué haremos, quién las ve, cuánto y cómo retirar.
  List<Widget> _clientConsentText() => const [
    _Header(
      icon: Icons.verified_user_outlined,
      title: 'Valida tu identidad',
      message:
          'Para cuidar a conductores y pasajeros, en Ride cada persona que '
          'pide un viaje confirma que es la de su foto de perfil.',
    ),
    _Card(
      children: [
        _Point(
          icon: Icons.photo_camera_front_outlined,
          title: 'Qué haremos',
          text:
              'Te tomarás 3 fotos de tu cara con la cámara, en este momento. '
              'Un administrador de Ride las comparará a ojo con tu foto de '
              'perfil. No usamos reconocimiento facial automático.',
        ),
        _Point(
          icon: Icons.visibility_outlined,
          title: 'Quién las ve',
          text:
              'Solo los administradores de Ride. No las ven los conductores ni '
              'otros usuarios, y no las compartimos con nadie.',
        ),
        _Point(
          icon: Icons.delete_outline_rounded,
          title: 'Cuánto se guardan',
          text:
              'Borramos estas fotos en cuanto el administrador decide. '
              'Guardamos tu foto de perfil aprobada mientras tengas tu cuenta.',
        ),
        _Point(
          icon: Icons.undo_rounded,
          title: 'Retirar tu autorización',
          text:
              'Puedes retirar tu autorización cuando quieras desde Cuenta. Si '
              'lo haces, borraremos las fotos y no podrás pedir viajes hasta '
              'validarte de nuevo.',
        ),
      ],
    ),
  ];

  List<Widget> _driverConsentText() => [
    const _Header(
      icon: Icons.verified_user_outlined,
      title: 'Validar tu identidad',
      message:
          'Para que los pasajeros viajen tranquilos, un administrador de Ride '
          'comprueba que eres la persona de tu foto de perfil. Antes '
          'necesitamos tu autorización para usar tus fotos.',
    ),
    const _Card(
      children: [
        _Point(
          icon: Icons.photo_camera_front_outlined,
          title: 'Qué fotos',
          text:
              '3 fotos de tu cara, de frente, que tomas ahora con la cámara '
              'del teléfono. No usamos fotos guardadas.',
        ),
        _Point(
          icon: Icons.fact_check_outlined,
          title: 'Para qué',
          text:
              'Solo para compararlas con tu foto de perfil y validar tu '
              'identidad como conductor.',
        ),
        _Point(
          icon: Icons.visibility_outlined,
          title: 'Quién las ve',
          text:
              'Solo los administradores de Ride. Los pasajeros y otros '
              'conductores nunca las ven.',
        ),
        _Point(
          icon: Icons.delete_outline_rounded,
          title: 'Cuánto tiempo se guardan',
          text:
              'Se borran en cuanto un administrador revisa tu envío. Puedes '
              'retirar tu autorización cuando quieras y también se borran.',
        ),
      ],
    ),
    _Note(
      _vm.commissionMode
          ? 'Mientras tu identidad no esté validada no recibes solicitudes. '
                'Puedes seguir usando tu cuenta, tu historial, el soporte y el '
                'modo cliente.'
          : 'La validación es obligatoria para aceptar solicitudes, y pronto '
                'lo será también para recibirlas. Si te validas ahora, no '
                'tendrás que hacer nada más cuando lo sea.',
    ),
  ];

  List<Widget> _profilePhoto() => [
    const _Header(
      icon: Icons.account_circle_outlined,
      title: 'Primero, tu foto de perfil',
      message:
          'Con ella comparamos las fotos que vas a tomar. Debe ser una foto '
          'tuya, subida en Ride, donde se vea solo tu cara. La foto de tu '
          'cuenta de Google o Apple no sirve.',
    ),
    const _Note('Esto no gasta ningún intento.'),
    AppButton(
      label: 'Subir foto de perfil',
      leading: Icons.photo_camera_outlined,
      onPressed: _uploadProfilePhoto,
    ),
  ];

  List<Widget> _capture() {
    final taken = _vm.captures.length;
    final busy = _vm.capture.running || _vm.submit.running;
    return [
      if (_vm.rejection case final rejection?
          when _vm.identity == IdentityState.rejected)
        _RejectionCard(
          rejection: rejection,
          attemptsLeft: _vm.attemptsLeft,
          isClient: _vm.isClient,
        ),
      const _Header(
        icon: Icons.photo_camera_front_outlined,
        title: 'Toma 3 fotos de tu cara',
        message:
            'Las tomas ahora con la cámara frontal. Un administrador las '
            'compara con tu foto de perfil.',
      ),
      const _Card(
        children: [
          _Point(
            icon: Icons.wb_sunny_outlined,
            text: 'De frente y con buena luz.',
          ),
          _Point(
            icon: Icons.face_retouching_off_outlined,
            text: 'Sin gafas oscuras, casco ni tapabocas.',
          ),
          _Point(
            icon: Icons.person_outline_rounded,
            text: 'Solo tú en la foto.',
          ),
        ],
      ),
      Row(
        spacing: 12,
        children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: _Slot(index: i, photo: i < taken ? _vm.captures[i] : null),
            ),
        ],
      ),
      if (_vm.capture.result case Error(:final error)) _ErrorText('$error'),
      if (_vm.submit.result case Error(:final error)) _ErrorText('$error'),
      if (taken < 3)
        AppButton(
          label: 'Tomar foto ${taken + 1} de 3',
          leading: Icons.photo_camera_outlined,
          loading: _vm.capture.running,
          onPressed: busy ? null : _vm.capture.execute,
        )
      else
        AppButton(
          label: 'Enviar fotos',
          loading: _vm.submit.running,
          onPressed: busy ? null : _vm.submit.execute,
        ),
      if (taken > 0)
        AppButton(
          label: 'Tomarlas de nuevo',
          secondary: true,
          onPressed: busy ? null : _vm.restart,
        ),
    ];
  }

  List<Widget> _inReview() => [
    _Header(
      icon: Icons.hourglass_top_rounded,
      title: 'Tus fotos están en revisión',
      message:
          'Un administrador las comparará con tu foto de perfil y te '
          'avisaremos cuando termine. ${_vm.isClient
              ? 'Mientras tanto puedes usar Ride, pero no pedir viajes.'
              : _vm.commissionMode
              ? 'Mientras tanto no recibes solicitudes.'
              : 'Mientras tanto te siguen llegando solicitudes, pero no puedes aceptarlas.'}',
    ),
    AppButton(label: 'Entendido', onPressed: () => Navigator.pop(context)),
  ];

  List<Widget> _blocked() => [
    const _Header(
      icon: Icons.lock_outline_rounded,
      title: 'Validación bloqueada',
      message:
          'Usaste los 3 intentos. Escríbenos por el chat de soporte para '
          'revisar tu caso y continuar.',
    ),
    if (_vm.rejection case final rejection?)
      _Card(
        children: [
          _Point(
            icon: Icons.info_outline_rounded,
            title: 'Último motivo',
            text: rejection.reason,
          ),
        ],
      ),
    AppButton(
      label: 'Escribir a soporte',
      leading: Icons.support_agent_rounded,
      onPressed: _toSupport,
    ),
  ];

  List<Widget> _verified() => [
    _Header(
      icon: Icons.verified_rounded,
      title: 'Identidad validada',
      message: _vm.isClient
          ? 'Ya puedes pedir viajes.'
          : !_vm.isActivated
          ? 'Para conducir, falta aprobar tu registro de conductor.'
          : _vm.commissionMode
          ? 'Ya puedes recibir solicitudes.'
          : 'Ya puedes aceptar solicitudes.',
    ),
    AppButton(
      label: 'Volver al inicio',
      onPressed: () => Navigator.pop(context),
    ),
  ];
}

// ── Piezas ─────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      spacing: 10,
      children: [
        Icon(icon, size: 48, color: AppColores.primary),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15.5,
            height: 1.4,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: children,
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text, this.title});

  final IconData icon;
  final String? title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Icon(icon, size: 22, color: AppColores.primary),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              if (title case final title?)
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              Text(
                text,
                style: TextStyle(
                  height: 1.35,
                  color: title == null
                      ? palette.textPrimary
                      : palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: 14,
      height: 1.35,
      fontWeight: FontWeight.w600,
      color: context.palette.textSecondary,
    ),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = context.palette.errorText;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Icon(Icons.error_outline_rounded, size: 20, color: color),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

/// Una de las 3 fotos: la tomada o el lugar que le falta.
class _Slot extends StatelessWidget {
  const _Slot({required this.index, required this.photo});

  final int index;
  final Uint8List? photo;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bytes = photo;
    return AspectRatio(
      aspectRatio: 3 / 4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border.all(color: palette.borderSubtle, width: 1.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: bytes == null
              ? Center(
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: palette.textSecondary,
                    ),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    // Se decodifica al tamaño de la casilla, no completa.
                    LayoutBuilder(
                      builder: (context, box) => Image.memory(
                        bytes,
                        fit: BoxFit.cover,
                        cacheWidth:
                            (box.maxWidth *
                                    MediaQuery.devicePixelRatioOf(context))
                                .round(),
                        semanticLabel: 'Foto ${index + 1}',
                      ),
                    ),
                    const Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.check_circle_rounded,
                          color: AppColores.primary,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Motivo del rechazo, intentos y cómo corregir, sin acusar (RF-19).
class _RejectionCard extends StatelessWidget {
  const _RejectionCard({
    required this.rejection,
    required this.attemptsLeft,
    required this.isClient,
  });

  final IdentityRejection rejection;
  final int attemptsLeft;

  /// Al cliente no se le habla de vehículo ni placa (004 RF-14).
  final bool isClient;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return _Card(
      children: [
        Text(
          rejection.byPhotos
              ? 'Tus fotos no se pudieron aprobar'
              : 'Revisa tus datos',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
        Text(
          rejection.reason,
          style: TextStyle(height: 1.35, color: palette.textPrimary),
        ),
        Text(
          rejection.byPhotos
              ? 'Toma las fotos de nuevo siguiendo las indicaciones. Si tu '
                    'foto de perfil no se ve bien, cámbiala primero.'
              : isClient
              ? 'Corrige tus datos en Cuenta y envía las fotos de nuevo. Este '
                    'rechazo no gastó un intento.'
              : 'Corrige tus datos, tu vehículo o tu placa en Cuenta y envía '
                    'las fotos de nuevo. Este rechazo no gastó un intento.',
          style: TextStyle(height: 1.35, color: palette.textSecondary),
        ),
        Text(
          attemptsLeft == 1
              ? 'Te queda 1 intento'
              : 'Te quedan $attemptsLeft intentos',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
      ],
    );
  }
}
