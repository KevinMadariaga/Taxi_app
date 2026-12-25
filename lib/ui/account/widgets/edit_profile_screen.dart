import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/elegir_origen_imagen_sheet.dart';
import 'package:taxi_app/widgets/flip_preview_view.dart';

import '../view_models/edit_profile_view_model.dart';

/// Editar datos y foto. Se cierra con `true` si guardó.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.userId,
    required this.profile,
    this.isDriver = false,
  });

  final String userId;
  final AccountProfile profile;

  /// Muestra los datos de cobro (Nequi y transferencia).
  final bool isDriver;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _vm = EditProfileViewModel(
    userId: widget.userId,
    profile: widget.profile,
    isDriver: widget.isDriver,
    updateProfile: context.read(),
    status: context.read(),
    requests: context.read(),
  );

  late final _initial = _vm.initialForm;
  late final _firstName = TextEditingController(text: _initial.firstName);
  late final _lastName = TextEditingController(text: _initial.lastName);
  late final _phone = TextEditingController(text: _initial.phone);
  late final _nequi = TextEditingController(text: _initial.payments?.nequi);
  late final _bank = TextEditingController(text: _initial.payments?.bank);
  late final _account = TextEditingController(text: _initial.payments?.account);

  @override
  void dispose() {
    for (final c in [_firstName, _lastName, _phone, _nequi, _bank, _account]) {
      c.dispose();
    }
    _vm.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_vm.photoNeedsApproval && !await _confirmPhotoChange()) return;
    if (!mounted) return;
    final source = await mostrarElegirOrigenImagen(context);
    if (source == null) return;
    final problem = await _vm.pickPhoto(
      source,
      confirmFlip: (photo) async =>
          mounted ? await showFlipPreview(context, imageFile: photo) : null,
    );
    if (problem != null && mounted) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'Esa foto no sirve',
        mensaje: problem,
      );
    }
  }

  /// RF-25: antes de elegir la foto, para no hacerle tomar una que no quiere.
  Future<bool> _confirmPhotoChange() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          '¿Cambiar tu foto de perfil?',
          textAlign: TextAlign.center,
        ),
        content: Text(
          !widget.isDriver
              ? 'Si cambias tu foto, no podrás pedir viajes hasta que un '
                    'administrador apruebe la nueva y valide tu identidad '
                    'otra vez.'
              : _vm.commissionMode
              ? 'Si cambias tu foto, dejarás de recibir solicitudes hasta que '
                    'un administrador apruebe la nueva y tendrás que validar '
                    'tu identidad otra vez. Mientras tanto, los clientes '
                    'seguirán viendo tu foto aprobada.'
              : 'Si cambias tu foto, no podrás aceptar solicitudes hasta que '
                    'un administrador apruebe la nueva y valide tu identidad '
                    'otra vez. Te seguirán llegando mientras tanto.',
          textAlign: TextAlign.center,
        ),
        actions: [
          DialogActions(
            action: widget.isDriver ? 'Continuar' : 'Cambiar foto',
            onCancel: () => Navigator.of(ctx).pop(false),
            onAction: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _save() async {
    final form = (
      firstName: _firstName.text,
      lastName: _lastName.text,
      phone: _phone.text,
      payments: widget.isDriver
          ? PaymentAccounts(
              nequi: _nequi.text,
              bank: _bank.text,
              account: _account.text,
            )
          : null,
    );
    if (!_vm.hasChanges(form)) return Navigator.pop(context);
    await _vm.save.execute(form);
    if (!mounted) return;
    if (_vm.save.completed) {
      mostrarAvisoExito(
        context,
        titulo: 'Perfil actualizado',
        mensaje: 'Tus cambios quedaron guardados.',
      );
      if (_vm.mustValidate) {
        // RF-26: la foto nueva se valida ya; quien abrió esta pantalla
        // igual recibe `true` para recargar.
        Navigator.pushReplacementNamed(
          context,
          RutasApp.validarIdentidad,
          result: true,
        );
      } else {
        Navigator.pop(context, true);
      }
    } else if (_vm.save.error) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo guardar',
        mensaje: 'Revisa tu conexión e inténtalo de nuevo.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final palette = context.palette;
    const avatar = 104.0;
    final busy = _vm.busy;
    final lockReason = _vm.photoLockReason;
    final canPick = !busy && lockReason == null;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Editar perfil'),
      bottomNavigationBar: BarraAccionInferior(
        texto: 'Guardar cambios',
        icono: Icons.check_rounded,
        cargando: _vm.save.running,
        onPressed: busy ? null : _save,
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: canPick ? _pickPhoto : null,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppColores.brand400, AppColores.brand500],
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.background,
                          ),
                          child: ClipOval(
                            child: SizedBox.square(
                              dimension: avatar,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _Photo(
                                    file: _vm.photo,
                                    url: _vm.profile.photoUrl,
                                    cacheWidth: (avatar * dpr).round(),
                                    empty: ColoredBox(
                                      color: palette.grey200,
                                      child: Icon(
                                        Icons.person_rounded,
                                        size: avatar * 0.5,
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                  ),
                                  if (_vm.checkingFace)
                                    const ColoredBox(
                                      color: Colors.black45,
                                      child: Center(
                                        child: SizedBox(
                                          width: 28,
                                          height: 28,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 3,
                                            color: Colors.white,
                                          ),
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
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      onPressed: canPick ? _pickPhoto : null,
                      icon: const Icon(Icons.edit_rounded, size: 16),
                      label: Text(
                        _vm.checkingFace
                            ? 'Verificando tu rostro…'
                            : 'Cambiar foto',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: acentoMarca(context),
                        iconColor: AppColores.primary,
                      ),
                    ),
                  ),
                  if (lockReason != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              lockReason,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),
                  _group('Datos personales', [
                    _Field(
                      label: 'Nombre',
                      controller: _firstName,
                      icon: Icons.person_outline_rounded,
                      hint: 'Ej. Laura',
                      enabled: !_vm.save.running,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: [LengthLimitingTextInputFormatter(40)],
                    ),
                    _Field(
                      label: 'Apellido',
                      controller: _lastName,
                      icon: Icons.badge_outlined,
                      hint: 'Ej. Gómez',
                      enabled: !_vm.save.running,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: [LengthLimitingTextInputFormatter(40)],
                    ),
                  ]),
                  const SizedBox(height: 18),
                  _group('Contacto', [
                    _Field(
                      label: 'Celular',
                      controller: _phone,
                      icon: Icons.phone_iphone_rounded,
                      hint: '300 123 4567',
                      prefix: '+57',
                      maxWidth: 260,
                      enabled: !_vm.save.running,
                      keyboardType: TextInputType.phone,
                      action: widget.isDriver
                          ? TextInputAction.next
                          : TextInputAction.done,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                    ),
                  ]),
                  if (widget.isDriver) ...[
                    const SizedBox(height: 18),
                    _group('Datos de cobro', [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                        child: Text(
                          'Si el cliente paga por Nequi o transferencia, ve '
                          'este número en los detalles del viaje.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      _Field(
                        label: 'Nequi',
                        controller: _nequi,
                        icon: Icons.account_balance_wallet_outlined,
                        hint: '300 123 4567',
                        maxWidth: 260,
                        enabled: !_vm.save.running,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                      ),
                      _Field(
                        label: 'Banco',
                        controller: _bank,
                        icon: Icons.account_balance_outlined,
                        hint: 'Ej. Bancolombia',
                        enabled: !_vm.save.running,
                        textCapitalization: TextCapitalization.words,
                        inputFormatters: [LengthLimitingTextInputFormatter(40)],
                      ),
                      _Field(
                        label: 'Número de cuenta o llave',
                        controller: _account,
                        icon: Icons.tag_rounded,
                        hint: 'Cuenta, celular o llave',
                        maxWidth: 320,
                        enabled: !_vm.save.running,
                        action: TextInputAction.done,
                        inputFormatters: [LengthLimitingTextInputFormatter(40)],
                      ),
                    ]),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Título de sección + tarjeta con los campos (sin separadores: cada
  /// campo ya trae su propio borde).
  Widget _group(String title, List<Widget> fields) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: palette.textSecondary,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: fields,
          ),
        ),
      ],
    );
  }
}

/// La foto nueva si ya se eligió una; si no, la guardada.
class _Photo extends StatelessWidget {
  const _Photo({
    required this.file,
    required this.url,
    required this.cacheWidth,
    required this.empty,
  });

  final File? file;
  final String url;
  final int cacheWidth;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    if (file case final file?) {
      return Image.file(
        file,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
      );
    }
    if (url.isEmpty) return empty;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      errorWidget: (_, _, _) => empty,
    );
  }
}

/// Campo con label arriba y borde del tema.
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    required this.icon,
    required this.hint,
    required this.enabled,
    this.prefix,
    this.maxWidth = double.infinity,
    this.action = TextInputAction.next,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final String hint;
  final bool enabled;
  final String? prefix;

  /// Cuadro corto para datos cortos (celular, placa).
  final double maxWidth;
  final TextInputAction action;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            textInputAction: action,
            textCapitalization: textCapitalization,
            inputFormatters: inputFormatters,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontWeight: FontWeight.w400,
                color: palette.textSecondary.withValues(alpha: 0.7),
              ),
              constraints: BoxConstraints(maxWidth: maxWidth),
              prefixIcon: Icon(icon, size: 21, color: palette.textSecondary),
              prefixText: prefix == null ? null : '$prefix  ',
              prefixStyle: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
