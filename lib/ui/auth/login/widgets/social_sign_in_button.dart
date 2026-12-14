import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Botón de acceso con Google o Apple, con la carga dentro del propio botón.
class SocialSignInButton extends StatelessWidget {
  const SocialSignInButton({
    super.key,
    required this.label,
    required this.leading,
    required this.onTap,
    required this.loading,
    required this.enabled,
    required this.filled,
  });

  final String label;
  final Widget leading;
  final VoidCallback onTap;
  final bool loading;
  final bool enabled;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final Color bg = filled ? Colors.black : context.palette.surface;
    final Color fg = filled ? Colors.white : context.palette.textPrimary;

    return SizedBox(
      height: 54,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        elevation: filled ? 0 : 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: filled
                  ? null
                  : Border.all(color: context.palette.grey300, width: 1.4),
            ),
            child: Center(
              child: loading
                  ? SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        valueColor: AlwaysStoppedAnimation<Color>(fg),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(opacity: enabled ? 1 : 0.5, child: leading),
                        const SizedBox(width: 12),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: fg.withValues(alpha: enabled ? 1 : 0.5),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
