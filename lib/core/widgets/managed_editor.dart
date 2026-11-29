import 'package:material_ui/material_ui.dart';

/// Controllers live as long as the dialog widget, including its exit transition.
Future<void> showManagedEditor(
  BuildContext context,
  Widget Function(ManagedEditorState) builder,
) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => ManagedEditor(builder: builder),
);

class ManagedEditor extends StatefulWidget {
  const ManagedEditor({super.key, required this.builder});
  final Widget Function(ManagedEditorState) builder;

  @override
  State<ManagedEditor> createState() => ManagedEditorState();
}

class ManagedEditorState extends State<ManagedEditor> {
  final _controllers = <String, TextEditingController>{};
  bool saving = false;
  String? message;

  TextEditingController controller(String key, [String? initial]) =>
      _controllers.putIfAbsent(key, () => TextEditingController(text: initial));

  void update(VoidCallback change) {
    if (mounted && !saving) setState(change);
  }

  Future<void> save(GlobalKey<FormState> form, Future<void> Function() action) async {
    if (saving || !(form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      message = null;
    });
    try {
      await action();
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
        return;
      }
      setState(() => saving = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        saving = false;
        message = switch (error) {
          ArgumentError e => e.message?.toString() ?? '입력값을 확인해 주세요.',
          StateError e => e.message,
          FormatException e => e.message,
          _ => '저장하지 못했습니다. 입력값을 확인하고 다시 시도하세요.',
        };
      });
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AbsorbPointer(absorbing: saving, child: widget.builder(this)),
  );
}
