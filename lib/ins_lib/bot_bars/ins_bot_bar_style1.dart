import 'package:flutter/material.dart';

import '../../data/data_holder.dart';

/// =====================================================================
/// InsBotBarStyle1 — BARRA DE NAVEGACIÓN INFERIOR REUTILIZABLE (5 PESTAÑAS)
/// ---------------------------------------------------------------------
/// Componente de barra de navegación inferior con 5 pestañas:
///   0 Principal -> "/home"
///   1 Mesas MTG -> "/edit_profile"
///   2 Mapa      -> "/mapa"
///   3 Contactos -> "/conversaciones"
///   4 Mazos     -> "/mazos"
/// =====================================================================
class InsBotBarStyle1 extends StatefulWidget {
  final bool blBadge1;
  final String sBadge2;
  final int iBarIndex;

  const InsBotBarStyle1({
    super.key,
    this.blBadge1 = false,
    required this.sBadge2,
    required this.iBarIndex,
  });

  @override
  State<InsBotBarStyle1> createState() => _InsBotBarStyle1State();
}

class _InsBotBarStyle1State extends State<InsBotBarStyle1> {
  late int _iBarIndex;

  @override
  void initState() {
    super.initState();
    _iBarIndex = widget.iBarIndex;
  }

  void _onItemSelected(int index) {
    if (index == _iBarIndex) return;

    switch (index) {
      case 0:
        Navigator.popAndPushNamed(context, "/home");
        break;
      case 1:
        Navigator.popAndPushNamed(context, "/edit_profile");
        break;
      case 2:
        Navigator.popAndPushNamed(context, "/mapa");
        break;
      case 3:
        Navigator.popAndPushNamed(context, "/conversaciones");
        break;
      case 4:
        Navigator.popAndPushNamed(context, "/mazos");
        break;
    }
    setState(() {
      _iBarIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool hayMensajesSinLeer = DataHolder.instance.tieneMensajesSinLeer();

    return NavigationBar(
      onDestinationSelected: _onItemSelected,
      selectedIndex: _iBarIndex,
      destinations: <Widget>[
        const NavigationDestination(
          selectedIcon: Icon(Icons.home_rounded),
          icon: Icon(Icons.home_outlined),
          label: 'Principal',
        ),
        const NavigationDestination(
          selectedIcon: Icon(Icons.groups_rounded),
          icon: Icon(Icons.groups_outlined),
          label: 'Mesas MTG',
        ),
        const NavigationDestination(
          selectedIcon: Icon(Icons.map_rounded),
          icon: Icon(Icons.map_outlined),
          label: 'Mapa',
        ),
        NavigationDestination(
          selectedIcon: Badge(
            isLabelVisible: hayMensajesSinLeer,
            backgroundColor: Colors.red,
            smallSize: 10,
            child: const Icon(Icons.people_alt_rounded),
          ),
          icon: Badge(
            isLabelVisible: hayMensajesSinLeer,
            backgroundColor: Colors.red,
            smallSize: 10,
            child: const Icon(Icons.people_outline_rounded),
          ),
          label: 'Contactos',
        ),
        const NavigationDestination(
          selectedIcon: Icon(Icons.style_rounded),
          icon: Icon(Icons.style_outlined),
          label: 'Mazos',
        ),
      ],
    );
  }
}
