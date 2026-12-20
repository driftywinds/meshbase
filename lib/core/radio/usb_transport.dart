import 'dart:async';

import 'package:usb_serial/usb_serial.dart';

import 'framed_transport.dart';

Future<FramedTransport> connectUsb(UsbDevice device) async {
  if (device.deviceId == null) throw StateError('USB device unavailable');
  final events = UsbSerial.usbEventStream;
  if (events == null) throw StateError('USB events unavailable');
  final port = await device.create();
  if (port == null) throw StateError('USB serial port unavailable');
  return openUsbPort(port, device, events);
}

/// companion-v1.19.0 examples/companion_radio/main.cpp calls
/// Serial.begin(115200), using the Arduino default SERIAL_8N1.
Future<FramedTransport> openUsbPort(
  UsbPort port,
  UsbDevice device,
  Stream<UsbEvent> events,
) async {
  StreamSubscription<UsbEvent>? detach;
  Future<void> release() async {
    try {
      await detach?.cancel();
    } finally {
      await port.close();
    }
  }

  try {
    if (!await port.open()) throw StateError('USB port did not open');
    await port.setPortParameters(
      115200,
      UsbPort.DATABITS_8,
      UsbPort.STOPBITS_1,
      UsbPort.PARITY_NONE,
    );
    final input = port.inputStream;
    if (input == null) throw StateError('USB read stream unavailable');
    final transport = FramedTransport(
      input,
      port.write,
      release,
      'USB',
      usb: true,
    );
    detach = events.listen((event) {
      if (event.event == UsbEvent.ACTION_USB_DETACHED &&
          event.device?.deviceId == device.deviceId)
        unawaited(transport.close());
    }, onError: (Object error) => unawaited(transport.close()));
    return transport;
  } on Object {
    await release();
    rethrow;
  }
}
