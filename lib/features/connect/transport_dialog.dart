import 'package:material_ui/material_ui.dart';
import 'package:usb_serial/usb_serial.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/radio/framed_transport.dart';
import '../../core/radio/usb_transport.dart';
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
  Widget build(BuildContext context) {
    final strings = context.messages;
    return AlertDialog(
      title: Text(strings.tcpExperimental),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              strings.tcpNotice,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            TextFormField(
              decoration: InputDecoration(labelText: strings.tcpHost),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              onChanged: (value) => host = value.trim(),
              validator: (_) => host.isEmpty || RegExp(r'[\s/]').hasMatch(host)
                  ? strings.invalidValue
                  : null,
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            TextFormField(
              decoration: InputDecoration(labelText: strings.tcpPort),
              keyboardType: TextInputType.number,
              initialValue: port,
              onChanged: (value) => port = value.trim(),
              validator: (_) {
                final number = int.tryParse(port, radix: 10);
                return number == null || number < 1 || number > 65535
                    ? strings.invalidValue
                    : null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.cancelAction),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              final address = host;
              final number = int.parse(port, radix: 10);
              Navigator.pop<OpenLink>(
                context,
                () => connectTcp(address, number),
              );
            }
          },
          child: Text(strings.connectNowAction),
        ),
      ],
    );
  }
}

class UsbDialog extends StatefulWidget {
  const UsbDialog({super.key, this.devices = UsbSerial.listDevices});
  final Future<List<UsbDevice>> Function() devices;
  @override
  State<UsbDialog> createState() => _UsbDialogState();
}

class _UsbDialogState extends State<UsbDialog> {
  late Future<List<UsbDevice>> _devices = widget.devices();
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return AlertDialog(
      title: Text(strings.usbExperimental),
      scrollable: true,
      content: FutureBuilder<List<UsbDevice>>(
        future: _devices,
        builder: (context, snapshot) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              strings.usbNotice,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: MeshbaseSpace.md),
            if (snapshot.connectionState != ConnectionState.done)
              const CircularProgressIndicator()
            else if (snapshot.hasError)
              Text(strings.usbFailed)
            else if (snapshot.data!.isEmpty)
              Text(strings.usbEmpty)
            else
              for (final device in snapshot.data!)
                ListTile(
                  leading: const Icon(Icons.usb),
                  title: Text(device.productName ?? device.deviceName),
                  subtitle: device.productName == null
                      ? null
                      : Text(device.deviceName),
                  onTap: () => Navigator.pop<OpenLink>(
                    context,
                    () => connectUsb(device),
                  ),
                ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.cancelAction),
        ),
        TextButton(
          onPressed: () => setState(() {
            _devices = widget.devices();
          }),
          child: Text(strings.refreshAction),
        ),
      ],
    );
  }
}
