import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/adapter_list_tile.dart';

class ActionButtonTile extends StatelessWidget {
  const ActionButtonTile({
    required this.icon,
    required this.title,
    required this.buttonText,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String title;
  final String buttonText;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AdapterListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: M3EButton.filled(onPressed: onPressed, child: Text(buttonText)),
    );
  }
}
