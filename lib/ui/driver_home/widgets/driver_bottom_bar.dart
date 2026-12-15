import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

import 'driver_home_navigation.dart';

/// "Más opciones", Mapa y Tú. Las dos de los lados abren algo encima y al
/// cerrarlo la selección vuelve a Mapa.
class DriverBottomBar extends StatefulWidget {
  const DriverBottomBar({super.key});

  @override
  State<DriverBottomBar> createState() => _DriverBottomBarState();
}

class _DriverBottomBarState extends State<DriverBottomBar> {
  static const _map = 1;
  int _index = _map;

  Future<void> _onTap(int index) async {
    if (index == _map) return;
    setState(() => _index = index);
    await (index == 0
        ? showDriverMenu(context)
        : DriverHomeNavigation.toProfile(context));
    if (mounted) setState(() => _index = _map);
  }

  @override
  Widget build(BuildContext context) => BottomNavigationBar(
    currentIndex: _index,
    selectedItemColor: AppColores.primary,
    unselectedItemColor: context.palette.textSecondary,
    items: const [
      BottomNavigationBarItem(icon: Icon(Icons.menu), label: 'Más opciones'),
      BottomNavigationBarItem(icon: Icon(Icons.map), label: 'Mapa'),
      BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Tú'),
    ],
    onTap: _onTap,
  );
}

Future<void> showDriverMenu(BuildContext context) {
  final options = <(IconData, String, Future<void> Function(BuildContext))>[
    (Icons.security, 'Seguridad', DriverHomeNavigation.toSafety),
    (Icons.help_outline, 'Ayuda', DriverHomeNavigation.toHelp),
    (Icons.support_agent, 'Soporte', DriverHomeNavigation.toSupport),
    (
      Icons.notifications_none,
      'Notificaciones',
      DriverHomeNavigation.toNotifications,
    ),
    (Icons.comment_outlined, 'Comentarios', DriverHomeNavigation.toComments),
    (Icons.history, 'Historial', DriverHomeNavigation.toHistory),
  ];
  return showModalBottomSheet<void>(
    context: context,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
    ),
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (icon, title, open) in options)
              ListTile(
                leading: Icon(icon),
                title: Text(title),
                onTap: () {
                  Navigator.of(sheet).pop();
                  open(context);
                },
              ),
          ],
        ),
      ),
    ),
  );
}
