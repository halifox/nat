import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/adapter_list_tile.dart';

class EditableComboActionTile extends HookWidget {
  const EditableComboActionTile({
    required this.icon,
    required this.title,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.buttonText,
    required this.onPressed,
    this.description,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? description;
  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final String buttonText;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController(text: value);
    useEffect(() {
      if (controller.text != value) {
        controller.value = controller.value.copyWith(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
          composing: TextRange.empty,
        );
      }
      return null;
    }, <Object>[value]);

    return AdapterListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: description == null ? null : Text(description!),
      trailingBuilder: (BuildContext context, bool isCompact) {
        final comboBox = TextField(
          controller: controller,
          onChanged: onChanged,
          decoration: InputDecoration(
            suffixIcon: PopupMenuButton<String>(
              tooltip: '选择 STUN 节点',
              onSelected: onChanged,
              itemBuilder: (context) => [
                for (final entry in options)
                  PopupMenuItem(value: entry, child: Text(entry)),
              ],
            ),
          ),
        );

        if (isCompact) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(width: double.infinity, child: comboBox),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: M3EButton.filled(
                  onPressed: onPressed,
                  child: Text(buttonText),
                ),
              ),
            ],
          );
        }

        return SizedBox(
          width: 360,
          child: Row(
            children: <Widget>[
              Expanded(child: comboBox),
              const SizedBox(width: 8),
              M3EButton.filled(onPressed: onPressed, child: Text(buttonText)),
            ],
          ),
        );
      },
    );
  }
}
