import 'dart:async';

import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'strings.dart';

/// Turns a caught radio/store error into a sentence a person can act on.
/// Raw exception types (TimeoutException, StateError, SQLite messages) are
/// never useful in a snackbar.
String describeError(Object error) {
  if (error is MeshcoreProtocolException &&
      error.errorCode == ErrorCode.unsupportedCommand) {
    return "This radio's firmware does not support this.";
  }
  if (error is TimeoutException) {
    return 'The radio did not answer. Move closer and try again.';
  }
  final text = error.toString();
  if (text.contains('No radio connected')) {
    return 'Connect a radio first.';
  }
  if (text.contains('Unknown contact') ||
      text.contains('Unknown channel') ||
      text.contains('Unknown node')) {
    return 'That node or channel is no longer on the radio.';
  }
  if (error is ArgumentError) {
    return 'That value is outside the range this radio accepts.';
  }
  if (text.toLowerCase().contains('bluetooth')) {
    return 'Bluetooth is unavailable. Check the radio is on and nearby.';
  }
  return 'The radio did not complete that. Try again.';
}

/// Radio parameter writes apply immediately and have no rollback. A timeout
/// leaves the radio's actual state unknown, so the message says that instead
/// of inviting a blind retry or claiming the write was undone.
String describeRadioParamsError(Object error) {
  if (error is TimeoutException || error is MeshcoreTimeoutException) {
    return Strings.radioParamsUnconfirmed;
  }
  if (error is StateError && error.toString().contains('No radio connected')) {
    return 'Connect a radio first.';
  }
  if (error is MeshcoreProtocolException &&
      error.errorCode == ErrorCode.unsupportedCommand) {
    return "This radio's firmware does not support this.";
  }
  return Strings.radioParamsUnconfirmed;
}
