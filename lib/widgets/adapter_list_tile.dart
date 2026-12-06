import 'package:material_ui/material_ui.dart';

class AdapterListTile extends StatelessWidget {
  const AdapterListTile({
    super.key,
    this.leading,
    this.title,
    this.subtitle,
    this.trailing,
    this.trailingBuilder,
  });

  final Widget? leading;
  final Widget? title;
  final Widget? subtitle;
  final Widget? trailing;
  final Widget Function(BuildContext, bool)? trailingBuilder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, size) {
        final compact = size.maxWidth < 640;
        final field = trailingBuilder?.call(context, compact) ?? trailing;
        final label = ListTile(
          leading: leading,
          title: title,
          subtitle: subtitle,
        );
        if (field == null) return label;
        return compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  label,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: field,
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: label),
                  Padding(padding: const EdgeInsets.all(12), child: field),
                ],
              );
      },
    );
  }
}
