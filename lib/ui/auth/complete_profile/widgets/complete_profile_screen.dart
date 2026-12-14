import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/helpers/responsive_helper.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/auth/complete_profile/view_models/complete_profile_view_model.dart';
import 'package:taxi_app/ui/auth/complete_profile/view_models/profile_form_validator.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/avatar_picker.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/photo_tips.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/profile_text_field.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/shake.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/step_header.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/step_progress.dart';
import 'package:taxi_app/widgets/elegir_origen_imagen_sheet.dart';
import 'package:taxi_app/widgets/flip_preview_view.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';

/// Registro / completar perfil del cliente (Google / Apple), en tres pasos:
/// nombre y apellido → celular → foto. Prefijado con el nombre del proveedor
/// cuando lo entrega. La foto es obligatoria: ni Google ni Apple la guardan
/// en `usuarios/{uid}` (ver `UserFirestoreService.ensureClientProfile`), así
/// que un alta nueva siempre llega acá sin foto previa.
///
/// Sin AppBar de color: el naranja de marca queda solo en lo accionable
/// (foco, botón, progreso). Una barra naranja fija competía con el botón
/// principal y en modo oscuro era el único bloque claro de la pantalla.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({
    super.key,
    required this.uid,
    this.initialFirstName,
    this.initialLastName,
    this.initialPhone,
    this.initialEmail,
  });

  final String uid;
  final String? initialFirstName;
  final String? initialLastName;
  final String? initialPhone;
  final String? initialEmail;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  late final TextEditingController _firstNameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final Map<ProfileField, FocusNode> _focusNodes;

  CompleteProfileViewModel? _vm;
  bool _hydratedFromData = false;

  /// Paso mostrado en el frame anterior: decide si la transición entra por
  /// la derecha (avanzar) o por la izquierda (volver).
  int _previousStep = 0;

  @override
  void initState() {
    super.initState();
    _firstNameController = TextEditingController(
      text: widget.initialFirstName ?? '',
    );
    _lastNameController = TextEditingController(
      text: widget.initialLastName ?? '',
    );
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
    _phoneController = TextEditingController(
      text: normalizePhone10(widget.initialPhone),
    );
    _focusNodes = {
      for (final c in [
        ProfileField.firstName,
        ProfileField.lastName,
        ProfileField.phone,
      ])
        c: FocusNode()..addListener(() => _onFocusChange(c)),
    };
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  ProfileForm _form(CompleteProfileViewModel vm) => ProfileForm(
    firstName: _firstNameController.text,
    lastName: _lastNameController.text,
    phone: _resolvePhoneForSubmit(vm),
    hasPhoto: vm.hasPhoto,
  );

  void _onFocusChange(ProfileField field) {
    final vm = _vm;
    if (vm == null || _focusNodes[field]!.hasFocus) return;
    vm.markVisited(field, _form(vm));
  }

  void _onType() {
    final vm = _vm;
    if (vm == null) return;
    vm.revalidate(_form(vm));
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<CompleteProfileViewModel>(
      create: (context) => CompleteProfileViewModel(
        uid: widget.uid,
        users: context.read(),
        completeProfile: context.read(),
      )..load.execute(),
      child: Consumer<CompleteProfileViewModel>(
        builder: (context, vm, _) {
          _vm = vm;
          _hydrateFieldsFromRemote(vm);
          final palette = context.palette;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final forward = vm.step >= _previousStep;
          _previousStep = vm.step;

          return PopScope(
            // Atrás (gesto o botón del sistema) vuelve un paso; solo en el
            // primero sale de la pantalla.
            canPop: vm.step == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _goBack(vm);
            },
            child: Scaffold(
              backgroundColor: palette.background,
              appBar: AppBar(
                backgroundColor: palette.background,
                foregroundColor: palette.textPrimary,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                systemOverlayStyle: isDark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark,
                leading: vm.step > 0
                    ? IconButton(
                        tooltip: 'Paso anterior',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: vm.saving ? null : () => _goBack(vm),
                      )
                    : null,
                title: StepProgress(
                  step: vm.step,
                  total: CompleteProfileViewModel.steps.length,
                ),
                titleSpacing: vm.step > 0 ? 0 : null,
                actions: const [SizedBox(width: 20)],
              ),
              body: vm.load.running
                  ? const Center(child: CircularProgressIndicator())
                  : SafeArea(
                      top: false,
                      child: Column(
                        children: [
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 320),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, anim) {
                                final entering = child.key == ValueKey(vm.step);
                                final from = (entering == forward)
                                    ? 0.25
                                    : -0.25;
                                return FadeTransition(
                                  opacity: anim,
                                  child: SlideTransition(
                                    position: Tween(
                                      begin: Offset(from, 0),
                                      end: Offset.zero,
                                    ).animate(anim),
                                    child: child,
                                  ),
                                );
                              },
                              child: KeyedSubtree(
                                key: ValueKey(vm.step),
                                child: _buildScroll(context, vm),
                              ),
                            ),
                          ),
                          // Con el teclado abierto la barra se oculta: si no, subiría pegada
                          // al teclado. El contenido está anclado arriba, así que al abrirse
                          // el teclado nada se mueve; el scroll solo lleva el campo con foco
                          // a la vista si quedó tapado. Se continúa con "Siguiente"/"Listo".
                          if (MediaQuery.viewInsetsOf(context).bottom == 0)
                            _buildBottomBar(context, vm),
                        ],
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScroll(BuildContext context, CompleteProfileViewModel vm) {
    final resp = ResponsiveHelper.getResponsiveData(context);
    final isMobile = resp.deviceType == DeviceType.mobile;
    final horizontal = isMobile ? resp.screenWidth * 0.06 : 32.0;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isMobile ? 520 : 560),
          child: switch (vm.step) {
            0 => _nameStep(context, vm, isMobile),
            1 => _phoneStep(context, vm, isMobile),
            _ => _photoStep(context, vm, isMobile),
          },
        ),
      ),
    );
  }

  Widget _step({
    required bool isMobile,
    required IconData icon,
    required String title,
    required String description,
    required List<Widget> content,
  }) {
    var order = 0;
    Widget fadeIn(Widget child) => _FadeSlideIn(order: order++, child: child);
    // Errores que no son de un campo (red, subida de foto, carga inicial):
    // los de campo ya se ven bajo cada campo.
    final banner = _vm?.errorMessage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fadeIn(
          StepHeader(
            icon: icon,
            title: title,
            description: description,
            isMobile: isMobile,
          ),
        ),
        SizedBox(height: isMobile ? 26 : 32),
        for (final w in content) fadeIn(w),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          child: banner == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: _InlineError(message: banner),
                ),
        ),
      ],
    );
  }

  Widget _nameStep(
    BuildContext context,
    CompleteProfileViewModel vm,
    bool isMobile,
  ) {
    final valid = vm.validFields(_form(vm));
    return _step(
      isMobile: isMobile,
      icon: Icons.waving_hand_rounded,
      title: '¿Cómo te llamas?',
      description:
          'Así te verá el conductor cuando acepte tu viaje. Escríbelos como '
          'aparecen en tu documento.',
      content: [
        ProfileTextField(
          label: 'Nombre',
          description:
              'Tu primer nombre, o los dos si así te conocen. '
              'Solo letras.',
          controller: _firstNameController,
          focusNode: _focusNodes[ProfileField.firstName]!,
          enabled: !vm.saving,
          icon: Icons.person_outline_rounded,
          hint: 'Ej. Laura',
          error: vm.errorFor(ProfileField.firstName),
          valid: valid.contains(ProfileField.firstName),
          trigger: vm.failedAttempts,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          inputFormatters: [LengthLimitingTextInputFormatter(40)],
          onChanged: (_) => _onType(),
          onSubmitted: (_) =>
              _focusNodes[ProfileField.lastName]!.requestFocus(),
        ),
        const SizedBox(height: 18),
        ProfileTextField(
          label: 'Apellido',
          description: 'Tu primer apellido. Solo letras.',
          controller: _lastNameController,
          focusNode: _focusNodes[ProfileField.lastName]!,
          enabled: !vm.saving,
          icon: Icons.badge_outlined,
          hint: 'Ej. Gómez',
          error: vm.errorFor(ProfileField.lastName),
          valid: valid.contains(ProfileField.lastName),
          trigger: vm.failedAttempts,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          inputFormatters: [LengthLimitingTextInputFormatter(40)],
          onChanged: (_) => _onType(),
          onSubmitted: (_) => _continue(context, vm),
        ),
      ],
    );
  }

  Widget _phoneStep(
    BuildContext context,
    CompleteProfileViewModel vm,
    bool isMobile,
  ) {
    return _step(
      isMobile: isMobile,
      icon: Icons.phone_iphone_rounded,
      title: 'Tu número de celular',
      description:
          'El conductor podrá llamarte si no te encuentra en el punto de '
          'recogida. No lo compartimos con nadie más.',
      content: [
        ProfileTextField(
          label: 'Celular',
          description: '10 dígitos, sin el +57 ni espacios. Ej. 3001234567.',
          controller: _phoneController,
          focusNode: _focusNodes[ProfileField.phone]!,
          enabled: !vm.saving,
          icon: Icons.phone_iphone_rounded,
          hint: '300 123 4567',
          prefix: '+57',
          error: vm.errorFor(ProfileField.phone),
          valid: vm.validFields(_form(vm)).contains(ProfileField.phone),
          trigger: vm.failedAttempts,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          onChanged: (_) => _onType(),
          onSubmitted: (_) => _continue(context, vm),
        ),
      ],
    );
  }

  Widget _photoStep(
    BuildContext context,
    CompleteProfileViewModel vm,
    bool isMobile,
  ) {
    final palette = context.palette;
    final file = vm.selectedImage != null ? File(vm.selectedImage!.path) : null;
    // Una foto ya guardada en `usuarios/{uid}.foto` (de un intento anterior
    // de completar el perfil, nunca del proveedor Google/Apple — ninguno de
    // los dos la entrega) cuenta como válida: es lo que `save`
    // acepta cuando no se pudo tomar una nueva.
    final previousPhotoUrl = vm.hasPreviousPhoto
        ? vm.currentUser?.photoUrl
        : null;
    final photoError = vm.errorFor(ProfileField.photo);

    return _step(
      isMobile: isMobile,
      icon: Icons.face_retouching_natural_rounded,
      title: 'Tu foto de perfil',
      description:
          'El conductor la verá para reconocerte al recogerte. Usa una foto '
          'tuya, de frente, con buena luz y sin gafas oscuras ni gorra.',
      content: [
        Shake(
          active: photoError != null,
          trigger: vm.failedAttempts,
          child: Column(
            children: [
              AvatarPicker(
                selectedFile: file,
                networkUrl: previousPhotoUrl,
                enabled: !vm.saving && !vm.validatingFace,
                validating: vm.validatingFace,
                hasError: photoError != null,
                size: isMobile ? 150 : 170,
                onTap: () => _pickPhoto(vm),
              ),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  photoError ??
                      (vm.validatingFace
                          ? 'Verificando tu rostro…'
                          : vm.hasPhoto
                          ? 'Toca la foto para cambiarla'
                          : 'Toca el círculo para tomar o elegir tu foto'),
                  key: ValueKey(
                    photoError ?? '${vm.hasPhoto}${vm.validatingFace}',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: photoError != null
                        ? AppColores.error
                        : palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const PhotoTips(),
      ],
    );
  }

  Widget _buildBottomBar(BuildContext context, CompleteProfileViewModel vm) {
    final palette = context.palette;
    final resp = ResponsiveHelper.getResponsiveData(context);
    final isMobile = resp.deviceType == DeviceType.mobile;
    final horizontal = isMobile ? resp.screenWidth * 0.06 : 32.0;
    final isLast = vm.isLastStep;

    return Container(
      padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 14),
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(top: BorderSide(color: palette.borderSubtle)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isMobile ? 520 : 560),
          child: AppButton(
            label: isLast ? 'Crear mi cuenta' : 'Continuar',
            icon: isLast ? Icons.check_rounded : Icons.arrow_forward_rounded,
            height: isMobile ? 54 : 58,
            loading: vm.saving,
            onPressed: vm.saving || vm.validatingFace
                ? null
                : () => _continue(context, vm),
          ),
        ),
      ),
    );
  }

  void _hydrateFieldsFromRemote(CompleteProfileViewModel vm) {
    if (_hydratedFromData) return;
    final user = vm.currentUser;
    if (user == null) return;

    if (_firstNameController.text.trim().isEmpty && user.firstName.isNotEmpty) {
      _firstNameController.text = user.firstName;
    }
    if (_lastNameController.text.trim().isEmpty && user.lastName.isNotEmpty) {
      _lastNameController.text = user.lastName;
    }
    if (_emailController.text.trim().isEmpty &&
        (user.email ?? '').trim().isNotEmpty) {
      _emailController.text = user.email!.trim();
    }
    if (_phoneController.text.trim().isEmpty && user.phone.isNotEmpty) {
      _phoneController.text = normalizePhone10(user.phone);
    }
    _hydratedFromData = true;
  }

  void _goBack(CompleteProfileViewModel vm) {
    FocusScope.of(context).unfocus();
    vm.goBack();
  }

  /// "Continuar" en los pasos 1-2; "Crear mi cuenta" en el último.
  Future<void> _continue(
    BuildContext context,
    CompleteProfileViewModel vm,
  ) async {
    if (!vm.isLastStep) {
      final pending = vm.advance(_form(vm));
      if (pending != null) {
        HapticFeedback.mediumImpact();
        _focusNodes[pending]?.requestFocus();
        return;
      }
      FocusScope.of(context).unfocus();
      // El celular se escribe apenas entra el paso: se abre el teclado solo
      // cuando la transición ya terminó, para no cortarla.
      if (vm.step == 1) {
        Future.delayed(const Duration(milliseconds: 340), () {
          if (mounted) _focusNodes[ProfileField.phone]!.requestFocus();
        });
      }
      return;
    }

    FocusScope.of(context).unfocus();
    await vm.save.execute((
      firstName: _firstNameController.text,
      lastName: _lastNameController.text,
      phone: _resolvePhoneForSubmit(vm),
      email: _emailController.text,
    ));

    if (!context.mounted) return;

    // Si falla, el VM ya dejó el error a la vista: bajo el campo (y llevó
    // al paso que falta) o en el banner (red, subida de foto).
    if (!vm.save.completed) {
      HapticFeedback.mediumImpact();
      return;
    }

    unawaited(
      navigateWithIntermediateLoader(
        context: context,
        title: 'Registro completado',
        subtitle: '¡Bienvenido a Ride!',
        icon: Icons.how_to_reg_rounded,
        delay: const Duration(milliseconds: 2200),
        clearStackOnNext: true,
        nextRouteName: RutasApp.clienteInicio,
        nextArguments: {'authUid': widget.uid},
      ),
    );
  }

  /// Los diálogos (cámara o galería, voltear la foto) son de la vista; el
  /// ViewModel hace el resto (rostro, recorte) sin `BuildContext`.
  Future<void> _pickPhoto(CompleteProfileViewModel vm) async {
    final source = await mostrarElegirOrigenImagen(context);
    if (source == null || !mounted) return;
    await vm.pickPhoto(
      source,
      confirmFlip: (photo) async =>
          mounted ? showFlipPreview(context, imageFile: photo) : null,
    );
  }

  String _resolvePhoneForSubmit(CompleteProfileViewModel vm) {
    final fromInput = normalizePhone10(_phoneController.text);
    if (fromInput.isNotEmpty) return fromInput;
    final fromUser = normalizePhone10(vm.currentUser?.phone);
    if (fromUser.isNotEmpty) return fromUser;
    return normalizePhone10(widget.initialPhone);
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColores.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColores.error.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: AppColores.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: context.palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Entrada escalonada: cada bloque sube y aparece un poco después del
/// anterior. Respeta "reducir movimiento" del sistema.
class _FadeSlideIn extends StatelessWidget {
  const _FadeSlideIn({required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    const stepMs = 70;
    const durationMs = 420;
    final start = order * stepMs;
    final total = start + durationMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (context, t, child) {
        final local = Curves.easeOutCubic.transform(
          ((t * total - start) / durationMs).clamp(0.0, 1.0),
        );
        return Opacity(
          opacity: local,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - local)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
