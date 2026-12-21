import 'dart:async';

import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'strings.dart';

/// Turns a caught radio/store error into a sentence a person can act on.
/// Raw exception types (TimeoutException, StateError, SQLite messages) are
/// never useful in a snackbar.
String describeError(Object error) {
  if (error is MeshcoreProtocolException &&
      error.errorCode == ErrorCode.unsupportedCommand) {
    return strings.firmwareUnsupported;
  }
  if (error is TimeoutException) {
    return strings.errorTextTheRadioDidNotAnswerMove;
  }
  final text = error.toString();
  if (text.contains('No radio connected')) {
    return strings.errorTextConnectARadioFirst;
  }
  if (text.contains('Unknown contact') ||
      text.contains('Unknown channel') ||
      text.contains('Unknown node')) {
    return strings.errorTextThatNodeOrChannelIsNo;
  }
  if (error is ArgumentError) {
    return strings.errorTextThatValueIsOutsideTheRange;
  }
  if (text.toLowerCase().contains('bluetooth')) {
    return strings.errorTextBluetoothIsUnavailableCheckTheRadio;
  }
  return strings.errorTextTheRadioDidNotCompleteThat;
}

/// Radio parameter writes apply immediately and have no rollback. A timeout
/// leaves the radio's actual state unknown, so the message says that instead
/// of inviting a blind retry or claiming the write was undone.
String describeRadioParamsError(Object error) {
  if (error is TimeoutException || error is MeshcoreTimeoutException) {
    return strings.radioParamsUnconfirmed;
  }
  if (error is StateError && error.toString().contains('No radio connected')) {
    return strings.errorTextConnectARadioFirst;
  }
  if (error is MeshcoreProtocolException &&
      error.errorCode == ErrorCode.unsupportedCommand) {
    return strings.firmwareUnsupported;
  }
  return strings.radioParamsUnconfirmed;
}
