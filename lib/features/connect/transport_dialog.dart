import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/radio/framed_transport.dart';
import '../../core/strings.dart';

typedef OpenLink = Future<FramedTransport> Function();

class TcpDialog extends StatefulWidget {
  const TcpDialog({super.key});
  @override
  State<TcpDialog> createState() => _TcpDialogState();
}

class _TcpDialogState extends State<TcpDialog> {
  final form = GlobalKey<FormState>();
  String host = '';
  String port = defaultCompanionPort.toString();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(Strings.tcpExperimental),
    scrollable: true,
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            Strings.tcpNotice,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: MeshbaseSpace.lg),
          TextFormField(
            decoration: const InputDecoration(labelText: Strings.tcpHost),
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            onChanged: (value) => host = value.trim(),
            validator: (_) => host.isEmpty || RegExp(r'[\s/]').hasMatch(host)
                ? Strings.invalidValue
                : null,
          ),
          const SizedBox(height: MeshbaseSpace.md),
          TextFormField(
            decoration: const InputDecoration(labelText: Strings.tcpPort),
            keyboardType: TextInputType.number,
            initialValue: port,
            onChanged: (value) => port = value.trim(),
            validator: (_) {
              final number = int.tryParse(port, radix: 10);
              return number == null || number < 1 || number > 65535
                  ? Strings.invalidValue
                  : null;
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text(Strings.cancelAction),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            final address = host;
            final number = int.parse(port, radix: 10);
            Navigator.pop<OpenLink>(context, () => connectTcp(address, number));
          }
        },
        child: const Text(Strings.connectNowAction),
      ),
    ],
  );
}
